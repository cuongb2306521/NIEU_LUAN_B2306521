extends Area2D
class_name Interactable

signal interacted(player: Node2D)
@export_file("*.tscn") var next_scene: String = ""
@export var prompt_text: String = "[E] Interact"
@export var advances_time: bool = false
@export var objective: String = ""
@export var target_period: Global.DayPeriod = Global.DayPeriod.AFTERNOON
@export var one_shot: bool = false
@export var once_per_day: bool = true
@onready var sprite: Sprite2D = $Sprite2D
@export var bob_height: float = 6.0
@export var bob_duration: float = 0.45
var _last_studied_day: int = -1
var _used: bool = false
var _last_prayed_day: int = -1
var _cooldown_until: int = 0
var _base_sprite_y: float = 0.0
var _bob_tween: Tween
var _is_in_interact: bool = false
@onready var dc = Global.get_dialogue_controller()
func _ready() -> void:
	add_to_group("interactables")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	if sprite:
		_base_sprite_y = sprite.position.y
		sprite.visible = false

func can_interact() -> bool:
	if Time.get_ticks_msec() < _cooldown_until:
		return false
	if dc != null and dc.dialogue_ui.visible:
		return false
	return not (one_shot and _used)

func trigger(p_player: Node2D) -> void:
	if dc == null:
		dc = Global.get_dialogue_controller()
	if not can_interact():
		return

	# Prevent pressing E to dismiss a dialog from immediately re-triggering
	_cooldown_until = Time.get_ticks_msec() + 250
	if objective == "SLEEP":
		if Global.get_period_name() != "NIGHT":
			dc.show_notification("Evangal", "I need to go to school.")
			return
		else:
			var overlay := get_tree().current_scene.find_child("SleepOverlay", true, false)
			if overlay and overlay.has_method("start_sleep_sequence"):
				overlay.start_sleep_sequence()
			elif Global.has_method("trigger_end_of_day"):
				Global.trigger_end_of_day()
			else:
				Global.sleep_until_morning()
			return
	if objective == "STUDY":
			if Global.get_period_name() == "AFTERNOON":
				if "current_day" in Global and _last_studied_day == Global.current_day:
					dc.show_notification("Classroom", "You've already attended today's lecture.")
					return
				dc.show_choice_prompt(
					"CLASSROOM",
					"Begin class?",
					_on_study_confirmed
				)
			else:
				dc.show_notification("Classroom", "Classes are only held in the afternoon.")
	if objective == "PRAY":
		var current_day: int = Global.get("current_day") if Global.get("current_day") != null else 1
		if once_per_day and current_day == _last_prayed_day:
			dc.show_notification("Shrine", "You have already offered your prayers to the shrine today.")
			return
	
		dc.show_choice_prompt(
			"Shrine",
			"Would you like to pray to the shrine?",
			_on_pray_confirmed
		)
		return

	_used = true

	if advances_time:
		Global.advance_time_period()

	interacted.emit(p_player)
	
	if next_scene != "":
		if next_scene == "uid://qyboe8har7e":
			if Global.get_period_name() != "NIGHT":
				print(Global.get_period_name())
				dc.show_notification("Evangal", "You still have school to attend.")
			else:
				SceneTransition.change_scene(next_scene)
		else:
			SceneTransition.change_scene(next_scene)

func _on_body_entered(body: Node2D) -> void:
	if (body.is_in_group("Player") or body.is_in_group("player")) and can_interact():
		if body.has_method("register_interactable"):
			body.call("register_interactable", self)
		_set_indicator_visible(true)

func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("Player") or body.is_in_group("player"):
		if body.has_method("unregister_interactable"):
			body.call("unregister_interactable", self)
		_set_indicator_visible(false)

func _set_indicator_visible(show_icon: bool) -> void:
	if sprite == null:
		return

	if _bob_tween and _bob_tween.is_valid():
		_bob_tween.kill()

	sprite.position.y = _base_sprite_y
	sprite.visible = show_icon

	if show_icon:
		_bob_tween = create_tween().set_loops()
		_bob_tween.set_trans(Tween.TRANS_SINE)
		_bob_tween.set_ease(Tween.EASE_IN_OUT)
		_bob_tween.tween_property(sprite, "position:y", _base_sprite_y - bob_height, bob_duration)
		_bob_tween.tween_property(sprite, "position:y", _base_sprite_y, bob_duration)

