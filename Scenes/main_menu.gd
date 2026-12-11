extends Control

@export var intro_scene_path: String = "res://Scenes/intro.tscn"
@export var game_scene_path: String = "res://Scenes/Home.tscn" # Scene to load on Continue
@onready var start_button: Button = $VBoxContainer/StartButton
@onready var reset_button: Button = $VBoxContainer/ResetButton


func _ready() -> void:
	_refresh_menu_state()


func _has_save_data() -> bool:
	return FileAccess.file_exists(Global.WORLD_SAVE_PATH) or FileAccess.file_exists("user://academy_save.json")


func _refresh_menu_state() -> void:
	var has_save := _has_save_data()
	reset_button.disabled = not has_save
	if start_button:
		start_button.text = "Continue (Day %d)" % Global.current_day if has_save else "New Game"


func _on_start_button_pressed() -> void:
	if _has_save_data():
		get_tree().change_scene_to_file(game_scene_path)
	else:
		get_tree().change_scene_to_file(intro_scene_path)


func _on_reset_button_pressed() -> void:
	Global.reset_save()
	reset_button.text = "Save Deleted!"
	reset_button.disabled = true
	if start_button:
		start_button.text = "New Game"
	await get_tree().create_timer(1.2).timeout
	if is_instance_valid(reset_button):
		reset_button.text = "Reset Save"
