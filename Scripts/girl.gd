extends CharacterBody2D

const tile_size = 512
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
var is_moving: bool = false
var objective: bool = false
var destination: Vector2i
var grid_pos: Vector2i
@onready var health_component: HealthComponent = $HealthComponent
@export var attack_damage: int
@export var max_health: int
@export var death_ani : PackedScene
@onready var hurt_audio: AudioStreamPlayer2D = $AudioStreamPlayer2D
signal death
@export var profile: CharacterProfile
@export var death_anim_name: String = ""
@export var dialogue_controller: Node
@export var waypoints_parent: Node2D
var has_story_override: bool = false
var current_path: Array[Vector2i] = []
@export var move_duration_per_tile: float = 1
@export var step_pause_duration: float = 0.2
@export var max_blocked_retries: int
@export var scenario_menu: Dictionary = {}
var _current_waypoint_name: String = ""
const REN_SCENARIOS: Dictionary = {
	"SHRINE_GUIDE": {
		"allowed_periods": ["MORNING"],
		"menu_desc": "Ren feels warm/impressed by the player and decides to invite them to the Shrine tomorrow morning to teach them ward calibration.",
		"lines": [
			{"emotion": "confident", "text": "You're early. Good—the morning ley lines around the shrine are clearest right now.", "trust_delta": 3},
			{"emotion": "happy", "text": "Stand beside me. I'll show you how to calibrate the outer wards properly.", "trust_delta": 4}
		],
		"director_prompt": "You (Ren) invited the player to the Shrine this morning to teach them ward calibration. You rarely share shrine techniques with outsiders, so this shows genuine warmth and trust—though you still maintain your poised Miko persona and keep your birth secret hidden.",
		"core_memory": ""
	},
	"QUIET_TEA": {
		"allowed_periods": ["MORNING"],
		"menu_desc": "Ren feels comfortable and grateful, deciding to bring herbal tea to the Courtyard to share a quiet break with the player.",
		"lines": [
			{"emotion": "confident", "text": "I brewed an extra cup of roasted green tea. Sit down before it goes cold.", "trust_delta": 5},
			{"emotion": "serious", "text": "You're less exhausting to be around than most people here... I don't feel like I have to perform when you're around.", "trust_delta": 5}
		],
		"director_prompt": "You (Ren) shared a quiet tea break with the player away from academy pressure. Being around someone who demands nothing from you as the Amaterasu shrine heir feels like a rare relief. During this calm moment, the player confided a personal secret, and you listened without judgment.",
		"core_memory": ""
	},
	"UNOPENED_LETTER": {
		"llm_selectable": false,
		"allowed_periods": ["NIGHT"],
		"menu_desc": "Ren received a strict letter from her mother demanding she uphold the Amaterasu shrine lineage; feeling suffocated by family expectations (mid Trust, 40–64), she lingers behind the Shrine tomorrow needing someone to vent to.",
		"lines": [
			{"emotion": "serious", "text": "[i][color=#a8b2c1]Standing near the back of the shrine, Ren stares down at an opened letter in hand, muttering under her breath at the page.[/color][/i]\n \"...Is this really something you have to remind me of?\""},
			{"emotion": "exasperated", "text": "[i][color=#a8b2c1] Startled by your footsteps, she quickly folds the letter away.[/color][/i]\n ...Oh. It's you. I didn't hear you walk up."},
			{"emotion": "serious", "text": "Don't mind the crimson wax seal. It's just a letter from my mother.", "trust_delta": 2},
			{"emotion": "exasperated", "text": "She writes as if the shrine's reputation is a blade hanging over my neck—reminding me never to let the mask slip.", "trust_delta": 3}
		],
		"director_prompt": "You (Ren) received a controlling letter from your mother reminding you to uphold the illusion of being the female heir to the Amaterasu shrine. You feel suffocated living as a clan heirloom rather than your own person. Vent subtly about family pressure without revealing your birth secret.",
		"core_memory": ""
	},
	"DEEP_SECRET": {
		"allowed_periods": ["NIGHT"],
		"menu_desc": "Ren trusts the player deeply (high Trust, 65+) and decides to finally confess his biggest secret—that he was born a boy and raised in secret as a girl by his mother to inherit the Miko role.",
		"lines": [
			{"emotion": "flustered", "text": "Ahem... I'm sorry to keep this a secret from you, but—", "trust_delta": 5},
			{"emotion": "flustered", "text": "I'm... not actually a girl!", "trust_delta": 5}
		],
		"director_prompt": "You (Ren) just confessed your biggest secret: your family serves Amaterasu as Miko, and when your mother had no daughter, she hid that you were born a boy from the world—even your father—raising you as a girl to preserve the lineage. Living this way became natural to you, and you trust the player enough to explain the full truth.",
		"core_memory": "I confessed my biggest secret to the player: I was born a boy in a lineage of Amaterasu Miko, raised in secret as a girl by my mother, and I view myself as a girl."
	},
	"CONFRONT_COLDNESS": {
		"allowed_periods": [], # Empty = any period
		"menu_desc": "Ren feels like he was a bit cold toward the player and wanted to apologized.",
		"lines": [
			{"emotion": "flustered", "text": "Wait. About yesterday...I apologized for my rudeness.", "trust_delta": 0},
			{"emotion": "flustered", "text": "I've spent my life keeping people at arm's length so nobody looks too closely... I just don't waste words.", "trust_delta": 5}
		],
		"director_prompt": "You (Ren) stopped the player to clear the air after seeming cold yesterday. Keeping emotional distance is your lifelong reflex to protect your Amaterasu Miko secret, not dislike. Admit awkwardly that you didn't mean to push them away while keeping your secret guarded.",
		"core_memory": ""
	},
	"AVOID_PLAYER": {
		"allowed_periods": [], # Empty = any period
		"menu_desc": "Ren feels annoyed or distrustful (low Trust) and decides to actively keep his distance tomorrow.",
		"lines": [
			{"emotion": "serious", "text": "I have purification rites and shrine duties to prepare today. Please—leave me be.", "trust_delta": -1},
			{"emotion": "exasperated", "text": "Getting too close to me will only complicate things for both of us.", "trust_delta": -1}
		],
		"director_prompt": "You (Ren) are deliberately keeping your distance today after overnight reflection. You worry the player is getting close enough to notice cracks in your role as the Amaterasu shrine heir, so you are staying strictly formal and pushing them away.",
		"core_memory": ""
	},
	"NONE": {
		"allowed_periods": [],
		"menu_desc": "Nothing particularly memorable happened today; Ren sticks to his normal daily routine."
	}
}

