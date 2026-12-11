extends Area2D

@export_file("*.tscn") var target_scene_path: String = ""


func _ready() -> void:
	# Ensure the signal is connected even if not linked in the editor UI
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("Player"):
		return

	if target_scene_path.is_empty():
		push_warning("Doorway '%s' has no target_scene_path assigned!" % name)
		return

	if ResourceLoader.exists(target_scene_path):
		get_tree().call_deferred("change_scene_to_file", target_scene_path)
	else:
		print("Không tìm thấy file màn chơi: ", target_scene_path)
