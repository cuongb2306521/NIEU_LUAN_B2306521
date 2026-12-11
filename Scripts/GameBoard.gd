extends Node2D

enum tile_type { EMPTY, WALL, UNIT, ERROR }
var grid: Dictionary = {}
var entity: Dictionary = {}
var grid_map: Vector2i = Vector2i(50, 50)
var tile_map: TileMapLayer = null
const tile_size: int = 512
var astar: AStarGrid2D
var is_ready: bool = false

func set_up(layer: TileMapLayer) -> void:
	tile_map = layer
	astar = AStarGrid2D.new()
	var map_bounds: Rect2i = tile_map.get_used_rect()
	astar.region = map_bounds
	astar.cell_size = Vector2(tile_size, tile_size)
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.update()

	grid.clear()
	entity.clear()

	for x in range(map_bounds.position.x, map_bounds.end.x):
		for y in range(map_bounds.position.y, map_bounds.end.y):
			grid[Vector2i(x, y)] = tile_type.EMPTY

	is_ready = true

func set_up_wall(cell: Vector2i, solid: bool) -> void:
	grid[cell] = tile_type.WALL if solid else tile_type.EMPTY
	if astar and astar.is_in_bounds(cell.x, cell.y):
		astar.set_point_solid(cell, solid)

func is_blocked(cell: Vector2i, ignore_unit: Node = null) -> bool:
	var status: tile_type = grid.get(cell, tile_type.ERROR)
	if status == tile_type.ERROR or status == tile_type.WALL:
		return true
	if entity.has(cell) and entity[cell] != ignore_unit:
		return true
	return false

func path_find(from_cell: Vector2i, to_cell: Vector2i) -> Vector2i:
	if not astar or not astar.is_in_bounds(from_cell.x, from_cell.y) or not astar.is_in_bounds(to_cell.x, to_cell.y):
		return from_cell

	# Do NOT unlock to_cell if another unit/wall is already occupying it!
	if is_blocked(to_cell):
		return from_cell

	var was_start_solid := astar.is_point_solid(from_cell)
	astar.set_point_solid(from_cell, false)

	var path: Array[Vector2i] = astar.get_id_path(from_cell, to_cell)
	astar.set_point_solid(from_cell, was_start_solid)

	if path.size() >= 2:
		return path[1]
	return from_cell

func register_unit(cell: Vector2i, unit: Node) -> Vector2i:
	var spawn_cell := cell
	# If spawn cell is occupied by a wall or another unit, shift to nearest open neighbor
	if is_blocked(spawn_cell, unit):
		for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP, Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			if not is_blocked(cell + dir, unit):
				spawn_cell = cell + dir
				break

	grid[spawn_cell] = tile_type.UNIT
	entity[spawn_cell] = unit
	if astar and astar.is_in_bounds(spawn_cell.x, spawn_cell.y):
		astar.set_point_solid(spawn_cell, true)
	return spawn_cell

func unregister_unit(cell: Vector2i, unit: Node = null) -> void:
	if unit != null and entity.get(cell) != unit:
		return
	grid[cell] = tile_type.EMPTY
	entity.erase(cell)
	if astar and astar.is_in_bounds(cell.x, cell.y):
		astar.set_point_solid(cell, false)

func move_unit(from_cell: Vector2i, to_cell: Vector2i, unit: Node = null) -> bool:
	# Refuse to move onto an occupied/wall tile
	if is_blocked(to_cell, unit):
		return false

	var moving_unit: Node = entity.get(from_cell, unit)
	if entity.has(from_cell) and (unit == null or entity[from_cell] == unit):
		entity.erase(from_cell)
		grid[from_cell] = tile_type.EMPTY
		if astar and astar.is_in_bounds(from_cell.x, from_cell.y):
			astar.set_point_solid(from_cell, false)

	if moving_unit != null:
		entity[to_cell] = moving_unit
		grid[to_cell] = tile_type.UNIT
		if astar and astar.is_in_bounds(to_cell.x, to_cell.y):
			astar.set_point_solid(to_cell, true)
		return true

	return false

func is_wall(cell: Vector2i) -> bool:
	return grid.get(cell, tile_type.ERROR) == tile_type.WALL

func is_empty(cell: Vector2i) -> bool:
	return grid.get(cell, tile_type.ERROR) == tile_type.EMPTY and not entity.has(cell)

func is_unit(cell: Vector2i) -> bool:
	return grid.get(cell, tile_type.ERROR) == tile_type.UNIT

func get_occupant(cell: Vector2i) -> Variant:
	return entity.get(cell, null)

func world_to_grid(world_pos: Vector2) -> Vector2i:
	if not ensure_ready():
		push_error("GameBoard: tile_map missing in world_to_grid!")
		return Vector2i.ZERO
	return tile_map.local_to_map(world_pos)

func grid_to_world(grid_cell: Vector2i) -> Vector2:
	if not ensure_ready():
		push_error("GameBoard: tile_map missing in grid_to_world!")
		return Vector2.ZERO
	return tile_map.map_to_local(grid_cell)

func set_up_enemy(p_grid_pos: Vector2i) -> void:
	global_position = GameBoard.grid_to_world(p_grid_pos)
	GameBoard.register_unit(p_grid_pos, self)

func attack_cell(attacker_cell: Vector2i, target_cell: Vector2i, damage_amount: int, type: int) -> void:
	var occupant = GameBoard.get_occupant(target_cell)
	var attacker = GameBoard.get_occupant(attacker_cell)

func ensure_ready() -> bool:
	if is_instance_valid(tile_map) and astar != null:
		return true

	# Auto-locate the Floor/Ground TileMapLayer in the active scene
	var scene := get_tree().current_scene
	if scene == null:
		return false

	var layer: TileMapLayer = null
	if Global.get("floor_layer") != null and is_instance_valid(Global.floor_layer):
		layer = Global.floor_layer
	else:
		# Prefer a layer named Floor/Ground, otherwise grab the first TileMapLayer
		layer = scene.find_child("*Floor*", true, false) as TileMapLayer
		if layer == null:
			layer = scene.find_child("*Ground*", true, false) as TileMapLayer
		if layer == null:
			var layers := scene.find_children("*", "TileMapLayer", true, false)
			if layers.size() > 0:
				layer = layers[0] as TileMapLayer

	if layer != null:
		set_up(layer)
		return true

	return false
