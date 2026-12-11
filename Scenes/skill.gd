extends CanvasLayer
@onready var skill_bar: TextureProgressBar = $TextureProgressBar
@onready var player: CharacterBody2D = $"../Turn_Order/Player"
var tween: Tween

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if player:
		player.recharge_bar.connect(change_bar_progress)
		
func change_bar_progress(new_rt: int, max_rt: int) -> void:
	skill_bar.max_value = max_rt
	print(skill_bar.value, new_rt)
	if tween and tween.is_running():
		tween.kill()
		
	tween = create_tween()
	tween.tween_property(skill_bar, "value", new_rt, 1)\
		.set_trans(Tween.TRANS_QUAD)\
		.set_ease(Tween.EASE_OUT)
	await tween.finished
	skill_bar.value = new_rt

func _on_get_ring() -> void:
	visible = true
	