func _on_pray_confirmed() -> void:
	if _is_in_interact:
		return
	_is_in_interact = true

	_cooldown_until = Time.get_ticks_msec() + 300
	if "current_day" in Global:
		_last_prayed_day = Global.current_day

	if one_shot:
		_used = true
		_set_indicator_visible(false)

	var success_chance := 0.60
	var ren_profile = dc.get_character("Ren Blank")
	var ren_node := _find_ren_node(ren_profile)
	var at_shrine := _is_ren_at_shrine(ren_node)

	if randf() <= success_chance and ren_profile != null:
		var trust_gain := randi_range(3, 7)
		ren_profile.trust_score = clampi(ren_profile.trust_score + trust_gain, 0, 100)

		var blessing_mem := "The player offered a sincere prayer at the shrine."
		if not ren_profile.long_term_memories.has(blessing_mem):
			ren_profile.long_term_memories.append(blessing_mem)

		dc.dump_live_debug_state()
		dc.show_notification("Shrine", "You offer a quiet prayer as time passes. The shrine feels warm—Ren's trust increased (+%d)!" % trust_gain)
		await _wait_for_dialogue_finish()
		if is_inside_tree():
			await get_tree().process_frame

		var dialogue_chance := 1.0 if at_shrine else 0.35
		if randf() <= dialogue_chance and dc.has_method("play_written_scenario") and is_inside_tree():
			_trigger_random_pray_dialogue(ren_profile, ren_node, trust_gain)
			await _wait_for_dialogue_finish()
	else:
		dc.show_notification("Shrine", "You bow your head in quiet prayer as the hours pass.")
		await _wait_for_dialogue_finish()

	if is_inside_tree():
		Global.advance_time_period()

	_is_in_interact = false
	print("Player prayed at the shrine!")
	
func _on_study_confirmed() -> void:
	if _is_in_interact:
		return
	_is_in_interact = true

	_cooldown_until = Time.get_ticks_msec() + 300
	if "current_day" in Global:
		_last_studied_day = Global.current_day

	if one_shot:
		_used = true
		_set_indicator_visible(false)

	var focus_chance := 0.75
	var dialogue_chance := 0.65
	var iris_profile = dc.get_character("Iris Vane")
	var ren_profile = dc.get_character("Ren Blank")

	if randf() <= focus_chance:
		if "intelligence" in Global:
			Global.intelligence += 2

		if iris_profile != null:
			var trust_gain := randi_range(2, 5)
			iris_profile.trust_score = clampi(iris_profile.trust_score + trust_gain, 0, 100)

			var study_mem := "The player stayed focused and studied diligently during afternoon class."
			if not iris_profile.long_term_memories.has(study_mem):
				iris_profile.long_term_memories.append(study_mem)

		if ren_profile != null:
			var ren_mem := "The player attended afternoon class."
			if not ren_profile.long_term_memories.has(ren_mem):
				ren_profile.long_term_memories.append(ren_mem)

		dc.dump_live_debug_state()

		if randf() <= dialogue_chance and dc.has_method("play_written_scenario") and is_inside_tree():
			await _trigger_random_study_dialogue(iris_profile, ren_profile)
			await _wait_for_dialogue_finish()
		elif is_inside_tree():
			dc.show_notification("Classroom", "You take thorough notes through the afternoon lecture. Your focus paid off!")
			await _wait_for_dialogue_finish()
	elif is_inside_tree():
		dc.show_notification("Classroom", "You sit through the afternoon lecture as the hours pass.")
		await _wait_for_dialogue_finish()

	if is_inside_tree():
		Global.advance_time_period()

	_is_in_interact = false
	print("Player studied in the classroom!")
	
func _trigger_random_study_dialogue(iris_profile: CharacterProfile, ren_profile: CharacterProfile) -> void:
	var candidates: Array[Dictionary] = []
	var day_num: int = Global.current_day if "current_day" in Global else 1
	var period_str: String = Global.get_period_name() if Global.has_method("get_period_name") else str(Time.get_ticks_msec())

	if iris_profile != null:
		var iris_node := _find_character_node(iris_profile, "Iris*")
		var iris_lines: Array[Array] = [
			[
				{"emotion": "confident", "text": "Did you catch that last formula on the board? You looked completely locked in today."},
				{"emotion": "serious", "text": "If you ever want to compare notes before exams, just let me know."}
			],
			[
				{"emotion": "exasperated", "text": "That lecture dragged on forever... at least you actually stayed awake through it."},
				{"emotion": "serious", "text": "Come on, class is over—let's get out of here before the evening rush."}
			]
		]
		candidates.append({
			"profile": iris_profile,
			"npc_node": iris_node,
			"scenario_id": "study_chat_iris_day_%d_%s" % [day_num, period_str],
			"lines": iris_lines.pick_random(),
			"summary": "Iris spoke with the player right after afternoon class.",
			"core_memory": ""
		})

	if ren_profile != null:
		var ren_node := _find_character_node(ren_profile, "Ren*")
		var ren_lines: Array[Array] = [
		[
			{"emotion": "serious", "text": "...You were taking notes the entire time."},
			{"emotion": "confident", "text": "Most people zone out by the second half. Not bad."}
		],
		[
			{"emotion": "serious", "text": "Afternoon classes always make the room feel way too quiet."},
			{"emotion": "serious", "text": "Heading somewhere now that it's evening?"}
		]
	]
		candidates.append({
			"profile": ren_profile,
			"npc_node": ren_node,
			"scenario_id": "study_chat_ren_day_%d_%s" % [day_num, period_str],
			"lines": ren_lines.pick_random(),
			"summary": "Ren spoke with the player right after afternoon class.",
			"core_memory": ""
		})

	if candidates.is_empty():
		return

	var chosen: Dictionary = candidates.pick_random()
	var npc_node: Node2D = chosen["npc_node"]
	_snap_to_classroom(npc_node)
	if is_inside_tree():
		await get_tree().process_frame

	dc.play_written_scenario(
		chosen["profile"],
		chosen["scenario_id"],
		chosen["lines"],
		npc_node,
		chosen["summary"],
		chosen["core_memory"]
	)

