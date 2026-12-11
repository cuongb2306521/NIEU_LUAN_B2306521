extends Node
signal day_reflection_finished(profile: CharacterProfile)
signal reflection_ready(profile: CharacterProfile, reflection_data: Dictionary)
signal reflection_completed(profile: CharacterProfile, chosen_scenario_id: String)
signal written_scenario_finished(profile: CharacterProfile, scenario_id: String)
var _active_scenario_summary: String = ""
var _active_scenario_core_memory: String = ""
var _pending_scene_context: String = ""
var _had_dialogue_turn: bool = false
var _pending_reflection_thoughts: PackedStringArray = []
@onready var http: HTTPRequest = $HTTPRequest
@onready var dialogue_ui: CanvasLayer = $DialogueUI
@onready var portrait: TextureRect = $DialogueUI/PanelContainer/HBoxContainer/Portrait
@onready var name_label: Label = $DialogueUI/PanelContainer/HBoxContainer/VBoxContainer/NameLabel
@onready var dialogue_text: RichTextLabel = $DialogueUI/PanelContainer/HBoxContainer/VBoxContainer/DialogueText
@onready var player_input: LineEdit = $DialogueUI/PanelContainer/HBoxContainer/VBoxContainer/PlayerInput
@onready var send_button: Button = $DialogueUI/PanelContainer/HBoxContainer/VBoxContainer/SendButton
@onready var talkSprite: AnimatedSprite2D = $DialogueUI/PanelContainer/HBoxContainer/Portrait/TalkSprite
@onready var emotion: AnimatedSprite2D = $DialogueUI/PanelContainer/HBoxContainer/Portrait/Sprite2D
@onready var should_advance_time: bool = false
@export var waypoints_parent: Node2D
@export var player_node: Node2D
@export var api_key: String = ""
@export var loading_scene: PackedScene
@export var chars_per_second: float = 35.0
@export var registered_characters: Array[CharacterProfile] = []
@export var is_player: bool = false
const MAX_TALKS_PER_PERIOD: int = 5

var _talks_this_period: int = 0
var _tracked_period_key: String = ""

const SAVE_PATH: String = "user://academy_save.json"
const MAX_CHAT_HISTORY: int = 20
const MAX_MEMORIES: int = 10

const MODEL_FALLBACK_CHAIN: Array[String] = [
	"gemini-3.5-flash-lite",
	"gemini-3.8-flash",
	"gemini-4-hydrogen"
]

# Valid scenario IDs the AI can map end-of-day reflection options to
const REN_DEFAULT_MEMORIES: Array[String] = [
	"[Core] I have tended the Arcane Academy's outer shrine alone for two years and value peace and quiet.",
	"[Core] I was born a boy in a lineage of Amaterasu Miko, raised as a girl by my mother to preserve the shrine's succession. Over the years, living as a girl became natural to me, though I guard this secret strictly from outsiders.",
	"[Core] I have a complicated, tense relationship with my mother, who treats my identity as a duty to the clan rather than my own life."
]

var active_npc_unit: Node2D = null
var active_character: CharacterProfile = null
var current_location: String = "UNKNOWN"
var shared_academy_rumors: Array[String] = []

var _loading_instance: Node = null
var _type_tween: Tween = null
var _current_model_index: int = 0
var _last_payload_json: String = ""

# Written scenario playback state
var _is_playing_scenario: bool = false
var _scenario_lines: Array = []
var _scenario_index: int = 0
var _active_scenario_id: String = ""
@onready var choice_box: HBoxContainer = $DialogueUI/PanelContainer/HBoxContainer/VBoxContainer/ChoiceBox
@onready var yes_button: Button = $DialogueUI/PanelContainer/HBoxContainer/VBoxContainer/ChoiceBox/YesButton
@onready var no_button: Button = $DialogueUI/PanelContainer/HBoxContainer/VBoxContainer/ChoiceBox/NoButton

var _on_choice_yes: Callable
var _on_choice_no: Callable

func _ready() -> void:
	print("[DialogueController READY] Path: ", get_path())
	http.request_completed.connect(_on_request_completed)
	send_button.pressed.connect(_on_send_pressed)
	player_input.text_submitted.connect(func(_t): _on_send_pressed())
	Global.day_period_changed.connect(_on_day_period_changed)
	choice_box.visible = false
	yes_button.pressed.connect(_on_yes_pressed)
	no_button.pressed.connect(_on_no_pressed)
	load_all_characters()

	dialogue_ui.visible = false
	Global.is_in_dialogue = false
	if is_instance_valid(_loading_instance):
		_loading_instance.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if dialogue_ui.visible:
		if _is_playing_scenario and (event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)):
			_advance_written_scenario()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel"):
			end_conversation()
			get_viewport().set_input_as_handled()
			
	
	if OS.is_debug_build() and event is InputEventKey and event.pressed and event.keycode == KEY_F9:
		reset_all_characters()
	if OS.is_debug_build() and event is InputEventKey and event.pressed and event.keycode == KEY_F5:
		run_all_end_of_day_reflections()



