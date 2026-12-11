extends Node2D

@onready var floor_layer: TileMapLayer = $FloorLayer
@onready var wall_layer: TileMapLayer = $WallLayer
@onready var player: CharacterBody2D = $Turn_Order/Player
@onready var day_night_tint: CanvasModulate = $DayNightTint

func _ready() -> void:
	Global.player = player
	day_night_tint.visible = true
	GameBoard.set_up(floor_layer)
	
	if wall_layer:
		for wall_cell in wall_layer.get_used_cells():
			GameBoard.set_up_wall(wall_cell, true)
