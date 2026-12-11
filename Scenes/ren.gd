extends CharacterBody2D

const tile_size = 512
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
var is_moving: bool = false
var objective: bool = false
var destination: Vector2i
var grid_pos: Vector2i
@onready var health_component: HealthComponent = $HealthComponent
@export var attack_damage: int
@export var max_health: int
@export var death_ani : PackedScene
@onready var hurt_audio: AudioStreamPlayer2D = $AudioStreamPlayer2D
signal death
@export var dialogue_controller: Node

func _ready() -> void:
	call_deferred("_initialize_grid_position")
	health_component.died.connect(_on_died)
	health_component.initialize(max_health, max_health)
	
func _initialize_grid_position() -> void:
	grid_pos = GameBoard.world_to_grid(global_position)
	global_position = GameBoard.grid_to_world(grid_pos)
	print("Girl starting world pos: ", global_position, " -> Grid cell: ", grid_pos)
	GameBoard.register_unit(grid_pos, self)

func take_turn() -> void:
	if (!objective):
		return
	if Global.get("is_in_dialogue") == true:
		return
	if not Global.player or is_moving:
		return

	var goal: Vector2i = destination
	var diff: Vector2i = goal - grid_pos
	var distance: int = absi(diff.x) + absi(diff.y)


	var target_cell: Vector2i = GameBoard.path_find(grid_pos, goal)
	if GameBoard.is_wall(target_cell):
		print("Ren is approaching: ", target_cell)
		return

	var step: Vector2i = target_cell - grid_pos
	if step.x < 0:
		sprite.flip_h = true
	elif step.x > 0:
		sprite.flip_h = false

	is_moving = true
	GameBoard.move_unit(grid_pos, target_cell)
	grid_pos = target_cell
	sprite.play("walk")

	var tween := create_tween()
	tween.tween_property(self, "global_position", GameBoard.grid_to_world(grid_pos), 0.3)
	await tween.finished

	if not is_inside_tree():
		return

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
		effect.play_animation("Iris_death")
	queue_free()



func start_conversation(context_text: String = "") -> void:
	var ctrl := dialogue_controller
	if not ctrl:
		ctrl = get_node_or_null("/root/TestWorld/DialogueController")
	if ctrl and ctrl.has_method("start_conversation"):
		ctrl.start_conversation(context_text)