func start_conversation(profile: CharacterProfile, context_text: String = "", npc_unit: Node2D = null) -> void:
	if dialogue_ui.visible or profile == null:
		return
	_had_dialogue_turn = false
	portrait.visible = true
	choice_box.visible = false
	active_npc_unit = npc_unit
	_is_playing_scenario = false
	player_input.visible = true
	send_button.visible = true

	var override_loc = active_npc_unit.get("override_location") if is_instance_valid(active_npc_unit) else null
	if is_instance_valid(active_npc_unit) and active_npc_unit.get("has_story_override") == true and override_loc != null and str(override_loc) != "":
		if str(override_loc) == "PLAYER":
			current_location = Global.get("current_location") if Global.get("current_location") != null else profile.daily_schedule.get(Global.get_period_name(), "UNKNOWN")
		else:
			current_location = str(override_loc)
	else:
		current_location = profile.daily_schedule.get(Global.get_period_name(), "UNKNOWN")

	if not registered_characters.has(profile):
		registered_characters.append(profile)

	active_character = profile
	if active_character.portraits.has("serious") and active_character.portraits["serious"]:
		portrait.texture = active_character.portraits["serious"]
		set_npc_emotion("serious")
		
	
	dialogue_ui.visible = true
	Global.is_in_dialogue = true
	name_label.text = profile.display_name
	player_input.clear()
	player_input.grab_focus.call_deferred()

	if context_text != "":
		_send_to_gemini(context_text, true)
		return

	if _type_tween and _type_tween.is_valid():
		_type_tween.kill()
	dialogue_text.visible_ratio = 1.0
	dialogue_text.text = profile.default_greeting


func end_conversation() -> void:
	http.cancel_request()
	_unlock_input()
	if _type_tween and _type_tween.is_valid():
		_type_tween.kill()
	_set_talking(false)

	_had_dialogue_turn = false
	_is_playing_scenario = false
	_scenario_lines.clear()
	_active_scenario_id = ""

	dump_live_debug_state()
	dialogue_ui.visible = false
	Global.is_in_dialogue = false
	active_character = null
	active_npc_unit = null

	if should_advance_time:
		show_notification("Time Passes", "You spent the %s talking. Time has moved forward." % Global.get_period_name().to_lower())
		Global.advance_time_period()
		should_advance_time = false
		_talks_this_period = 0


func set_location(room_name: String) -> void:
	current_location = room_name
	if active_character:
		print(active_character.display_name, " - ", room_name)
	else:
		print("Player location - ", room_name)


func _on_day_period_changed(new_period: Global.DayPeriod) -> void:
	var period_name: String = Global.DayPeriod.keys()[new_period]
	for profile in registered_characters:
		var scheduled_room: String = profile.daily_schedule.get(period_name, "UNKNOWN")
		print(profile.display_name, " - ", scheduled_room, " (", period_name, ")")


# --- MULTI-CHARACTER SAVE / LOAD ---
func save_all_characters() -> void:
	var char_dict := {}
	for profile in registered_characters:
		if profile == null:
			continue
		if char_dict.has(profile.character_id):
			print("[SAVE WARNING] Overwriting duplicate ID in registered_characters: ", profile.character_id)
		char_dict[profile.character_id] = {
			"trust_score": profile.trust_score,
			"long_term_memories": profile.long_term_memories.duplicate(),
			"played_events": profile.played_events.duplicate(),
			"chat_history": profile.chat_history.duplicate(true),
			"pending_scenario": profile.pending_scenario
		}

	var save_data := {
		"current_location": current_location,
		"shared_academy_rumors": shared_academy_rumors.duplicate(),
		"characters": char_dict
	}

	var json_text := JSON.stringify(save_data, "\t")
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("[SAVE FAILED] Error %d opening %s" % [FileAccess.get_open_error(), ProjectSettings.globalize_path(SAVE_PATH)])
		return

	file.store_string(json_text)
	file.flush()
	file.close()
	print("[SAVED] Path: %s | Ren pending_scenario: '%s' | Played: %s | Chat count: %d" % [
		ProjectSettings.globalize_path(SAVE_PATH),
		char_dict.get("ren_blank", {}).get("pending_scenario", "MISSING"),
		str(char_dict.get("ren_blank", {}).get("played_events", [])),
		char_dict.get("ren_blank", {}).get("chat_history", []).size()
	])


