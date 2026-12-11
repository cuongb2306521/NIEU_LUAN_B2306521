extends AnimatedSprite2D
@onready var hurt_audio: AudioStreamPlayer2D = $AudioStreamPlayer2D

func play_animation(ani_name: String) -> void:
	play(ani_name)
	hurt_audio.play()
	scale = Vector2(0.5, 0.5)
	rotation = randf_range(0, TAU)
	if ani_name != "mark":
		var tween = create_tween().set_parallel(true)
			
		tween.tween_property(self, "scale", Vector2(2.0, 2.0), 0.5)\
			.set_trans(Tween.TRANS_QUAD)\
			.set_ease(Tween.EASE_OUT)
			
		tween.tween_property(self, "rotation", rotation + deg_to_rad(180), 0.5)\
			.set_trans(Tween.TRANS_QUAD)\
			.set_ease(Tween.EASE_OUT)
				
		tween.tween_property(self, "modulate:a", 0.0, 0.5)
		await get_tree().create_timer(0.7).timeout
	elif ani_name == "mark":
		var tween = create_tween().set_parallel(true)
		tween.tween_property(self, "scale", Vector2(2, 2), 1.5)\
			.set_trans(Tween.TRANS_QUAD)\
			.set_ease(Tween.EASE_OUT)
		await get_tree().create_timer(2).timeout
	queue_free() 
