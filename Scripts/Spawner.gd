extends Node

var astar: AStarGrid2D
var max_attempt:int = 2
var max_mobs: int = 3
@onready var floor_layer: TileMapLayer = $"../../FloorLayer"
@onready var player: CharacterBody2D = $"../Player"
@export var mob_scenes: Array[PackedScene] = []

func _ready() -> void:
	await get_tree().process_frame
	astar = GameBoard.astar
	player.turn_finished.connect(spawn_mob)
	
func spawn_mob() -> void:
	if not astar or mob_scenes.is_empty():
		return
	if get_tree().get_nodes_in_group("Enemies").size() >= max_mobs or get_tree().get_nodes_in_group("Boss").size() > 0:
		print("Too many mobs")
		return
	var valid_tile: bool = false
	var spawn_tile: Vector2i
	var attempt: int = 0
	while not valid_tile and attempt < max_attempt:
		attempt += 1
		
		var rand_x = randi_range(0, astar.region.size.x - 1)
		var rand_y = randi_range(0, astar.region.size.y - 1)
		var candidate_tile = Vector2i(rand_x, rand_y) + astar.region.position
		
		if astar.is_in_boundsv(candidate_tile) and not astar.is_point_solid(candidate_tile):
			if is_off_screen(candidate_tile):	
				spawn_tile = candidate_tile
				valid_tile = true
				break
	
	if valid_tile:
		print("Spawning mob at tile:", spawn_tile)
		var random_mob_scene: PackedScene = mob_scenes.pick_random()
		var mob = random_mob_scene.instantiate()
		var enemies_container = get_tree().current_scene.find_child("Enemies")
		if enemies_container:
			enemies_container.add_child(mob)
		else:
			get_tree().current_scene.add_child(mob)
			
		mob.global_position = floor_layer.map_to_local(spawn_tile)
		mob.add_to_group("Enemies")

func is_off_screen(tile: Vector2i, margin: float = 64.0) -> bool:
	var world_pos = floor_layer.map_to_local(tile)
	var screen_pos = get_viewport().get_canvas_transform() * world_pos
	var visible_rect = get_viewport().get_visible_rect().grow(margin)
	return not visible_rect.has_point(screen_pos)