const CHARACTER_EVENT_WAYPOINTS: Dictionary = {
	"ren_blank": {
		"UNOPENED_LETTER": "SHRINE_BACK",
		"DEEP_SECRET": "SHRINE",
		"CONFRONT_COLDNESS": "LIBRARY",
		"QUIET_TEA": "COURTYARD",
		"SHRINE_GUIDE": "SHRINE"
	}
}

func _ready() -> void:
	while not GameBoard.is_ready:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	grid_pos = GameBoard.register_unit(GameBoard.world_to_grid(global_position), self)
	global_position = GameBoard.grid_to_world(grid_pos)
	var dc := _get_dialogue_controller()
	if dc and profile != null:
		profile.scenario_menu = get_scenario_menu()
		profile = dc.get_or_register_profile(profile)
	call_deferred("_initialize_grid_position")
	Global.day_period_changed.connect(_on_day_period_changed)
	call_deferred("_apply_schedule_for_current_period")
	health_component.died.connect(_on_died)
	health_component.initialize(max_health, max_health)
	
func _initialize_grid_position() -> void:
	grid_pos = GameBoard.world_to_grid(global_position)
	global_position = GameBoard.grid_to_world(grid_pos)
	print("Girl starting world pos: ", global_position, " -> Grid cell: ", grid_pos)
	GameBoard.register_unit(grid_pos, self)

func _process(_delta: float) -> void:
	if objective and not is_moving and Global.get("is_in_dialogue") != true:
		_follow_path()

func _follow_path() -> void:
	is_moving = true
	var blocked_attempts: int = 0

	while objective and Global.get("is_in_dialogue") != true and grid_pos != destination:
		# If another NPC already claimed destination, pick the nearest free neighbor tile
		if GameBoard.is_blocked(destination, self):
			var alt_dest := _find_nearest_free_destination(destination, 3)
			if alt_dest != Vector2i(-1, -1):
				destination = alt_dest
			else:
				objective = false
				break

		if grid_pos == destination:
			break

		var target_cell: Vector2i = GameBoard.path_find(grid_pos, destination)

		# Temporarily blocked (by a wall or another unit in the way)
		if target_cell == grid_pos or target_cell == Vector2i(-1, -1) or GameBoard.is_blocked(target_cell, self):
			blocked_attempts += 1
			if sprite and sprite.animation != "idle":
				sprite.play("idle")

			# Give up only if blocked for several seconds straight
			if blocked_attempts >= max_blocked_retries:
				print(name, " was blocked at ", grid_pos, " -> ", destination)
				objective = false
				break

			# Wait with slight jitter so two NPCs don't retry on the exact same frame
			await get_tree().create_timer(randf_range(0.35, 0.65)).timeout
			if not is_inside_tree():
				return
			continue

		# Path is clear—reset retry counter and claim target_cell atomically
		blocked_attempts = 0
		if not GameBoard.move_unit(grid_pos, target_cell, self):
			continue

		var step: Vector2i = target_cell - grid_pos
		grid_pos = target_cell

		if sprite:
			if step.x < 0:
				sprite.flip_h = true
			elif step.x > 0:
				sprite.flip_h = false
			if sprite.animation != "walk":
				sprite.play("walk")

		var tween := create_tween()
		tween.set_trans(Tween.TRANS_QUAD)
		tween.set_ease(Tween.EASE_OUT)
		tween.tween_property(self, "global_position", GameBoard.grid_to_world(grid_pos), move_duration_per_tile)
		await tween.finished

		if not is_inside_tree():
			return

		if step_pause_duration > 0.0 and grid_pos != destination:
			if sprite:
				sprite.play("idle")
			await get_tree().create_timer(step_pause_duration).timeout
			if not is_inside_tree():
				return

	if grid_pos == destination:
		objective = false
		if _current_waypoint_name == "EXIT":
			is_moving = false
			_despawn_at_exit()
			return

	if sprite:
		sprite.play("idle")
	is_moving = false
	
