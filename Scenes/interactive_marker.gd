extends Area2D

@export var marker_title: String = "Pray at Shrine"
@export var target_npc: NodePath
@export var scenario: String = "PRAY"
@export var one_shot: bool = false

@onready var prompt_label: Label = $PromptLabel
@onready var dc := Global.get_dialogue_controller()

var _player_in_range: bool = false
var _used: bool = false

func _ready() -> void:
	prompt_label.text = "[E] %s" % marker_title
	prompt_label.visible = false
	body_exited.connect(_on_body_exited)
	
func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		_player_in_range = false
		prompt_label.visible = false

func _process(_delta: float) -> void:
	if not _player_in_range or _used:
		return
	if dc == null:
		dc = Global.get_dialogue_controller()
	if dc == null or dc.dialogue_ui.visible:
		return

	if Input.is_action_just_pressed("Interact"):
		_trigger_marker()

func _trigger_marker() -> void:
	if scenario == "PRAY":
		dc.show_choice_prompt(
			"Shrine",
			"Would you like to pray to the shrine?",
			_on_pray_confirmed
		)
		return

	if one_shot:
		_used = true
		visible = false

	var npc := get_node_or_null(target_npc)
	if npc and npc.has_method("trigger_scenario"):
		npc.trigger_scenario(scenario)

func _on_pray_confirmed() -> void:
	if one_shot:
		_used = true
		visible = false

	# Add your shrine prayer effect here (e.g. heal, advance time, add rumor, or trigger Ren):
	print("Player prayed at the shrine!")
		

func _on_body_entered(body: Node2D) -> void:
	if _used:
		return
	if body.is_in_group("player"):
		_player_in_range = true
		prompt_label.visible = true
