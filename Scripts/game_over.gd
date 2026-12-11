extends CanvasLayer
@onready var restart: Button = $VBoxContainer/Restart
@onready var hud: CanvasLayer = $"../Hud"
@onready var player: CharacterBody2D = $"../Turn_Order/Player"

func _ready() -> void:
	hide()

func trigger_game_over() -> void:
	show()
	
func _on_restart_pressed() ->void:
	print("Restart!")
	Global.reset_stats()
	get_tree().change_scene_to_file("res://Scenes/level_1.tscn")
