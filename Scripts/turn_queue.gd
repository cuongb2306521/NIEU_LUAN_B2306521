extends Node
class_name TurnQueue

#Create the turn order
enum TurnState {Player_Turn, Enemy_Turn}
var currentState : TurnState = TurnState.Player_Turn
var is_processing_turns: bool = false
@onready var player: CharacterBody2D = $Player
@onready var enemies_container: Node = $NPC
@onready var hud: CanvasLayer = $"../Hud"
@onready var heal_timer: int = 5

var game_over: bool = false
	
func enemy_turn_process() -> void:
	var enemies = enemies_container.get_children()
	
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.has_method("take_turn") and not enemy.is_queued_for_deletion():
			await enemy.take_turn()
	
	
func _on_death() -> void:
	game_over = true

func turn_heal() -> void:
	if heal_timer > 0:
		heal_timer -= 1
	else:
		print("Healing player!")
		player.heal(2)
		heal_timer = 5

func _on_player_turn_finished() -> void:
	turn_heal()
	player.recharge()
	currentState = TurnState.Enemy_Turn
	is_processing_turns = true
	await enemy_turn_process()
	is_processing_turns = false
	if not game_over:
		currentState = TurnState.Player_Turn