func load_all_characters() -> void:
	var unique: Array[CharacterProfile] = []
	var seen: Dictionary = {}
	for p in registered_characters:
		if p != null and p.character_id != "" and not seen.has(p.character_id):
			seen[p.character_id] = true
			unique.append(p)
	registered_characters = unique

	if not FileAccess.file_exists(SAVE_PATH):
		for profile in registered_characters:
			_ensure_character_defaults(profile, true)
		return

	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return

	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return

	current_location = str(parsed.get("current_location", "SHRINE"))
	shared_academy_rumors.clear()
	for r in parsed.get("shared_academy_rumors", []):
		shared_academy_rumors.append(str(r))

	var saved_chars: Dictionary = parsed.get("characters", {})
	for profile in registered_characters:
		if profile == null:
			continue

		if not saved_chars.has(profile.character_id):
			_ensure_character_defaults(profile, true)
			continue

		var data: Dictionary = saved_chars[profile.character_id]
		var default_trust: int = 20 if _is_ren(profile) else 50
		profile.trust_score = clampi(int(data.get("trust_score", default_trust)), 0, 100)
		profile.pending_scenario = str(data.get("pending_scenario", ""))

		profile.long_term_memories.clear()
		for m in data.get("long_term_memories", []):
			profile.long_term_memories.append(str(m))

		profile.played_events.clear()
		for ev in data.get("played_events", []):
			profile.played_events.append(str(ev))

		_ensure_character_defaults(profile, false)

		profile.chat_history.clear()
		for msg in data.get("chat_history", []):
			if msg is Dictionary:
				profile.chat_history.append(msg)


# --- LIVE GEMINI CHAT PIPELINE ---
func _on_send_pressed() -> void:
	if active_character == null or _is_playing_scenario:
		return
	var text := player_input.text.strip_edges()
	if text.is_empty():
		return

	player_input.clear()
	player_input.editable = false
	send_button.disabled = true
	dialogue_text.visible_ratio = 1.0
	dialogue_text.text = "%s is thinking..." % active_character.display_name

	if not _pending_scene_context.is_empty():
		var combined := "[SCENE CONTEXT: %s]\nPlayer says: %s" % [_pending_scene_context, text]
		_pending_scene_context = ""
		_send_to_gemini(combined)
	else:
		_send_to_gemini(text)


func _send_to_gemini(user_message: String, is_stage_direction: bool = false) -> void:
	if active_character == null:
		return
	
	if not is_stage_direction:
		active_character.chat_history.append({
			"role": "user",
			"parts": [{"text": user_message}]
		})

	if active_character.chat_history.size() > MAX_CHAT_HISTORY:
		active_character.chat_history = active_character.chat_history.slice(active_character.chat_history.size() - MAX_CHAT_HISTORY)
		while not active_character.chat_history.is_empty() and active_character.chat_history[0].get("role") != "user":
			active_character.chat_history.pop_front()

	var personal_mem := "; ".join(active_character.long_term_memories) if not active_character.long_term_memories.is_empty() else "None yet."

	var rumor_block := "None."
	if not shared_academy_rumors.is_empty():
		var recent_rumors := shared_academy_rumors.slice(max(0, shared_academy_rumors.size() - 4))
		rumor_block = "%s (Only mention or react if relevant to the conversation or about %s; never force gossip into every line.)" % [
			"; ".join(recent_rumors),
			active_character.display_name
		]

	var scenario_block := ""
	if not _pending_scene_context.is_empty():
		scenario_block = "\nACTIVE SCENE CONTEXT: %s" % _pending_scene_context
		_pending_scene_context = ""

	var dynamic_context := "\nCURRENT STATE: Day=%d | Time=%s | Location=%s | Trust=%d/100\nYOUR MEMORIES OF PLAYER: %s\nCAMPUS RUMORS: %s%s\nOUTPUT RULE: Populate stage_action with one brief physical gesture (under 15 words) using third-person pronouns for %s." % [
		Global.current_day,
		Global.get_period_name(),
		current_location,
		active_character.trust_score,
		personal_mem,
		rumor_block,
		scenario_block,
		active_character.display_name
	]
	

	var contents_payload: Array = active_character.chat_history.duplicate()
	if is_stage_direction:
		contents_payload.append({
			"role": "user",
			"parts": [{"text": user_message}]
		})

	var payload := {
		"system_instruction": {
			"parts": [{"text": active_character.system_prompt + dynamic_context}]
		},
		"contents": contents_payload,
		"generationConfig": {
			"temperature": 0.55,
			"responseMimeType": "application/json",
			"responseSchema": {
				"type": "OBJECT",
				"properties": {
					"stage_action": {"type": "STRING"},
					"dialogue": {"type": "STRING"},
					"intent": {
						"type": "STRING",
						"enum": ["GREET", "COMPLIMENT", "REQUEST_AID", "CHALLENGE", "FAREWELL", "MOVE_TO", "CHITCHAT"]
					},
					"target_location": {
						"type": "STRING",
						"enum": ["NONE", "LIBRARY", "COURTYARD", "SHRINE", "CLASSROOM", "PLAYER"]
					},
					"emotion": {
						"type": "STRING",
						"enum": ["confident", "exacerbated", "flustered", "serious"]
					},
					"affinity_shift": {
						"type": "STRING",
						"enum": ["UP", "DOWN", "NEUTRAL"]
					},
					"new_memory": {"type": "STRING"}
				},
				"required": ["stage_action", "dialogue", "intent", "emotion", "affinity_shift", "new_memory"]
			}
		}
	}
	_current_model_index = 0
	_last_payload_json = JSON.stringify(payload)
	_dispatch_gemini_request()