func _trigger_random_pray_dialogue(ren_profile: CharacterProfile, ren_node: Node2D, trust_gain: int) -> void:
	var day_num: int = Global.current_day if "current_day" in Global else 1
	var period_str: String = Global.get_period_name() if Global.has_method("get_period_name") else str(Time.get_ticks_msec())

	var ren_lines: Array[Array] = [
		[
			{"emotion": "serious", "text": "...You were praying at the shrine just now, weren't you?"},
			{"emotion": "serious", "text": "Most people walk right past it without a second glance. Thank you. (+%d Trust)" % trust_gain}
		],
		[
			{"emotion": "serious", "text": "The air around the shrine feels calmer than usual."},
			{"emotion": "serious", "text": "Whatever you wished for... I hope it reaches where it needs to go. (+%d Trust)" % trust_gain}
		],
		[
			{"emotion": "serious", "text": "I didn't expect to see you lingering by the altar."},
			{"emotion": "flustered", "text": "It means more to me than you think. (+%d Trust)" % trust_gain}
		]
	]

	dc.play_written_scenario(
		ren_profile,
		"pray_chat_ren_day_%d_%s" % [day_num, period_str],
		ren_lines.pick_random(),
		ren_node,
		"Ren noticed the player praying sincerely at the shrine.",
		"Ren spoke with the player after sensing their sincere prayer at the shrine on Day %d." % day_num
	)

func _wait_for_dialogue_finish() -> void:
	while Global.is_in_dialogue:
		await Global.dialogue_state_changed
		if not is_inside_tree():
			return

func _find_ren_node(ren_profile) -> Node2D:
	if ren_profile == null or not is_inside_tree():
		return null
	for node in get_tree().current_scene.find_children("*", "Node2D", true, false):
		if node.get("profile") == ren_profile:
			return node
	return get_tree().current_scene.find_child("Ren*", true, false) as Node2D
	
func _find_character_node(char_profile, name_wildcard: String) -> Node2D:
	if char_profile == null or not is_inside_tree():
		return null
	for node in get_tree().current_scene.find_children("*", "Node2D", true, false):
		if node.get("profile") == char_profile:
			return node
	return get_tree().current_scene.find_child(name_wildcard, true, false) as Node2D
			
func _is_ren_at_shrine(ren_node: Node2D) -> bool:
	if ren_node == null or not is_instance_valid(ren_node):
		return false

	print("Distance:", global_position.distance_to(ren_node.global_position))
	var shrine_radius := 1536.0 # ~3 tiles at 512x512 (covers ~1100px; 4096.0 is 8 tiles across most of the map)

	# 1. Distance to the Shrine object itself
	if global_position.distance_to(ren_node.global_position) <= shrine_radius:
		return true

	# 2. Distance to SHRINE / SHRINE_BACK waypoints
	for wp in get_tree().get_nodes_in_group("waypoints"):
		if wp is Node2D and wp.name in ["SHRINE", "SHRINE_BACK"]:
			if ren_node.global_position.distance_to(wp.global_position) <= shrine_radius:
				return true

	return false

func _get_classroom_grid_cell() -> Variant:
	var target_world_pos = null
	for wp in get_tree().get_nodes_in_group("waypoints"):
		if wp is Node2D and wp.name in ["CLASSROOM", "CLASSROOM_DESK", "CLASS"]:
			target_world_pos = wp.global_position
			break

	if target_world_pos == null and is_inside_tree():
		target_world_pos = global_position

	if target_world_pos == null:
		return null

	if GameBoard.has_method("world_to_grid"):
		return GameBoard.world_to_grid(target_world_pos)
	return Vector2i(int(floor(target_world_pos.x / 512.0)), int(floor(target_world_pos.y / 512.0)))


func _snap_to_classroom(npc_node: Node2D) -> void:
	if npc_node == null or not is_instance_valid(npc_node):
		return

	var cell = _get_classroom_grid_cell()
	if cell == null:
		return

	if npc_node.has_method("snap_to_grid_destination"):
		npc_node.call("snap_to_grid_destination", cell, 3)
	else:
		npc_node.global_position = Vector2(cell.x * 512 + 256, cell.y * 512 + 256)
