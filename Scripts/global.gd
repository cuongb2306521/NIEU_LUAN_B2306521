extends Node

const WORLD_SAVE_PATH := "user://world_save.json"

var player: Node2D = null
var floor_layer: TileMapLayer = null
var wall_layer: TileMapLayer = null
var current_day: int = 1
var max_health: int = 100
var current_health: int = 100
var check_point: bool = false

enum DayPeriod { MORNING, AFTERNOON, EVENING, NIGHT }
signal day_period_changed(new_period: DayPeriod)
signal dialogue_state_changed(active: bool)

var is_transitioning: bool = false

var is_in_dialogue: bool = false:
	set(value):
		if is_in_dialogue == value:
			return
		is_in_dialogue = value
		dialogue_state_changed.emit(is_in_dialogue)

var current_period: DayPeriod = DayPeriod.MORNING:
	set(value):
		if current_period != value:
			current_period = value
			print("Time period is now: ", get_period_name())
			day_period_changed.emit(current_period)


func _ready() -> void:
	load_game()


func _unhandled_input(event: InputEvent) -> void:
	if is_transitioning or is_in_dialogue:
		return

	# Block period skipping while typing in UI (LineEdit / TextEdit)
	if get_viewport().gui_get_focus_owner() != null:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_T:
			get_viewport().set_input_as_handled()
			advance_time_period()


func advance_time_period() -> void:
	if is_transitioning:
		return

	if current_period < DayPeriod.NIGHT:
		current_period = (int(current_period) + 1) as DayPeriod
	else:
		# At NIGHT, passing time triggers the end-of-day sleep & AI reflection sequence
		trigger_end_of_day()


func trigger_end_of_day() -> void:
	if is_transitioning:
		return
	is_transitioning = true

	var sleep_overlay := get_tree().current_scene.find_child("SleepOverlay", true, false)
	if sleep_overlay and sleep_overlay.has_method("start_sleep_sequence"):
		# Make sure SleepOverlay calls Global.sleep_until_morning() (which calls save_game()) AFTER reflection finishes
		await sleep_overlay.start_sleep_sequence()
	else:
		var dc := get_dialogue_controller()
		if dc and dc.has_method("run_all_end_of_day_reflections"):
			await dc.run_all_end_of_day_reflections()
		sleep_until_morning() # Advances day to MORNING and calls save_game()

	is_transitioning = false


func sleep_until_morning() -> void:
	current_day += 1
	current_period = DayPeriod.MORNING
	save_game()


func get_period_name() -> String:
	return DayPeriod.keys()[current_period] # Returns "MORNING", "AFTERNOON", "EVENING", or "NIGHT"


func reset_stats() -> void:
	check_point = false


func save_game() -> void:
	var save_data := {
		"current_day": current_day,
		"current_period": int(current_period),
		"max_health": max_health,
		"current_health": current_health,
		"check_point": check_point
	}

	var file := FileAccess.open(WORLD_SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("[WORLD SAVE FAILED] Error %d" % FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(save_data, "\t"))
	file.flush()
	file.close()

	# Also persist all NPC states & rumors
	var dc := get_dialogue_controller()
	if dc and dc.has_method("dump_live_debug_state"):
		dc.dump_live_debug_state()

	print("[GAME SAVED] Day %d (%s)" % [current_day, get_period_name()])


func load_game() -> void:
	if not FileAccess.file_exists(WORLD_SAVE_PATH):
		return

	var file := FileAccess.open(WORLD_SAVE_PATH, FileAccess.READ)
	if file == null:
		return

	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return

	current_day = int(parsed.get("current_day", 1))
	current_period = clampi(int(parsed.get("current_period", DayPeriod.MORNING)), 0, DayPeriod.NIGHT) as DayPeriod
	max_health = int(parsed.get("max_health", 100))
	current_health = clampi(int(parsed.get("current_health", max_health)), 0, max_health)
	check_point = bool(parsed.get("check_point", false))


func reset_save() -> void:
	# 1. Delete both save files directly from disk
	if FileAccess.file_exists(WORLD_SAVE_PATH):
		DirAccess.remove_absolute(WORLD_SAVE_PATH)
	if FileAccess.file_exists("user://academy_save.json"):
		DirAccess.remove_absolute("user://academy_save.json")

	# 2. Reset Global variables back to Day 1 defaults
	current_day = 1
	current_period = DayPeriod.MORNING
	max_health = 100
	current_health = 100
	check_point = false
	is_in_dialogue = false
	is_transitioning = false

	# 3. Reset DialogueController in RAM only if it exists in the current scene
	var dc := get_dialogue_controller(true)
	if dc and dc.has_method("reset_all_characters"):
		dc.reset_all_characters()

	print("[SAVE RESET] Game restored to Day 1 defaults.")


func get_dialogue_controller(silent_if_missing: bool = false) -> Node:
	if has_node("/root/DialogueController"):
		return get_node("/root/DialogueController")
	if has_node("/root/DialogController"):
		return get_node("/root/DialogController")

	if get_tree().current_scene:
		var found := get_tree().current_scene.find_child("*Dialog*", true, false)
		if found:
			return found

	if not silent_if_missing:
		push_error("Global could not find DialogueController in /root or current_scene!")
	return null