func _dispatch_gemini_request() -> void:
	var model_name: String = MODEL_FALLBACK_CHAIN[_current_model_index]
	var url: String = "https://generativelanguage.googleapis.com/v1beta/models/" + model_name + ":generateContent?key=" + api_key
	http.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, _last_payload_json)


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var body_text := body.get_string_from_utf8()
	if response_code != 200:
		print("[GEMINI ERROR] Model: %s | Code: %d | Body: %s" % [MODEL_FALLBACK_CHAIN[_current_model_index], response_code, body_text])
		if _current_model_index + 1 < MODEL_FALLBACK_CHAIN.size():
			_current_model_index += 1
			var retry_delay := 2.0 * _current_model_index
			print("[GEMINI RETRY] Waiting %.1fs before switching to %s..." % [retry_delay, MODEL_FALLBACK_CHAIN[_current_model_index]])
			await get_tree().create_timer(retry_delay).timeout
			if not is_inside_tree():
				return
			_dispatch_gemini_request()
			return

	_unlock_input()
	if active_character == null:
		return

	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		var fallback: String = active_character.fallback_lines.get("CHITCHAT", ["..."])[0]
		_play_dialogue_line(fallback)
		return

	var raw_json = JSON.parse_string(body_text)
	if raw_json == null or not raw_json.has("candidates") or raw_json["candidates"].is_empty():
		var fallback: String = active_character.fallback_lines.get("CHITCHAT", ["..."])[0]
		_play_dialogue_line(fallback)
		return

	var assistant_content: String = raw_json["candidates"][0]["content"]["parts"][0]["text"]
	var npc_data = JSON.parse_string(assistant_content)
	if npc_data is Dictionary:
		_apply_npc_response(npc_data)
	else:
		print("[GEMINI PARSE ERROR] Raw content: ", assistant_content)
		var fallback: String = active_character.fallback_lines.get("CHITCHAT", ["I'm busy."])[0]
		_play_dialogue_line(fallback)


func _apply_npc_response(data: Dictionary) -> void:
	if active_character == null:
		return
	print(data)
	_record_talk_and_check_advance()
	var action_beat: String = data.get("stage_action", "").strip_edges()
	var final_line: String = data.get("dialogue", "").strip_edges()
	var intent: String = data.get("intent", "CHITCHAT")
	var location: String = data.get("target_location", "NONE")
	var emotion: String = data.get("emotion", "confident")
	var shift: String = data.get("affinity_shift", "NEUTRAL")
	var new_mem: String = data.get("new_memory", "").strip_edges()
	var new_rumor: String = data.get("new_rumor", "").strip_edges()

	var up_amount := 3
	var down_amount := 5

	# Make Ren hard to win over, especially while his trust is still below 45
	if _is_ren(active_character):
		up_amount = 1 if active_character.trust_score < 45 else 2
		down_amount = 4

	match shift:
		"UP":
			active_character.trust_score = clampi(active_character.trust_score + up_amount, 0, 100)
		"DOWN":
			active_character.trust_score = clampi(active_character.trust_score - down_amount, 0, 100)

	if not new_mem.is_empty() and new_mem.to_upper() != "NONE" and not active_character.long_term_memories.has(new_mem):
		active_character.long_term_memories.append(new_mem)
		if active_character.long_term_memories.size() > MAX_MEMORIES:
			for i in range(active_character.long_term_memories.size()):
				if not active_character.long_term_memories[i].begins_with("[Core]"):
					active_character.long_term_memories.remove_at(i)
					break

	active_character.chat_history.append({
		"role": "model",
		"parts": [{"text": final_line}]
	})

	dump_live_debug_state()

	if active_character.portraits.has(emotion) and active_character.portraits[emotion]:
		portrait.texture = active_character.portraits[emotion]
		set_npc_emotion(emotion)

	var formatted_text := final_line
	if not action_beat.is_empty():
		formatted_text = "[i][color=#a8b2c1]*%s*[/color][/i]\n%s" % [action_beat, final_line]

	await _play_dialogue_line(formatted_text)

	if intent == "MOVE_TO":
		_execute_npc_move(location)
		await get_tree().create_timer(1.0).timeout
		if dialogue_ui.visible:
			end_conversation()
	elif intent == "FAREWELL":
		await get_tree().create_timer(0.8).timeout
		if dialogue_ui.visible:
			end_conversation()


