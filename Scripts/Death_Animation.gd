extends AnimatedSprite2D
@onready var death_audio: AudioStreamPlayer2D = $AudioStreamPlayer2D

func play_animation(ani_name: String) -> void:
	if death_audio and death_audio.stream:
		death_audio.play()
		
	play(ani_name)
	animation_finished.connect(queue_free)
	if death_audio and death_audio.is_playing():
		await death_audio.finished
	queue_free()
