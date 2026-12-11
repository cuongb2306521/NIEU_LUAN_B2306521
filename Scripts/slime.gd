extends CharacterBody2D

const tile_size = 512
@onready var sprite: AnimatedSprite2D = $AnimatableSprite2D
var is_moving: bool = false
var grid_pos: Vector2i
@onready var health_component: HealthComponent = $HealthComponent
@export var attack_damage: int
@export var max_health: int
@export var death_ani : PackedScene
@onready var hurt_audio: AudioStreamPlayer2D = $AudioStreamPlayer2D
signal death


func _ready() -> void:
	call_deferred("_initialize_grid_position")
	health_component.died.connect(_on_died)
	health_component.initialize(max_health, max_health)
	
func _initialize_grid_position() -> void:
	grid_pos = GameBoard.world_to_grid(global_position)
	global_position = GameBoard.grid_to_world(grid_pos)
	print("Slime starting world pos: ", global_position, " -> Grid cell: ", grid_pos)
	GameBoard.register_unit(grid_pos, self)

func take_turn() -> void:
	if not Global.player or is_moving == true:
		return
	
	var player_pos = Global.player.grid_pos
	var diff = player_pos - grid_pos
	var distance = abs(diff.x) + abs(diff.y)
	if distance == 1:
		GameBoard.attack_cell(grid_pos, player_pos, attack_damage, 1)
		return
		
	var target_cell = GameBoard.path_find(grid_pos, player_pos)
	if  GameBoard.is_wall(target_cell):
		print("Slime blocked at grid cell: ", target_cell)
		return
	
	var step = target_cell - grid_pos
	if step.x < 0:
		sprite.flip_h = true
	elif step.x > 0:
		sprite.flip_h = false
	
	is_moving = true
	GameBoard.move_unit(grid_pos, target_cell)
	grid_pos = target_cell
	sprite.play("walk")
	
	var tween = create_tween()
	tween.tween_property(self, "global_position", GameBoard.grid_to_world(grid_pos), 0.2)
	sprite.play("idle")
	is_moving = false
	
func take_damage(amount: int, type: int) -> void:
	if health_component:
		health_component.damage(amount, type)
	
func _on_died() -> void:
	GameBoard.unregister_unit(grid_pos)
	if death_ani:
		var effect = death_ani.instantiate()
		get_tree().current_scene.add_child(effect)
		effect.global_position = global_position
		effect.play_animation("slime_death")
	queue_free()
