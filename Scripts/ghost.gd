extends CharacterBody2D

const tile_size = 512
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
var is_moving: bool = false
var grid_pos: Vector2i
@onready var health_component: HealthComponent = $HealthComponent
@export var attack_damage: int = 1
@export var max_health: int
@export var death_ani: PackedScene

func _ready() -> void:
	call_deferred("_initialize_grid_position")
	health_component.initialize(max_health, max_health)
	health_component.died.connect(_on_died)
	
func _initialize_grid_position() -> void:
	# 1. Convert editor pixel position into grid cell coordinates
	grid_pos = GameBoard.world_to_grid(global_position)
	# 2. Snap to exact center of that tile (cleans up imprecise editor drag-and-drop)
	global_position = GameBoard.grid_to_world(grid_pos)
	print("Ghost starting world pos: ", global_position, " -> Grid cell: ", grid_pos)
	# 3. Register on the GameBoard single source of truth
	GameBoard.register_unit(grid_pos, self)

func take_turn() -> void:
	var movement: int = 0
	while movement < 2:
		movement += 1
		if not Global.player or is_moving == true:
			return
		
		print("Ghost is taking turn!")
		var player_pos = Global.player.grid_pos
		var diff = player_pos - grid_pos
		var distance = abs(diff.x) + abs(diff.y)
		
		# 1. If adjacent to Player -> Attack!
		if distance == 1:
			print("Ghost is attacking")
			await GameBoard.attack_cell(grid_pos, player_pos, attack_damage, 1)
			return
			
		var target_cell = GameBoard.path_find(grid_pos, player_pos)
		if  GameBoard.is_wall(target_cell):
			print("Ghost blocked at grid cell: ", target_cell)
			return
		
		var step = target_cell - grid_pos
		if step.x < 0:
			sprite.flip_h = true
		elif step.x > 0:
			sprite.flip_h = false
		
		# If step is clear, move!
		is_moving = true
		GameBoard.move_unit(grid_pos, target_cell)
		grid_pos = target_cell
		
		var tween = create_tween()
		tween.tween_property(self, "global_position", GameBoard.grid_to_world(grid_pos), 0.2)
		await tween.finished
		is_moving = false
	
func take_damage(amount: int, type: int) -> void:
	if type == 1:
		health_component.damage(0, type)
		return
	if health_component:
		health_component.damage(amount, type)

func _on_died() -> void:
	GameBoard.unregister_unit(grid_pos)
	if death_ani:
		var effect = death_ani.instantiate()
		get_tree().current_scene.add_child(effect)
		effect.global_position = global_position
		effect.play_animation("ghost_death")
	queue_free()
