extends CanvasLayer

const LOADING_SCENE: PackedScene = preload("res://Scenes/loading.tscn")


@onready var color_rect: ColorRect = $ColorRect

var _is_transitioning: bool = false
var _loading_instance: Node = null


func _ready() -> void:
	color_rect.color = Color(0, 0, 0, 0)
	color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE


func change_scene(target_scene_path: String, fade_duration: float = 0.35) -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	color_rect.mouse_filter = Control.MOUSE_FILTER_STOP

	# 1. Fade screen to black
	var tween_out := create_tween()
	tween_out.tween_property(color_rect, "color:a", 1.0, fade_duration)
	await tween_out.finished

	# 2. Pop up your loading scene on top of the black screen
	_loading_instance = LOADING_SCENE.instantiate()
	add_child(_loading_instance)

	# 3. Load the target scene in the background (so animated spinners/bars don't freeze)
	ResourceLoader.load_threaded_request(target_scene_path)
	while ResourceLoader.load_threaded_get_status(target_scene_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame

	# Optional: minimum display time (e.g., 0.5s) so fast loads don't just flash for 1 frame
	await get_tree().create_timer(0.5).timeout

	# 4. Switch to the loaded scene
	var packed_scene: PackedScene = ResourceLoader.load_threaded_get(target_scene_path)
	if packed_scene:
		get_tree().change_scene_to_packed(packed_scene)
	else:
		push_error("SceneTransition failed to load: " + target_scene_path)

	await get_tree().process_frame

	# 5. Remove the loading scene and fade back into the game
	if is_instance_valid(_loading_instance):
		_loading_instance.queue_free()
		_loading_instance = null

	var tween_in := create_tween()
	tween_in.tween_property(color_rect, "color:a", 0.0, fade_duration)
	await tween_in.finished

	color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_transitioning = false
