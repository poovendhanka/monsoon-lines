class_name MapThumbnail
extends Control
## Compact mini survey-map thumbnail drawn from a MapDefinition for setup cards.

var map_def: MapDefinition = null


func _init(p_map: MapDefinition = null) -> void:
	map_def = p_map
	custom_minimum_size = Vector2(116, 144)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_map(p_map: MapDefinition) -> void:
	map_def = p_map
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SurveyPalette.PAPER_BG, true)
	draw_rect(Rect2(Vector2.ZERO, size), SurveyPalette.INK_SOFT, false, 2.0)
	if map_def == null:
		return
	var cols: int = maxi(1, map_def.width)
	var rows: int = maxi(1, map_def.grid_height)
	var pad: float = 6.0
	var cs: float = floorf(minf((size.x - pad * 2.0) / float(cols), (size.y - pad * 2.0) / float(rows)))
	var ox: float = floorf((size.x - cs * float(cols)) * 0.5)
	var oy: float = floorf((size.y - cs * float(rows)) * 0.5)

	for r: int in range(rows):
		for c: int in range(cols):
			var idx: int = r * cols + c
			var rect := Rect2(ox + c * cs, oy + r * cs, cs, cs)
			draw_rect(rect, SurveyPalette.elev_color(int(map_def.base_height[idx])), true)
			var t: int = int(map_def.tile_type[idx])
			if t == SimTypes.TileType.ROCK:
				draw_rect(rect.grow(-1.0), SurveyPalette.ROCK_BASE, true)
			elif map_def.is_outflow[idx] == 1:
				draw_rect(rect.grow(-1.0), SurveyPalette.OUTFLOW_COLOR, true)
			elif t == SimTypes.TileType.FIELD:
				var col: Color = SurveyPalette.player_color(int(map_def.tile_owner[idx]))
				draw_rect(rect.grow(-1.0), SurveyPalette.CROP_GREEN.lerp(col, 0.45), true)
				draw_rect(rect.grow(-0.5), col, false, 1.5)
			elif idx < map_def.initial_water.size() and map_def.initial_water[idx] > 0:
				draw_rect(rect.grow(-1.0), SurveyPalette.WATER_2, true)
	ContourRenderer.draw_contours(self, Vector2(ox, oy), cs, cols, rows, map_def.base_height, map_def.tile_type)