func run_end_of_day_reflection(profile: CharacterProfile, model_index: int = 0) -> void:
	if profile == null or profile.chat_history.is_empty():
		day_reflection_finished.emit(profile)
		return
	print(profile.display_name, " is reflecting")

	# 1. Build today's chat transcript safely
	var transcript_lines: PackedStringArray = []
	for msg in profile.chat_history:
		var speaker := "Player" if msg.get("role") == "user" else profile.display_name
		var parts: Array = msg.get("parts", [])
		if not parts.is_empty():
			transcript_lines.append("%s: %s" % [speaker, str(parts[0].get("text", ""))])

	# 2. Separate [Core] memories (sent as immutable identity) from mutable daily memories
	var core_memories: Array[String] = []
	var daily_memories: Array[String] = []
	for mem in profile.long_term_memories:
		if mem.begins_with("[Core]"):
			core_memories.append(mem)
		else:
			daily_memories.append(mem)

	# 3. Support per-character scenario menus (fallback to REN_SCENARIO_MENU)
	var custom_menu = profile.get("scenario_menu")
	var scenario_menu: Dictionary = custom_menu if (custom_menu is Dictionary and not custom_menu.is_empty()) else {
		"NONE": "Nothing particularly memorable happened today; stick to normal daily routine."
	}
	var menu_lines: PackedStringArray = []
	for id in scenario_menu:
		menu_lines.append("- %s: %s" % [id, scenario_menu[id]])

	var existing_rumors := "; ".join(shared_academy_rumors) if not shared_academy_rumors.is_empty() else "None"

	var prompt := """Identity: %s
Core Facts (do NOT repeat in output): %s
Reflect privately as %s at day's end (Trust: %d/100).
Previous Memories: %s
Current Campus Rumors: %s
Today's Chat:
%s

Next-Day Actions:
%s

Tasks:
1. consolidated_memories: Merge Previous Memories with today's key events into at most 5 concise first-person facts (most important first). Exclude Core Facts and trivial small talk.
2. npc_thought: 1 short sentence on what you honestly think of the Player now.
3. chosen_scenario: Pick ONE action ID from Next-Day Actions for tomorrow based on your personality, Trust, and today's chat.
4. new_rumor: If something noteworthy or gossip-worthy happened today that students might spread tomorrow, write 1 short third-person rumor (not in Current Campus Rumors); otherwise "".""" % [
		profile.system_prompt,
		" | ".join(core_memories),
		profile.display_name,
		profile.trust_score,
		"; ".join(daily_memories) if not daily_memories.is_empty() else "None",
		existing_rumors,
		"\n".join(transcript_lines),
		"\n".join(menu_lines)
	]

	var payload := {
		"contents": [{"role": "user", "parts": [{"text": prompt}]}],
		"generationConfig": {
			"temperature": 0.45,
			"responseMimeType": "application/json",
			"responseSchema": {
				"type": "OBJECT",
				"properties": {
					"consolidated_memories": {"type": "ARRAY", "items": {"type": "STRING"}},
					"npc_thought": {"type": "STRING"},
					"chosen_scenario": {"type": "STRING", "enum": scenario_menu.keys()},
					"new_rumor": {"type": "STRING"}
				},
				"required": ["consolidated_memories", "npc_thought", "chosen_scenario", "new_rumor"]
			}
		}
	}

	var reflection_http := HTTPRequest.new()
	reflection_http.timeout = 30.0
	add_child(reflection_http)

	reflection_http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		reflection_http.queue_free()

		# Retry with next fallback model if API is busy/rate-limited
		if (result != HTTPRequest.RESULT_SUCCESS or code != 200) and model_index + 1 < MODEL_FALLBACK_CHAIN.size():
			push_warning("[%s Reflection] HTTP %d on %s, retrying fallback..." % [profile.display_name, code, MODEL_FALLBACK_CHAIN[model_index]])
			run_end_of_day_reflection(profile, model_index + 1)
			return

		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			var raw = JSON.parse_string(body.get_string_from_utf8())
			var candidates: Array = raw.get("candidates", []) if raw is Dictionary else []
			if not candidates.is_empty():
				var data = JSON.parse_string(candidates[0]["content"]["parts"][0]["text"])
				if data is Dictionary:
					# Rebuild memories: immutable [Core] first + max 5 non-duplicate daily memories
					profile.long_term_memories.clear()
					profile.long_term_memories.append_array(core_memories)

					var added_daily := 0
					for m in data.get("consolidated_memories", []):
						var mem_str := str(m).strip_edges()
						if mem_str.is_empty() or mem_str.begins_with("[Core]"):
							continue
						# Skip if already covered by a [Core] memory or duplicate
						if profile.long_term_memories.has(mem_str) or profile.long_term_memories.has("[Core] " + mem_str):
							continue
						profile.long_term_memories.append(mem_str)
						added_daily += 1
						if added_daily >= 5:
							break

					var picked: String = str(data.get("chosen_scenario", "NONE"))
					profile.pending_scenario = "" if picked == "NONE" else picked

					var rumor: String = str(data.get("new_rumor", "")).strip_edges()
					if not rumor.is_empty() and rumor.to_upper() != "NONE" and not shared_academy_rumors.has(rumor):
						shared_academy_rumors.append(rumor)
						if shared_academy_rumors.size() > MAX_MEMORIES:
							shared_academy_rumors.pop_front()

					profile.chat_history.clear()
					get_or_register_profile(profile)

					profile.chat_history.clear()
					get_or_register_profile(profile)

					print("[%s Night Reflection] Thought: %s | Chose: %s | Rumor: %s" % [
						profile.display_name,
						data.get("npc_thought", ""),
						picked,
						rumor
					])
					var thought := str(data.get("npc_thought", "")).strip_edges()
					if not thought.is_empty():
						_pending_reflection_thoughts.append("%s: \"%s\"" % [profile.display_name, thought])
					dump_live_debug_state()

		day_reflection_finished.emit(profile)
	)
	var model_name: String = MODEL_FALLBACK_CHAIN[clampi(model_index, 0, MODEL_FALLBACK_CHAIN.size() - 1)]
	var url := "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent?key=%s" % [model_name, api_key]
	var err := reflection_http.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		reflection_http.queue_free()
		day_reflection_finished.emit(profile)


