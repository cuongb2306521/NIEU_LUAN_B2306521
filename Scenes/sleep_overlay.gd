extends CanvasLayer

@onready var fade_rect: ColorRect = $FadeRect
@onready var banner_label: Label = $FadeRect/Label

@onready var player: CharacterBody2D = $"../Turn_Order/Player"
@onready var day_night_tint: CanvasModulate = $"../DayNightTint"

# Ambient sunlight colors for each Global.DayPeriod
const PERIOD_TINTS := {
	Global.DayPeriod.MORNING: Color(1.0, 0.94, 0.86, 1.0),    # Soft warm dawn sunlight
	Global.DayPeriod.AFTERNOON: Color(1.0, 1.0, 1.0, 1.0),     # Bright neutral daylight
	Global.DayPeriod.EVENING: Color(1.0, 0.76, 0.56, 1.0),     # Sunset golden-orange
	Global.DayPeriod.NIGHT: Color(0.42, 0.50, 0.78, 1.0)       # Cool moonlight blue
}

var _is_sleeping: bool = false


func _ready() -> void:
	layer = 100 # Ensure overlay draws above all HUD and dialogue UI
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.color = Color(0, 0, 0, 0)

	if banner_label:
		banner_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		banner_label.modulate.a = 0.0

	Global.day_period_changed.connect(_on_time_pass)
	_apply_period_tint(Global.current_period, true) # Snap tint on scene start


func _apply_period_tint(period: Global.DayPeriod, instant: bool = false) -> void:
	if day_night_tint == null:
		return
	var target_color: Color = PERIOD_TINTS.get(period, Color.WHITE)
	if instant:
		day_night_tint.color = target_color
	else:
		var tween := create_tween()
		tween.tween_property(day_night_tint, "color", target_color, 1.2)


func _on_time_pass(new_period: Global.DayPeriod = Global.current_period) -> void:
	if _is_sleeping:
		return
	_is_sleeping = true

	Global.is_in_dialogue = true
	fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP

	# 1. Fade to black
	var tween_out := create_tween()
	tween_out.tween_property(fade_rect, "color:a", 1.0, 0.4)
	await tween_out.finished

	# 2. Swap sunlight tint while screen is black
	_apply_period_tint(new_period, true)

	# 3. Briefly show the updated time period on the banner
	if banner_label:
		var period_name: String = Global.DayPeriod.keys()[new_period]
		if new_period == Global.DayPeriod.MORNING:
			banner_label.text = "DAY %d — %s" % [Global.current_day, period_name]
		else:
			banner_label.text = period_name

		var text_in := create_tween()
		text_in.tween_property(banner_label, "modulate:a", 1.0, 0.25)
		await text_in.finished
		await get_tree().create_timer(0.6).timeout
		var text_out := create_tween()
		text_out.tween_property(banner_label, "modulate:a", 0.0, 0.25)
		await text_out.finished

	# 4. Fade back into the newly lit world
	var tween_in := create_tween()
	tween_in.tween_property(fade_rect, "color:a", 0.0, 0.4)
	await tween_in.finished

	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Global.is_in_dialogue = false
	_is_sleeping = false


# Alias so both Global.trigger_end_of_day() and beds/triggers work seamlessly
func start_sleep_sequence() -> void:
	await play_sleep_transition(Global.DayPeriod.MORNING)


func play_sleep_transition(next_period: Global.DayPeriod = Global.DayPeriod.MORNING) -> void:
	if _is_sleeping:
		return
	_is_sleeping = true

	Global.is_in_dialogue = true
	fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP

	# 1. Fade to black
	var tween_out := create_tween()
	tween_out.tween_property(fade_rect, "color:a", 1.0, 0.5)
	await tween_out.finished

	var dc := Global.get_dialogue_controller()
	if dc and dc.has_method("run_all_end_of_day_reflections"):
		print("Running all reflections...")
		await dc.run_all_end_of_day_reflections()
	else:
		push_warning("Sleep transition: DialogueController or run_all_end_of_day_reflections not found! dc = %s" % str(dc))

	# 3. Advance day to MORNING and save both world_save.json and academy_save.json
	if Global.has_method("sleep_until_morning"):
		Global.sleep_until_morning()
	else:
		Global.current_day += 1
		Global.current_period = next_period

	# 4. Snap tint to morning light while screen is still black
	_apply_period_tint(Global.current_period, true)

	# 5. Show Morning Banner
	if banner_label:
		banner_label.text = "DAY %d — MORNING" % Global.current_day
		var text_in := create_tween()
		text_in.tween_property(banner_label, "modulate:a", 1.0, 0.3)
		await text_in.finished
		await get_tree().create_timer(0.8).timeout
		var text_out := create_tween()
		text_out.tween_property(banner_label, "modulate:a", 0.0, 0.3)
		await text_out.finished

	# 6. Fade back in
	var tween_in := create_tween()
	tween_in.tween_property(fade_rect, "color:a", 0.0, 0.5)
	await tween_in.finished

	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Global.is_in_dialogue = false
	_is_sleeping = false

	# 7. Pop up the Night Reflections notification once the screen is clear
	if dc and dc.has_method("show_pending_reflection_thoughts"):
		dc.show_pending_reflection_thoughts()