func set_move_destination(target_cell: Vector2i) -> void:
	destination = target_cell
	current_path.clear()
	objective = true
	
func take_turn() -> void:
	if not objective:
		return
	if Global.get("is_in_dialogue") == true:
		return
	if is_moving:
		return

	if grid_pos == destination:
		objective = false
		return

	var target_cell: Vector2i = GameBoard.path_find(grid_pos, destination)
	print("DEBUG MOVE | grid_pos: ", grid_pos, " -> goal: ", destination, " | next_step: ", target_cell)

	# Stop if path_find returns current cell (blocked/unreachable) or an invalid wall tile
	if target_cell == grid_pos or target_cell == Vector2i(-1, -1) or GameBoard.is_wall(target_cell):
		print("Ren path blocked or finished at: ", target_cell)
		objective = false
		return

	var step: Vector2i = target_cell - grid_pos
	if sprite:
		if step.x < 0:
			sprite.flip_h = true
		elif step.x > 0:
			sprite.flip_h = false

	is_moving = true
	GameBoard.move_unit(grid_pos, target_cell)
	grid_pos = target_cell
	if sprite:
		sprite.play("walk")

	var tween := create_tween()
	tween.tween_property(self, "global_position", GameBoard.grid_to_world(grid_pos), 0.3)
	await tween.finished

	if not is_inside_tree():
		return

	if sprite:
		sprite.play("idle")
	is_moving = false

	if grid_pos == destination:
		objective = false
		
func take_damage(amount: int, type: int) -> void:
	if health_component:
		health_component.damage(amount, type)
	
func _on_died() -> void:
	GameBoard.unregister_unit(grid_pos)
	if death_ani:
		var effect = death_ani.instantiate()
		get_tree().current_scene.add_child(effect)
		effect.global_position = global_position
		effect.play_animation(death_anim_name)
	queue_free()

func _on_day_period_changed(_new_period: Global.DayPeriod) -> void:
	has_story_override = false
	 # Clear temporary AI MOVE_TO overrides when a new time period starts
	_apply_schedule_for_current_period()


func _apply_schedule_for_current_period() -> void:
	if profile == null:
		return

	var period_key: String = Global.get_period_name()
	var target_marker_name: String = profile.daily_schedule.get(period_key, "")

	# Override default schedule if an event is ready to trigger
	var ready_event: String = _get_ready_scenario_id()
	if ready_event != "":
		var char_waypoints: Dictionary = CHARACTER_EVENT_WAYPOINTS.get(profile.character_id, {})
		if char_waypoints.has(ready_event):
			target_marker_name = char_waypoints[ready_event]

	if target_marker_name == "" or target_marker_name == "NONE":
		return

	var marker: Node2D = _find_waypoint_by_name(target_marker_name)
	if marker == null:
		push_warning("Schedule waypoint not found in group 'waypoints': " + target_marker_name)
		return

	_current_waypoint_name = target_marker_name
	var target_cell: Vector2i = GameBoard.world_to_grid(marker.global_position)

	if grid_pos != target_cell:
		set_move_destination(target_cell)
		
func _find_waypoint_by_name(marker_name: String) -> Node2D:
	for wp in get_tree().get_nodes_in_group("waypoints"):
		if wp is Node2D and wp.name == marker_name:
			return wp
	return null

func start_conversation() -> void:
	var dc := _get_dialogue_controller()
	if dc == null or profile == null:
		return

	var scenario_id := _get_active_scenario_for_interaction()
	if not scenario_id.is_empty():
		dc.dump_live_debug_state()
		_play_written_scenario(scenario_id)
		return

	dc.start_conversation(profile, "", self)


func _can_trigger_scenario(scenario_id: String) -> bool:
	var data: Dictionary = REN_SCENARIOS.get(scenario_id, {})
	var allowed_periods: Array = data.get("allowed_periods", [])
	if allowed_periods.is_empty():
		return true
	return Global.get_period_name() in allowed_periods


