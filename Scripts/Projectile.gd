extends Node2D
@export var speed : float = 5.0
@export var damage : int = 1
var direction : Vector2 = Vector2.ZERO

# Called when the node enters the scene tree for the first time.
func _process(delta: float) -> void:
	global_position += direction * speed * delta
	