func select_reflection_option(profile: CharacterProfile, chosen_scenario_id: String) -> void:
	if profile == null:
		return
	profile.pending_scenario = "" if chosen_scenario_id == "NONE" else chosen_scenario_id
	dump_live_debug_state()
	reflection_completed.emit(profile, chosen_scenario_id)


func play_written_scenario(
	profile: CharacterProfile,
	scenario_id: String,
	lines: Array,
	npc_node: Node2D = null,
	scenario_summary: String = "",
	core_memory: String = ""
) -> void:
	if profile == null or lines.is_empty():
		return

	active_character = profile
	active_npc_unit = npc_node
	_active_scenario_id = scenario_id
	_scenario_lines = lines
	_scenario_index = 0
	_is_playing_scenario = true
	_active_scenario_summary = scenario_summary
	_active_scenario_core_memory = core_memory

	if not profile.played_events.has(scenario_id):
		profile.played_events.append(scenario_id)

	dialogue_ui.visible = true
	if portrait:
		portrait.visible = true
	Global.is_in_dialogue = true
	name_label.text = profile.display_name

	if player_input:
		player_input.visible = false
	if send_button:
		send_button.visible = false

	_show_current_scenario_line()


func _show_current_scenario_line() -> void:
	if _scenario_index >= _scenario_lines.size():
		_finish_written_scenario()
		return

	var step: Dictionary = _scenario_lines[_scenario_index]
	var emotion: String = step.get("emotion", "serious")
	var text: String = step.get("text", "...")
	var trust_delta: int = int(step.get("trust_delta", 0))

	if trust_delta != 0 and active_character:
		active_character.trust_score = clampi(active_character.trust_score + trust_delta, 0, 100)

	if active_character and active_character.portraits.has(emotion) and active_character.portraits[emotion]:
		portrait.texture = active_character.portraits[emotion]
		set_npc_emotion(emotion)

	_play_dialogue_line(text)


func _advance_written_scenario() -> void:
	if _type_tween and _type_tween.is_valid() and _type_tween.is_running():
		_type_tween.kill()
		dialogue_text.visible_ratio = 1.0
		_set_talking(false)
		return

	_scenario_index += 1
	_show_current_scenario_line()
	

func _finish_written_scenario() -> void:
	var finished_char := active_character
	var finished_id := _active_scenario_id
	var summary := _active_scenario_summary

	# Combine spoken scenario lines into one "model" entry so chat_history & Night Reflection see what was said
	if finished_char != null and not _scenario_lines.is_empty():
		var spoken_parts: PackedStringArray = []
		for line in _scenario_lines:
			var t := str(line.get("text", "")).strip_edges()
			if not t.is_empty():
				spoken_parts.append(t)
		if not spoken_parts.is_empty():
			var combined_line := " ".join(spoken_parts)
			# Keep user/model alternation valid if the last entry was already "model"
			if not finished_char.chat_history.is_empty() and finished_char.chat_history.back().get("role") == "model":
				finished_char.chat_history.back()["parts"][0]["text"] += " " + combined_line
			else:
				finished_char.chat_history.append({
					"role": "model",
					"parts": [{"text": combined_line}]
				})

	if finished_char != null and not _active_scenario_core_memory.is_empty():
		var core_entry := "[Core] " + _active_scenario_core_memory
		if not finished_char.long_term_memories.has(core_entry):
			finished_char.long_term_memories.push_front(core_entry)

	_is_playing_scenario = false
	_scenario_lines.clear()
	_active_scenario_id = ""
	_active_scenario_summary = ""
	_active_scenario_core_memory = ""
	dump_live_debug_state()
	written_scenario_finished.emit(finished_char, finished_id)

	if finished_char != null and not summary.is_empty():
		_pending_scene_context = summary
		player_input.visible = true
		send_button.visible = true
		_unlock_input()
	else:
		end_conversation()


