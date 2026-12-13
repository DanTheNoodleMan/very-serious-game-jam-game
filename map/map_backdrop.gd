class_name MapBackdrop extends Control
## Built-in map background: faint wing bands, floor lines and floor numbers. Used when MapTheme.background_scene is empty.
## MapView calls layout(info) whenever the map is laid out. Your own background scene can have the same method
## on its root script to get the same information:
##   info.content_size : Vector2        full scrollable size
##   info.wing_rects   : Array[Rect2]   one per wing, covering the floors (content space)
##   info.wing_departments : Array      department of each wing
##   info.floor_ys     : PackedFloat32Array   y of each floor, index 0 = first floor
##   info.boss_y       : float
##   info.left / info.right : float     horizontal extent of the node columns
##   info.theme        : MapTheme

var _info := {}
var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func layout(info: Dictionary) -> void:
	_info = info
	size = info["content_size"]
	queue_redraw()

func _draw() -> void:
	if _info.is_empty():
		return
	var th: MapTheme = _info["theme"]
	_font = th.font if th.font != null else ThemeDB.fallback_font
	var rects: Array = _info["wing_rects"]
	for i in rects.size():
		if i % 2 == 1:
			draw_rect(rects[i], th.wing_band)
	var ys: PackedFloat32Array = _info["floor_ys"]
	for i in ys.size():
		draw_line(Vector2(_info["left"], ys[i]), Vector2(_info["right"], ys[i]), th.floor_line, 1.0)
		draw_string(_font, Vector2(_info["left"] - 18, ys[i] + 3), "%d" % (i + 1),
			HORIZONTAL_ALIGNMENT_RIGHT, 14, 8, th.text_dim)
