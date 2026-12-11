@tool
extends TileMapLayer

@export var run_cleanup_now: bool = false:
	set(value):
		if value:
			clean_invalid_tiles()
		run_cleanup_now = false

func clean_invalid_tiles() -> void:
	if tile_set == null:
		print("No TileSet assigned to ", name)
		return

	var removed_count := 0
	for cell in get_used_cells():
		var source_id := get_cell_source_id(cell)
		if not tile_set.has_source(source_id):
			erase_cell(cell)
			removed_count += 1
			continue

		var atlas_coords := get_cell_atlas_coords(cell)
		var source := tile_set.get_source(source_id) as TileSetAtlasSource
		if source == null or not source.has_tile(atlas_coords):
			erase_cell(cell)
			removed_count += 1

	print("Finished cleaning %s: removed %d invalid cells." % [name, removed_count])