func get_scenario_menu() -> Dictionary:
	var menu: Dictionary = {}
	for key in REN_SCENARIOS:
		if REN_SCENARIOS[key].get("llm_selectable", true):
			menu[key] = REN_SCENARIOS[key]["menu_desc"]
	return menu


func _play_written_scenario(scenario_id: String) -> void:
	var dc := _get_dialogue_controller()
	if dc == null:
		return

	var data: Dictionary = REN_SCENARIOS.get(scenario_id, {})
	if not data.has("lines"):
		return

	dc.play_written_scenario(
		profile,
		scenario_id,
		data["lines"],
		self,
		data.get("director_prompt", ""),
		data.get("core_memory", "")
	)


func _get_dialogue_controller() -> Node:
	# 1. Check if registered as an Autoload (Project -> Project Settings -> Globals)
	if has_node("/root/DialogueController"):
		return get_node("/root/DialogueController")
	if has_node("/root/DialogController"):
		return get_node("/root/DialogController")

	# 2. Otherwise search the active scene tree (case-insensitive via *)
	var found := get_tree().current_scene.find_child("*Dialog*", true, false)
	if found:
		return found

	push_error("NPC '%s' could not find DialogueController in /root or current_scene!" % name)
	return null

func _find_nearest_free_destination(origin_dest: Vector2i, max_radius: int = 3) -> Vector2i:
	if not GameBoard.is_blocked(origin_dest, self):
		return origin_dest

	var best_cell := Vector2i(-1, -1)
	var best_dist := INF

	for r in range(1, max_radius + 1):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var candidate := origin_dest + Vector2i(dx, dy)
				if not GameBoard.is_blocked(candidate, self):
					var dist := grid_pos.distance_squared_to(candidate)
					if dist < best_dist:
						best_dist = dist
						best_cell = candidate
		if best_cell != Vector2i(-1, -1):
			return best_cell

	return Vector2i(-1, -1)
	
func _get_ready_scenario_id() -> String:
	if profile == null:
		return ""

	# 1. Character-specific guaranteed story events
	if profile.character_id == "ren_blank":
		if Global.current_day in [2, 3] and not profile.played_events.has("UNOPENED_LETTER"):
			if _can_trigger_scenario("UNOPENED_LETTER"):
				return "UNOPENED_LETTER"

	# 2. Any character's Night Reflection queued scenario
	if not profile.pending_scenario.is_empty() and _can_trigger_scenario(profile.pending_scenario):
		return profile.pending_scenario

	return ""
	
func _get_active_scenario_for_interaction() -> String:
	var chosen := _get_ready_scenario_id()
	if chosen != "":
		print("Event is triggered: ", chosen)
		if chosen == profile.pending_scenario:
			profile.pending_scenario = ""
		return chosen

	return ""

func _despawn_at_exit() -> void:
	# Unregister from GameBoard so the EXIT tile doesn't stay blocked
	if GameBoard.has_method("remove_unit"):
		GameBoard.remove_unit(grid_pos)
	elif GameBoard.has_method("vacate_cell"):
		GameBoard.vacate_cell(grid_pos)
	elif "occupied_cells" in GameBoard and GameBoard.occupied_cells is Dictionary:
		GameBoard.occupied_cells.erase(grid_pos)

	queue_free()
	
func snap_to_grid_destination(origin_cell: Vector2i, max_radius: int = 3) -> void:
	var free_cell := _find_nearest_free_destination(origin_cell, max_radius)
	if free_cell == Vector2i(-1, -1):
		free_cell = origin_cell

	var old_cell: Vector2i = grid_pos
	if old_cell != free_cell:
		if GameBoard.has_method("vacate_cell"):
			GameBoard.call("vacate_cell", old_cell, self)
		elif GameBoard.has_method("clear_occupant"):
			GameBoard.call("clear_occupant", old_cell, self)

		if GameBoard.has_method("occupy_cell"):
			GameBoard.call("occupy_cell", free_cell, self)
		elif GameBoard.has_method("set_occupant"):
			GameBoard.call("set_occupant", free_cell, self)
		elif GameBoard.has_method("move_unit"):
			# Only call move_unit if adjacent; otherwise rely on cell helpers above
			if (free_cell - old_cell).length_squared() <= 2.0:
				GameBoard.move_unit(old_cell, free_cell, self)

	grid_pos = free_cell
	destination = free_cell
	objective = false
	is_moving = false
	visible = true
	global_position = GameBoard.grid_to_world(free_cell)

	if "_current_waypoint_name" in self:
		_current_waypoint_name = "CLASSROOM"

	if sprite:
		if sprite.animation != "idle":
			sprite.play("idle")	
