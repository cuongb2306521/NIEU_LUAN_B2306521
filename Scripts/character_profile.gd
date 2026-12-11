class_name CharacterProfile
extends Resource

@export var character_id: String = "ren_blank"
@export var display_name: String = "Ren Blank"
@export var talk_animation: String = "talk"
@export var default_greeting: String = "..."
@export var played_events: Array[String] = []
var scenario_menu: Dictionary = {}
@export var daily_schedule: Dictionary = {
	"MORNING": "SHRINE",
	"AFTERNOON": "LIBRARY",
	"EVENING": "SHRINE",
	"NIGHT": "COURTYARD"
}

@export_multiline var system_prompt: String = ""
@export var portraits: Dictionary = {}
@export var fallback_lines: Dictionary = {}

# Runtime state (saved to user://academy_save.json)
var trust_score: int = 20
var long_term_memories: Array[String] = []
var chat_history: Array[Dictionary] = []
var pending_scenario: String = ""
