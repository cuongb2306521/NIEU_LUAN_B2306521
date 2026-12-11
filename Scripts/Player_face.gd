extends AnimatedSprite2D

var check_timer: Timer

func _ready() -> void:
	play("idle")
	
	check_timer = Timer.new()
	check_timer.wait_time = 1.0
	check_timer.one_shot = false
	check_timer.timeout.connect(_on_check_timer_timeout)
	add_child(check_timer)
	
	check_timer.start()


func _on_check_timer_timeout() -> void:
	var roll: int = randi_range(1, 40)
	
	if roll < 4:
		play("blink")
	else:
		play("idle")
