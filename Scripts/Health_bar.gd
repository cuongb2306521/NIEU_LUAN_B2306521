extends TextureProgressBar

@export var health_component: HealthComponent
var tween: Tween
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if health_component:
		# 1. Initialize max value and current value
		min_value = 0
		max_value = health_component.max_health
		value = health_component.current_health
		
		# 2. Connect to the health_changed signal
		health_component.health_changed.connect(_on_health_changed)

func _on_health_changed(new_health: int, max_hp: int) -> void:
	max_value = max_hp
	visible = true
	if tween and tween.is_running():
		tween.kill()

	# 2. Create a new tween sequence
	tween = create_tween()
	
	tween.tween_property(self, "value", new_health, 0.5)\
		.set_trans(Tween.TRANS_QUAD)\
		.set_ease(Tween.EASE_OUT)
	if new_health >= max_hp:
		tween.tween_callback(func(): visible = false)