func start_dialogue(profile: CharacterProfile, line: String) -> void:
	if dialogue_ui.visible or profile == null:
		return
	active_character = profile
	talkSprite.visible = false
	_is_playing_scenario = false
	name_label.text = profile.display_name
	if profile.portraits.has("serious") and profile.portraits["serious"]:
		portrait.texture = profile.portraits["serious"]
	
	Global.is_in_dialogue = true
	player_input.visible = false
	send_button.visible = false
	dialogue_ui.visible = true
	_play_dialogue_line(line)


func _play_dialogue_line(line: String) -> void:
	if _type_tween and _type_tween.is_valid():
		_type_tween.kill()
	dialogue_text.text = line
	dialogue_text.visible_ratio = 0.0
	var duration := clampf(float(maxi(dialogue_text.get_parsed_text().length(), 1)) / chars_per_second, 0.2, 3.0)
	_set_talking(true)
	_type_tween = create_tween()
	_type_tween.tween_property(dialogue_text, "visible_ratio", 1.0, duration)
	await _type_tween.finished
	_set_talking(false)


func _set_talking(is_talking: bool) -> void:
	if not talkSprite or active_character == null:
		return

	var anim_name: String = active_character.talk_animation
	talkSprite.visible = is_talking

	if is_talking and talkSprite.sprite_frames and talkSprite.sprite_frames.has_animation(anim_name):
		talkSprite.play(anim_name)
	else:
		talkSprite.stop()


func _unlock_input() -> void:
	player_input.editable = true
	send_button.disabled = false
	player_input.grab_focus.call_deferred()


func reset_all_characters() -> void:
	for profile in registered_characters:
		if profile == null:
			continue
		profile.pending_scenario = ""
		profile.played_events.clear()
		profile.long_term_memories.clear()
		profile.chat_history.clear()
		_ensure_character_defaults(profile, true)

	shared_academy_rumors.clear()
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)

	print("[DEV] All NPC memories, scenarios, and trust scores reset.")


func _execute_npc_move(target_location: String) -> void:
	if active_npc_unit == null or target_location == "NONE" or target_location == "":
		return

	var target_world_pos: Vector2
	var found: bool = false

	if target_location == "PLAYER" and Global.player != null:
		target_world_pos = Global.player.global_position
		print("Following player!")
		found = true
	else:
		for wp in get_tree().get_nodes_in_group("waypoints"):
			if wp is Node2D and wp.name == target_location:
				target_world_pos = wp.global_position
				set_location(wp.name)
				found = true
				break

	if not found:
		push_warning("Waypoint not found in group 'waypoints' for: " + target_location)
		return

	var target_cell: Vector2i = GameBoard.world_to_grid(target_world_pos)
	if target_location == "PLAYER":
		target_cell = _find_adjacent_walkable_cell(target_cell)

	active_npc_unit.has_story_override = true
	active_npc_unit.set_move_destination(target_cell)


func _find_adjacent_walkable_cell(center_cell: Vector2i) -> Vector2i:
	var neighbors: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
	for dir in neighbors:
		var candidate: Vector2i = center_cell + dir
		if GameBoard.is_empty(candidate) and not GameBoard.is_wall(candidate):
			return candidate
	return center_cell

func run_all_end_of_day_reflections() -> void:
	print("=== REGISTERED CHARACTERS (Count: %d) ===" % registered_characters.size())
	for i in range(registered_characters.size()):
		var c := registered_characters[i]
		if c == null:
			print("  [%d] NULL" % i)
		else:
			print("  [%d] id=%s | name=%s | trust=%d | scenario='%s' | instance=%s" % [
				i,
				c.character_id,
				c.display_name,
				c.trust_score,
				c.pending_scenario,
				str(c.get_instance_id())
			])
	for profile in registered_characters:
		if profile != null and not profile.chat_history.is_empty():
			run_end_of_day_reflection(profile)
			await day_reflection_finished

func _on_yes_pressed() -> void:
	choice_box.visible = false
	portrait.visible = true
	end_conversation()
	if _on_choice_yes.is_valid():
		_on_choice_yes.call()

func _on_no_pressed() -> void:
	choice_box.visible = false
	portrait.visible = true
	end_conversation()
	if _on_choice_no.is_valid():
		_on_choice_no.call()

