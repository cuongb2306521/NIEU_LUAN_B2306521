class_name HealthComponent
extends Node

signal health_changed(current_health: int, max_health: int)
signal died

@export var hit_effect_scene: PackedScene = preload("uid://cdo2preg8mg2")
var max_health: int
var current_health: int

func initialize(mhp: int, chp: int) -> void:
	max_health = mhp
	current_health = chp
	health_changed.emit(current_health, max_health)
	
func damage(amount: int, type: int) -> void:
	current_health = clampi(current_health - amount, 0, max_health)
	health_changed.emit(current_health, max_health)
	
	print(get_parent().name, " took ", amount, " damage. HP: ", current_health, "/", max_health, "/", type)
	if type == 1:
		_spawn_hit_effect("blunt")
	if type == 2:
		_spawn_hit_effect("burn")
	if type == 3:
		_spawn_hit_effect("mark")
	if current_health <= 0:
		died.emit()

func heal(amount: int) -> void:
	current_health = clampi(current_health + amount, 0, max_health)
	health_changed.emit(current_health, max_health)

func _spawn_hit_effect(type: String) -> void:
	if hit_effect_scene and get_parent() is Node2D:
		var effect = hit_effect_scene.instantiate()
		get_tree().current_scene.add_child(effect)
		effect.global_position = get_parent().global_position
		effect.play_animation(type)
		# 1. Set initial scale and optional random starting rotation
	
	
