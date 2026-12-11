extends Control

@export_file("*.tscn") var next_scene_path: String = "res://Home.tscn"
@export var fade_duration: float = 1.0
@export var allow_skip: bool = true
@export_file("*.tscn") var next_scene: String = ""
@onready var video_player: VideoStreamPlayer = $VideoStreamPlayer
@onready var fade_rect: ColorRect = $FadeRect

var _is_transitioning: bool = false

func _ready() -> void:
	# Ensure the fade overlay starts fully transparent
	fade_rect.color = Color(0, 0, 0, 0)

	# Connect the video's finished signal
	video_player.finished.connect(_on_video_finished)
	video_player.play()

func _input(event: InputEvent) -> void:
	if not allow_skip or _is_transitioning:
		return

	if event.is_action_pressed("Interact") or event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed):
		get_viewport().set_input_as_handled()
		_on_video_finished()

func _on_video_finished() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true

	# Smoothly tween the ColorRect alpha from 0.0 to 1.0
	var tween := create_tween()
	tween.tween_property(fade_rect, "color:a", 1.0, fade_duration)
	await tween.finished

	# Switch to Home.tscn once the screen is fully black
	SceneTransition.change_scene(next_scene)
