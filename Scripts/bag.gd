extends Area2D

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("Player"):
		print("Felix picked up a bag!")
		if body.has_method("pick_up"):
			body.pick_up("bag")
		
		queue_free()