func get_character(char_name: String) -> CharacterProfile:
	var needle := char_name.to_lower()
	for character in registered_characters:
		if character != null and (character.display_name.to_lower().contains(needle) or character.character_id.to_lower().contains(needle)):
			return character
	return null
	
func show_choice_prompt(title_text: String, question_text: String, on_yes: Callable, on_no: Callable = Callable()) -> void:
	portrait.visible = false
	active_character = null
	_is_playing_scenario = false
	_on_choice_yes = on_yes
	_on_choice_no = on_no

	dialogue_ui.visible = true
	Global.is_in_dialogue = true
	player_input.visible = false
	send_button.visible = false
	choice_box.visible = true

	name_label.text = title_text
	portrait.texture = null
	dialogue_text.visible_ratio = 1.0
	dialogue_text.text = question_text
	yes_button.grab_focus()

func show_notification(title_text: String, message_text: String) -> void:
	active_character = null
	_is_playing_scenario = false

	dialogue_ui.visible = true
	Global.is_in_dialogue = true
	portrait.visible = false
	player_input.visible = false
	send_button.visible = false
	choice_box.visible = false

	name_label.text = title_text
	dialogue_text.visible_ratio = 1.0
	dialogue_text.text = message_text
	
func _is_ren(profile: CharacterProfile) -> bool:
	if profile == null:
		return false
	return profile.character_id.to_lower().contains("ren") or profile.display_name.to_lower().contains("ren")

func _ensure_character_defaults(profile: CharacterProfile, is_fresh: bool) -> void:
	if profile == null:
		return
	if is_fresh:
		profile.chat_history.clear()
		profile.long_term_memories.clear()
		profile.pending_scenario = ""

	if _is_ren(profile):
		if is_fresh:
			profile.trust_score = 20
		for i in range(REN_DEFAULT_MEMORIES.size() - 1, -1, -1):
			var core_mem: String = REN_DEFAULT_MEMORIES[i]
			if not profile.long_term_memories.has(core_mem):
				profile.long_term_memories.push_front(core_mem)
	elif is_fresh:
		profile.trust_score = 50

func _get_period_key() -> String:
	return "%d_%s" % [Global.current_day, Global.get_period_name()]

func _record_talk_and_check_advance() -> bool:
	var current_key := _get_period_key()
	if _tracked_period_key != current_key:
		_tracked_period_key = current_key
		_talks_this_period = 0

	_talks_this_period += 1
	print("[Time] Talks this period: %d / %d" % [_talks_this_period, MAX_TALKS_PER_PERIOD])

	if _talks_this_period >= MAX_TALKS_PER_PERIOD:
		should_advance_time = true
		return true
	return false

func set_npc_emotion(emotion_name: String) -> void:
	# Normalize string to lowercase to prevent case-sensitivity issues from JSON
	var anim := emotion_name.to_lower().strip_edges()
	
	# Check if the animation exists in SpriteFrames before playing to avoid runtime errors
	if emotion.sprite_frames and emotion.sprite_frames.has_animation(anim):
		emotion.visible = true
		emotion.play(anim)
	else:
		emotion.visible = false
		
func get_or_register_profile(incoming: CharacterProfile) -> CharacterProfile:
	if incoming == null:
		return null
	for existing in registered_characters:
		if existing != null and existing.character_id == incoming.character_id:
			if incoming.scenario_menu is Dictionary and not incoming.scenario_menu.is_empty():
				existing.scenario_menu = incoming.scenario_menu.duplicate()
			if not incoming.system_prompt.is_empty():
				existing.system_prompt = incoming.system_prompt
			return existing
	registered_characters.append(incoming)
	load_all_characters() # Immediately hydrates saved data for this newly registered character
	return incoming

const DEBUG_LIVE_PATH := "user://academy_debug_live.json"

func dump_live_debug_state() -> void:
	if not OS.is_debug_build():
		return # Automatically turns off in release exports

	var snapshot := {
		"day": Global.current_day,
		"period": Global.get_period_name(),
		"shared_academy_rumors": shared_academy_rumors,
		"characters": {}
	}

	for profile in registered_characters:
		if profile == null:
			continue
		snapshot["characters"][profile.character_id] = {
			"trust_score": profile.trust_score,
			"pending_scenario": profile.pending_scenario,
			"played_events": profile.played_events,
			"long_term_memories": profile.long_term_memories,
			"chat_history": profile.chat_history
		}

	var file := FileAccess.open(DEBUG_LIVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(snapshot, "\t"))
		file.close()

func show_pending_reflection_thoughts() -> void:
	if _pending_reflection_thoughts.is_empty():
		return
	var combined := "\n\n".join(_pending_reflection_thoughts)
	_pending_reflection_thoughts.clear()
	show_notification("Night Reflections", combined)
