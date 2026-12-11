extends CharacterBody2D
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var health_component: HealthComponent = $HealthComponent
@onready var audio_stream_player_2d: AudioStreamPlayer2D = $AudioStreamPlayer2D
@onready var turn_queue: TurnQueue = $".."
@export var projectile_scene: PackedScene
@export var attack_damage: int
@export var max_health: int
@export var default_r_v: int
@onready var proj_ready: bool = false
var _nearby_interactables: Array[Interactable] = []
signal recharge_bar
@export var profile: CharacterProfile

const tile_size = 512
var is_moving: bool = false
signal turn_finished
var grid_pos: Vector2i

func _ready() -> void:
	call_deferred("_initialize_grid_position")
	recharge()
	health_component.initialize(Global.max_health, Global.current_health)
	
func _initialize_grid_position() -> void:
	Global.player = self
	grid_pos = GameBoard.world_to_grid(global_position)
	global_position = GameBoard.grid_to_world(grid_pos)
	GameBoard.register_unit(grid_pos, self)

func _unhandled_input(event: InputEvent) -> void:
	if turn_queue and turn_queue.currentState != TurnQueue.TurnState.Player_Turn:
		return
	if is_moving:
		return
	if Global.is_in_dialogue == true:
		return
		
	if event.is_action_pressed("Interact"): # Map "interact" to E / Enter / Space in Input Map
		var target := _get_closest_interactable()
		if target:
			target.trigger(self)
		return
		
	var input_dir = Vector2i.ZERO
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and proj_ready == true and Global.ring == true:
		var mouse_pos = get_global_mouse_position()
		var target_cell = GameBoard.world_to_grid(mouse_pos)
		if target_cell == grid_pos:
			return
		is_moving = true
		await shoot_cell(target_cell)
		is_moving = false
		turn_finished.emit()
		return
	if event.is_action_pressed("Right"): input_dir = Vector2i.RIGHT
	elif event.is_action_pressed("Left"): input_dir = Vector2i.LEFT
	elif event.is_action_pressed("Down"): input_dir = Vector2i.DOWN
	elif event.is_action_pressed("Up"): input_dir = Vector2i.UP
	elif event.is_action_pressed("Wait"):
		turn_finished.emit()
		return
	else:
		return
		
	if input_dir.x == -1:
		sprite.flip_h = true
	elif input_dir.x == 1:
		sprite.flip_h = false
	move_to_tile(input_dir)


func move_to_tile(direction: Vector2i) -> void:
	var destination_cell = grid_pos + direction

	if not GameBoard.is_empty(destination_cell):
		if GameBoard.is_wall(destination_cell):
			is_moving = true
			await get_tree().create_timer(0.15).timeout
			is_moving = false
			return

		var occupant = GameBoard.get_occupant(destination_cell)
		if occupant and occupant.has_method("start_conversation"):
			occupant.start_conversation()
			return
		elif GameBoard.is_unit(destination_cell):
			is_moving = true
			await GameBoard.attack_cell(grid_pos, destination_cell, attack_damage, 1)
			is_moving = false
			return

	is_moving = true
	GameBoard.move_unit(grid_pos, destination_cell)
	grid_pos = destination_cell

	var tween = create_tween()
	sprite.play("walk")
	tween.tween_property(self, "global_position", GameBoard.grid_to_world(destination_cell), 0.5)
	await tween.finished

	sprite.play("idle")
	is_moving = false
	
func shoot_cell(target_cell: Vector2i) -> void:
	proj_ready = false
	Global.recharge = default_r_v
	if not projectile_scene:
		return
	
	var proj = projectile_scene.instantiate()
	get_tree().current_scene.add_child(proj)
	proj.global_position = global_position
	
	var target_pos = GameBoard.grid_to_world(target_cell)
	var travel_time = global_position.distance_to(target_pos) / 5000
	
	if sprite:
		sprite.flip_h = (target_pos.x < global_position.x)
	sprite.play("attack")
	proj.look_at(target_pos)
	var tween = create_tween()
	tween.tween_property(proj, "global_position", target_pos, travel_time)
	await tween.finished
	
	var occupant = GameBoard.get_occupant(target_cell)
	if occupant and occupant.has_method("start_conversation"):
		occupant.start_conversation("Hello!")
	elif occupant and occupant.has_method("take_damage"):
		occupant.take_damage(proj.damage, 2)
	
	proj.queue_free()
	
func take_damage(amount: int, type: int) -> void:
	if health_component:
		health_component.damage(amount, type)
	Global.current_health -= amount
	
func heal(amount: int) -> void:
	if health_component:
		health_component.heal(amount)
	Global.current_health += amount
	
func recharge() ->void:
	return
	
func register_interactable(item: Interactable) -> void:
	if not _nearby_interactables.has(item):
		_nearby_interactables.append(item)


func unregister_interactable(item: Interactable) -> void:
	_nearby_interactables.erase(item)


func _get_closest_interactable() -> Interactable:
	var closest: Interactable = null
	var best_dist: float = INF
	for item in _nearby_interactables:
		if is_instance_valid(item) and item.can_interact():
			var d := global_position.distance_to(item.global_position)
			if d < best_dist:
				best_dist = d
				closest = item
	return closest
