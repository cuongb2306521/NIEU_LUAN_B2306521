extends CharacterBody2D

const tile_size = 512
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
var is_moving: bool = false
var grid_pos: Vector2i
@export var projectile_scene: PackedScene
@onready var health_component: HealthComponent = $HealthComponent
@export var attack_damage: int
@export var max_health: int
@export var death_ani : PackedScene
@onready var hurt_audio: AudioStreamPlayer2D = $AudioStreamPlayer2D
var delay_movement: bool = false
var target_position: Vector2
var charging: bool = false
signal death


func _ready() -> void:
	call_deferred("_initialize_grid_position")
	health_component.died.connect(_on_died)
	health_component.initialize(max_health, max_health)
	
func _initialize_grid_position() -> void:
	grid_pos = GameBoard.world_to_grid(global_position)
	global_position = GameBoard.grid_to_world(grid_pos)
	print("Sludge starting world pos: ", global_position, " -> Grid cell: ", grid_pos)
	GameBoard.register_unit(grid_pos, self)

func take_turn() -> void:
	if not Global.player or is_moving == true:
		return

	print("Sludge is taking turn!")
	var player_pos = Global.player.grid_pos
	var diff = player_pos - grid_pos
	var distance = abs(diff.x) + abs(diff.y)
	
	if charging == true:
		await shoot_cell(target_position)
		charging = false
		return
	if distance == 1:
		print("Sludge is attacking")
		await GameBoard.attack_cell(grid_pos, player_pos, attack_damage, 1)
		sprite.play("idle")
		return
	if distance == 3:
		print("Sludge is charging")
		target_player_tile(player_pos)
		return
		
	if delay_movement == true:
		delay_movement = false
		return
	var target_cell = GameBoard.path_find(grid_pos, player_pos)
	if  GameBoard.is_wall(target_cell):
		print("Sludge blocked at grid cell: ", target_cell)
		return
	
	var step = target_cell - grid_pos
	if step.x < 0:
		sprite.flip_h = true
	elif step.x > 0:
		sprite.flip_h = false
	
	is_moving = true
	GameBoard.move_unit(grid_pos, target_cell)
	delay_movement = true
	grid_pos = target_cell
	sprite.play("walk")
	
	var tween = create_tween()
	tween.tween_property(self, "global_position", GameBoard.grid_to_world(grid_pos), 0.2)
	await tween.finished
	sprite.play("idle")
	is_moving = false
	
func target_player_tile(player_pos: Vector2i) -> void:
	target_position = player_pos
	charging = true
	await GameBoard.attack_cell(grid_pos, target_position, 0, 3)

func shoot_cell(target_cell: Vector2i) -> void:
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
	if occupant and occupant.has_method("take_damage"):
		occupant.take_damage(proj.damage, 1)
	
	proj.queue_free()
func take_damage(amount: int, type: int) -> void:
	if health_component:
		health_component.damage(amount, type)
	
func _on_died() -> void:
	GameBoard.unregister_unit(grid_pos)
	Global.reset_stats()
	if death_ani:
		var effect = death_ani.instantiate()
		get_tree().current_scene.add_child(effect)
		effect.global_position = global_position
		effect.play_animation("sludge_death")
	queue_free()
