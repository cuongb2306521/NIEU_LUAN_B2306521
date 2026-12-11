extends CanvasLayer

@onready var color_rect: ColorRect = $ColorRect

var _is_transitioning: bool = false


func _ready() -> void:
	color_rect.color = Color(0, 0, 0, 0)
	color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE


# 1. Switch to a completely different .tscn scene (e.g., Title -> World.tscn)
func change_scene(target_scene_path: String, fade_duration: float = 0.4) -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	color_rect.mouse_filter = Control.MOUSE_FILTER_STOP # Block clicks during fade

	var tween_out := create_tween()
	tween_out.tween_property(color_rect, "color:a", 1.0, fade_duration)
	await tween_out.finished

	var err := get_tree().change_scene_to_file(target_scene_path)
	if err != OK:
		push_error("SceneTransition failed to load: " + target_scene_path)

	# Wait one frame for the new scene's _ready() and Camera2D to settle
	await get_tree().process_frame

	var tween_in := create_tween()
	tween_in.tween_property(color_rect, "color:a", 0.0, fade_duration)
	await tween_in.finished

	color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_transitioning = false


# 2. Fade-teleport inside the same World.tscn (e.g., stepping through a door to a Marker2D)
func fade_teleport(player: Node2D, target_position: Vector2, fade_duration: float = 0.25) -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	Global.set("is_in_dialogue", true) # Freeze player movement briefly

	var tween_out := create_tween()
	tween_out.tween_property(color_rect, "color:a", 1.0, fade_duration)
	await tween_out.finished

	player.global_position = target_position

	var tween_in := create_tween()
	tween_in.tween_property(color_rect, "color:a", 0.0, fade_duration)
	await tween_in.finished

	Global.set("is_in_dialogue", false)
	_is_transitioning = false
