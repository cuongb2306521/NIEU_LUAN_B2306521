extends CanvasLayer
@onready var health_bar: TextureProgressBar = $HealthBar
@export var game_over_scene : PackedScene
var tween: Tween

func _ready() -> void:
	var player = get_tree().get_first_node_in_group("Player")
	if player:
		player.health_component.health_changed.connect(_on_health_changed)
	if "max_health" in player.health_component and "current_health" in player.health_component:
			health_bar.max_value = player.health_component.max_health
			health_bar.value = player.health_component.current_health

func _on_health_changed(new_health: int, max_hp: int) -> void:
	return
