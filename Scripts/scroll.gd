extends CanvasLayer

@onready var close_button: Button = $Close_button

func _ready() -> void:
	close_button.pressed.connect(_on_button_pressed)

func _on_button_pressed() -> void:
	queue_free()
