class_name MapView extends Control
## Lays out one act's MapData as an org chart you climb, handles scrolling/input/hover focus, and DRIVES the
## visual pieces: a background, one MapEdgeView per connector, one MapNodeView per node. The pieces own the art
## (your scenes, or built-in fallbacks); this class owns positions, state and animation timing. No game logic here.
##
##   view.setup(run.map)                  # plays the build animation, camera climbing floor by floor
##   view.setup(run.map, false)           # instant (returning from a fight), scrolled to where you are
##   view.node_selected.connect(...)      # the node is NOT entered here; the run flow does map.enter()
##
## Scroll with the wheel or by dragging. Hover a node to light its connectors and fade everything unrelated;
## hover a wing label (bottom strip) to fade the other departments.

signal node_selected(node: MapNodeData)
signal build_finished

@export var map_theme: MapTheme

## All dimensions + connector style live in a MapLayout resource, so layouts are swappable (see map_layout.gd).
@export var layout: MapLayout:
	set(value):
		layout = value
		_lay = value if value != null else MapLayout.new()
		if _map != null:
			apply_layout_change()

@export_group("Scrolling")
@export var wheel_step: float = 60.0
## Higher = snappier camera.
@export var smooth: float = 10.0
## Trackpad two-finger scroll (pan gesture) speed. Raise/lower if it feels too slow/fast on your device.
@export var pan_speed: float = 20.0
## How far a press must move before it counts as a drag (so a slightly shaky tap on a phone still clicks).
@export var drag_threshold: float = 8.0
## Where the focused floor sits in the view (0 = top, 1 = bottom). Below the middle shows more of what's ahead.
@export_range(0.0, 1.0) var focus_anchor: float = 0.7

@export_group("Build animation")
@export var edge_duration: float = 0.07
@export var node_duration: float = 0.10
@export var row_stagger: float = 0.02

var _map: MapData
var _lay: MapLayout = MapLayout.new()
var _default_theme: MapTheme
var _font: Font

var _content: Control          # scrolls
var _background: Node
var _edge_layer: Control
var _node_layer: Control
var _overlay: Control          # fixed: wing labels + tooltip, drawn above everything

var _node_views := {}          # Vector2i -> MapNodeView
var _edge_views: Array[MapEdgeView] = []
var _pos := {}                 # Vector2i -> Vector2 (content space centres)
var _wing_rects_view: Array[Rect2] = []   # wing label hit areas (view space)
var _origin_x := 0.0
var _content_h := 0.0
var _reachable := {}
var _connected := {}

var _scroll := 0.0
var _scroll_target := 0.0
var _build_tween: Tween
var _building := false
var _locked := false
var _hover := MapData.NO_NODE
var _focus_dept: SymbolData.Department = SymbolData.Department.NONE
var _mouse := Vector2.ZERO
var _pressed := false
var _dragging := false
var _press_pos := Vector2.ZERO
var _press_scroll := 0.0
var _pending_animate := false
# Godot turns touches into mouse events by default; if a project turns that off we handle touch ourselves.
var _touch_emulated: bool = ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS      # PASS so wheel/drag we don't use can still bubble up

	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	_edge_layer = Control.new()
	_edge_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_edge_layer)
	_node_layer = Control.new()
	_node_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_node_layer)

	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

func _ready() -> void:
	mouse_exited.connect(func() -> void:
		_hover = MapData.NO_NODE
		_focus_dept = SymbolData.Department.NONE
		_dragging = false
		_pressed = false
		if _map != null:
			_refresh_visuals()
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		_overlay.queue_redraw())
	if _map != null and _pending_animate:
		_pending_animate = false
		play_build()


# =====================================================================================
# PUBLIC
# =====================================================================================

func setup(map: MapData, animate: bool = true) -> void:
	_map = map
	_map.rebuild_index()
	_locked = false
	_hover = MapData.NO_NODE
	_focus_dept = SymbolData.Department.NONE
	_building = false
	if _build_tween != null:
		_build_tween.kill()
	_rebuild_views()
	refresh()
	_set_scroll_now(_max_scroll())
	_pending_animate = false
	if animate:
		for v: MapNodeView in _node_views.values():
			v.hide_for_build()
		for e in _edge_views:
			e.set_progress(0.0)
		if is_inside_tree():
			play_build()
		else:
			_pending_animate = true
	else:
		_show_all()
		_set_scroll_now(_rest_scroll())

## Call after the map's progress changed to update highlights.
func refresh() -> void:
	_reachable.clear()
	if _map != null:
		for n in _map.reachable():
			_reachable[n.id()] = true
		_refresh_visuals()

func set_locked(value: bool) -> void:
	_locked = value

func skip_build() -> void:
	if _build_tween != null:
		_build_tween.kill()
	_show_all()
	_scroll_target = _rest_scroll()

## Rebuilds the views after MapView.layout (or its contents) changed. No build animation replay.
func apply_layout_change() -> void:
	if _map == null:
		return
	var was_building := _building
	if _build_tween != null:
		_build_tween.kill()
	_building = was_building
	_rebuild_views()
	_show_all()
	refresh()
	_set_scroll_now(_rest_scroll())

func scroll_to_current(animated: bool = true) -> void:
	if animated:
		_scroll_target = _rest_scroll()
	else:
		_set_scroll_now(_rest_scroll())

func scroll_by(delta_y: float) -> void:
	_scroll_target = clampf(_scroll_target + delta_y, 0.0, _max_scroll())


# =====================================================================================
# LAYOUT
# =====================================================================================

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _map != null:
		_apply_layout()

func _boss_y() -> float:
	return _lay.margin.y + _lay.boss_size.y * 0.5

func _top_floor_y() -> float:
	return _boss_y() + _lay.boss_size.y * 0.5 + _lay.boss_gap + _lay.node_size.y * 0.5

func _floor_y(row: int) -> float:
	return _top_floor_y() + (_map.floors - 1 - row) * _lay.row_spacing

func _row_y(row: int) -> float:
	return _boss_y() if row == _map.boss_row() else _floor_y(row)

func _view_h() -> float:
	return maxf(size.y - _lay.wing_strip_height, 1.0)

func _max_scroll() -> float:
	return maxf(0.0, _content_h - _view_h())

func _size_of(n: MapNodeData) -> Vector2:
	return _lay.boss_size if n.type == MapNodeData.Type.BOSS else _lay.node_size

func _theme() -> MapTheme:
	if map_theme != null:
		return map_theme
	if _default_theme == null:
		_default_theme = MapTheme.new()
	return _default_theme

func _compute_positions() -> void:
	_pos.clear()
	var span := (_map.columns - 1) * _lay.col_spacing
	_origin_x = (size.x - span) * 0.5
	_content_h = _floor_y(0) + _lay.node_size.y * 0.5 + 16.0 + _lay.margin.y
	for n in _map.nodes:
		if n.row == _map.boss_row():
			_pos[n.id()] = Vector2(_origin_x + span * 0.5, _boss_y())
		else:
			_pos[n.id()] = Vector2(_origin_x + n.col * _lay.col_spacing, _floor_y(n.row))

# Positions every view and tells the background about the geometry. Safe to call on every resize.
func _apply_layout() -> void:
	_compute_positions()
	_content.size = Vector2(size.x, _content_h)
	for id in _node_views:
		var v: MapNodeView = _node_views[id]
		v.position = _pos[id] - v.size * 0.5
	for e in _edge_views:
		var na := _map.get_node_at(e.from_id)
		var nb := _map.get_node_at(e.to_id)
		e.set_endpoints(_pos[e.from_id], _pos[e.to_id],
			_size_of(na).y * 0.5 + _lay.chamfer_stub, _size_of(nb).y * 0.5 + _lay.chamfer_stub)
	_layout_background()
	_scroll_target = clampf(_scroll_target, 0.0, _max_scroll())
	_scroll = clampf(_scroll, 0.0, _max_scroll())
	_content.position.y = -roundf(_scroll)
	_overlay.queue_redraw()

func _layout_background() -> void:
	var span := (_map.columns - 1) * _lay.col_spacing
	var left := _origin_x - _lay.col_spacing * 0.5
	var top := _top_floor_y() - _lay.node_size.y * 0.5 - 4.0
	var bottom := _floor_y(0) + _lay.node_size.y * 0.5 + 4.0
	var rects: Array[Rect2] = []
	for w in _map.wing_count():
		rects.append(Rect2(left + w * _map.columns_per_wing * _lay.col_spacing, top,
			_map.columns_per_wing * _lay.col_spacing, bottom - top))
	var ys := PackedFloat32Array()
	for r in _map.floors:
		ys.append(_floor_y(r))
	var info := {
		"content_size": Vector2(size.x, _content_h),
		"wing_rects": rects,
		"wing_departments": _map.wing_departments,
		"floor_ys": ys,
		"boss_y": _boss_y(),
		"left": left,
		"right": _origin_x + span + _lay.col_spacing * 0.5,
		"theme": _theme(),
	}
	if _background != null and _background.has_method("layout"):
		_background.layout(info)
	elif _background is Control:
		_background.size = info["content_size"]


# =====================================================================================
# VIEWS
# =====================================================================================

func _rebuild_views() -> void:
	for layer: Node in [_edge_layer, _node_layer]:
		for c in layer.get_children():
			layer.remove_child(c)
			c.queue_free()
	if _background != null:
		_content.remove_child(_background)
		_background.queue_free()
		_background = null
	_node_views.clear()
	_edge_views.clear()

	var th := _theme()
	_compute_positions()

	if th.background_scene != null:
		_background = th.background_scene.instantiate()
	else:
		_background = MapBackdrop.new()
	_content.add_child(_background)
	_content.move_child(_background, 0)

	for n in _map.nodes:
		for t in n.next:
			var e := MapEdgeView.new()
			_edge_layer.add_child(e)
			e.setup(n.id(), t, th, th.edge_scene, _lay.path_style)
			_edge_views.append(e)
	for n in _map.nodes:
		var v := MapNodeView.new()
		_node_layer.add_child(v)
		v.setup(n, th, th.node_scene_for(n.type), _size_of(n), _lay.scale_art_to_node)
		_node_views[n.id()] = v
	_apply_layout()


func _state_of(n: MapNodeData) -> MapNodeView.State:
	var id := n.id()
	if _map.has_started() and id == _map.current:
		return MapNodeView.State.CURRENT
	if _map.is_visited(id):
		return MapNodeView.State.VISITED
	if _reachable.has(id):
		return MapNodeView.State.REACHABLE
	if _map.has_started() and n.row <= _map.current.x:
		return MapNodeView.State.PAST
	return MapNodeView.State.FUTURE

func _edge_kind(a: MapNodeData, to_id: Vector2i) -> MapEdgeView.Kind:
	if _map.is_visited(a.id()) and _map.is_visited(to_id):
		return MapEdgeView.Kind.WALKED
	if _map.has_started() and a.id() == _map.current:
		return MapEdgeView.Kind.AVAILABLE
	if to_id.x == _map.boss_row():
		return MapEdgeView.Kind.BOSS
	if _map.has_started() and a.row <= _map.current.x:
		return MapEdgeView.Kind.PAST
	return MapEdgeView.Kind.IDLE

# Pushes state / focus into every view. Event-driven (progress, hover), not per frame.
func _refresh_visuals() -> void:
	if _map == null or _node_views.is_empty():
		return
	var th := _theme()
	_connected.clear()
	if _hover != MapData.NO_NODE:
		for t in _map.get_node_at(_hover).next:
			_connected[t] = true
		for p in _map.parents_of(_hover):
			_connected[p.id()] = true
	var dept_focus := _focus_dept != SymbolData.Department.NONE

	for n in _map.nodes:
		var v: MapNodeView = _node_views[n.id()]
		v.set_state(_state_of(n))
		v.set_hovered(n.id() == _hover)
		var d := 1.0
		if _hover != MapData.NO_NODE:
			d = 1.0 if (n.id() == _hover or _connected.has(n.id())) else th.dim_nodes
		elif dept_focus:
			d = 1.0 if n.department == _focus_dept else th.dim_nodes
		v.set_dim(d)

	for e in _edge_views:
		var a := _map.get_node_at(e.from_id)
		var b := _map.get_node_at(e.to_id)
		e.set_kind(_edge_kind(a, e.to_id))
		var touching := _hover != MapData.NO_NODE and (e.from_id == _hover or e.to_id == _hover)
		e.set_highlight(touching)
		var d := 1.0
		if _hover != MapData.NO_NODE:
			d = 1.0 if touching else th.dim_edges
		elif dept_focus:
			d = 1.0 if (a.department == _focus_dept or b.department == _focus_dept) else th.dim_edges
		e.set_dim(d)


# =====================================================================================
# BUILD ANIMATION: floor by floor, connectors grow in, then that floor's nodes pop in, camera climbing with it
# =====================================================================================

func play_build() -> void:
	if _map == null:
		return
	if _build_tween != null:
		_build_tween.kill()
	_building = true
	for v: MapNodeView in _node_views.values():
		v.hide_for_build()
	for e in _edge_views:
		e.set_progress(0.0)
	_set_scroll_now(_max_scroll())

	_build_tween = create_tween()
	_build_tween.set_parallel(false)
	for r in _map.rows():
		var incoming: Array[MapEdgeView] = []
		for e in _edge_views:
			if e.to_id.x == r:
				incoming.append(e)
		if not incoming.is_empty():
			_build_tween.set_parallel(true)
			for e in incoming:
				_build_tween.tween_method(e.set_progress, 0.0, 1.0, edge_duration) \
					.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			_build_tween.set_parallel(false)
			_build_tween.tween_interval(edge_duration * 0.2)

		_build_tween.set_parallel(true)
		_build_tween.tween_callback(_camera_to_row.bind(r))
		for n in _map.nodes_in_row(r):
			_build_tween.tween_callback(_node_views[n.id()].reveal)
		_build_tween.set_parallel(false)
		_build_tween.tween_interval(node_duration + row_stagger)
	_build_tween.finished.connect(_finish_build)

func _camera_to_row(r: int) -> void:
	_scroll_target = _scroll_for_row(r)

func _finish_build() -> void:
	_show_all()
	_scroll_target = _rest_scroll()     # glide back down to where the player starts / currently is

func _show_all() -> void:
	for v: MapNodeView in _node_views.values():
		v.show_instant()
	for e in _edge_views:
		e.set_progress(1.0)
	var was_building := _building
	_building = false
	_refresh_visuals()
	if was_building:
		build_finished.emit()


# =====================================================================================
# SCROLL + INPUT
# =====================================================================================

func _scroll_for_row(r: int) -> float:
	return clampf(_row_y(r) - _view_h() * focus_anchor, 0.0, _max_scroll())

func _rest_scroll() -> float:
	if _map.has_started():
		return _scroll_for_row(_map.current.x)
	return _max_scroll()

func _set_scroll_now(y: float) -> void:
	_scroll = clampf(y, 0.0, _max_scroll())
	_scroll_target = _scroll
	_content.position.y = -roundf(_scroll)

func _process(delta: float) -> void:
	if _map == null:
		return
	if absf(_scroll - _scroll_target) > 0.4:
		_scroll = lerpf(_scroll, _scroll_target, 1.0 - exp(-delta * smooth))
	elif _scroll != _scroll_target:
		_scroll = _scroll_target
	else:
		return
	_content.position.y = -roundf(_scroll)
	_update_hover()                  # content moved under a still mouse

func _gui_input(event: InputEvent) -> void:
	if _map == null:
		return
	if event is InputEventMouseMotion:
		_on_move(event.position)
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					# `factor` is small on trackpads that send wheel clicks, 1.0 on a real wheel
					scroll_by(-wheel_step * maxf(event.factor, 0.05))
					accept_event()
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					scroll_by(wheel_step * maxf(event.factor, 0.05))
					accept_event()
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_on_press(event.position)
				else:
					_on_release(event.position)
	elif event is InputEventPanGesture:
		# Two-finger trackpad scroll (macOS, many Windows/Linux precision touchpads). Follows the finger directly.
		_set_scroll_now(_scroll + event.delta.y * pan_speed)
		_update_hover()
		accept_event()
	elif not _touch_emulated:
		if event is InputEventScreenTouch:
			if event.pressed:
				_on_press(event.position)
			else:
				_on_release(event.position)
		elif event is InputEventScreenDrag:
			_on_move(event.position)

func _on_press(pos: Vector2) -> void:
	_mouse = pos
	_pressed = true
	_dragging = false
	_press_pos = pos
	_press_scroll = _scroll

func _on_move(pos: Vector2) -> void:
	_mouse = pos
	if _pressed and not _dragging and (pos - _press_pos).length() > drag_threshold:
		_dragging = true
	if _dragging:
		_set_scroll_now(_press_scroll - (pos.y - _press_pos.y))
	_update_hover()

func _on_release(pos: Vector2) -> void:
	var was_click := _pressed and not _dragging
	_pressed = false
	_dragging = false
	if was_click:
		_click(pos)

func _click(p: Vector2) -> void:
	if _building:
		skip_build()                 # click while it's building = skip ahead
		return
	if _locked:
		return
	var id := _node_at(p)
	if _reachable.has(id):
		_select(_map.get_node_at(id))

func _select(n: MapNodeData) -> void:
	_locked = true
	var wait: float = _node_views[n.id()].select()
	await get_tree().create_timer(wait).timeout
	node_selected.emit(n)

# Nodes are hit-tested here (not by the art), so any scene works without collision shapes.
func _node_at(p: Vector2) -> Vector2i:
	if p.y > size.y - _lay.wing_strip_height:
		return MapData.NO_NODE
	var cp := Vector2(p.x, p.y + roundf(_scroll))
	var best := MapData.NO_NODE
	var best_dist := INF
	for n in _map.nodes:
		if not _node_views[n.id()].revealed:
			continue
		var c: Vector2 = _pos[n.id()]
		var half := _size_of(n) * 0.5 + Vector2(3, 3)
		if absf(cp.x - c.x) <= half.x and absf(cp.y - c.y) <= half.y:
			var d := cp.distance_to(c)
			if d < best_dist:
				best = n.id()
				best_dist = d
	return best

func _wing_dept_at(p: Vector2) -> SymbolData.Department:
	for i in _wing_rects_view.size():
		if _wing_rects_view[i].has_point(p):
			return _map.department_of_wing(i)
	return SymbolData.Department.NONE

func _update_hover() -> void:
	if _map == null or _building:
		return
	var id := _node_at(_mouse)
	var dept := _wing_dept_at(_mouse)
	if id != _hover or dept != _focus_dept:
		_hover = id
		_focus_dept = dept
		_refresh_visuals()
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _reachable.has(_hover) and not _locked \
		else Control.CURSOR_ARROW
	_overlay.queue_redraw()


# =====================================================================================
# OVERLAY (fixed on screen): wing labels strip + tooltip
# =====================================================================================

func _a(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)

func _draw_overlay() -> void:
	if _map == null:
		return
	var th := _theme()
	_font = th.font if th.font != null else ThemeDB.fallback_font
	_draw_wing_strip(th)
	_draw_tooltip(th)

func _draw_wing_strip(th: MapTheme) -> void:
	var top := size.y - _lay.wing_strip_height
	_overlay.draw_rect(Rect2(0, top, size.x, _lay.wing_strip_height), _a(th.backdrop, 0.94))
	_overlay.draw_line(Vector2(0, top), Vector2(size.x, top), th.floor_line, 1.0)
	_wing_rects_view.clear()
	var wing_w := _map.columns_per_wing * _lay.col_spacing
	for w in _map.wing_count():
		var dept := _map.department_of_wing(w)
		var x0 := _origin_x - _lay.col_spacing * 0.5 + w * wing_w
		var rect := Rect2(x0, top, wing_w, _lay.wing_strip_height)
		_wing_rects_view.append(rect)
		var focused := _focus_dept == dept
		var label := MapTheme.dept_name(dept).to_upper()
		var tw := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		var cx := rect.get_center().x
		var y := top + 12.0
		var col := th.text if focused else th.text_dim
		var gs := th.glyph_size
		var badge := Rect2(Vector2(cx - tw * 0.5 - gs.x - 3, y - gs.y + 1), gs)
		_overlay.draw_rect(badge.grow(1.0), Color(0.043, 0.027, 0.078, 0.9))
		var tex := th.glyph_for(dept)
		if tex != null:
			_overlay.draw_texture_rect(tex, badge, false, col)
		else:
			_overlay.draw_string(_font, Vector2(badge.position.x + 1, badge.end.y - 0.5), MapTheme.dept_letter(dept),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 8, col)
		_overlay.draw_string(_font, Vector2(cx - tw * 0.5, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, col)

func _draw_tooltip(th: MapTheme) -> void:
	if _hover == MapData.NO_NODE or _building or _dragging:
		return
	var n := _map.get_node_at(_hover)
	var lines: Array = []     # [text, color, font size]
	lines.append([MapNodeData.type_label(n.type), th.text, 10])
	if n.type == MapNodeData.Type.BOSS:
		lines.append(["End of act %d" % _map.act, th.text_dim, 8])
	else:
		var sub := "Floor %d" % n.floor_number()
		if n.department != SymbolData.Department.NONE:
			sub += "  /  %s wing" % MapTheme.dept_name(n.department)
		lines.append([sub, th.text_dim, 8])
	lines.append([th.hint_for(n.type), th.text_dim, 8])
	match _state_of(n):
		MapNodeView.State.REACHABLE:
			lines.append(["Click to enter", th.highlight, 8])
		MapNodeView.State.VISITED, MapNodeView.State.CURRENT:
			lines.append(["Visited", th.text_dim, 8])
		MapNodeView.State.PAST:
			lines.append(["Skipped", th.text_dim, 8])
		_:
			lines.append(["Pick a first-floor node to begin" if not _map.has_started() else "Not reachable from here", th.text_dim, 8])

	var w := 0.0
	for l in lines:
		w = maxf(w, _font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[2]).x)
	w += 12.0
	var h := 8.0 + 12.0 * lines.size()
	var p := _mouse + Vector2(12, 12)
	if p.x + w > size.x:
		p.x = _mouse.x - w - 8
	if p.y + h > size.y - _lay.wing_strip_height:
		p.y = _mouse.y - h - 8
	_overlay.draw_rect(Rect2(p, Vector2(w, h)), _a(th.tooltip_bg, 0.96))
	_overlay.draw_rect(Rect2(p, Vector2(w, h)), th.node_border, false, 1.0)
	var y := p.y + 11.0
	for l in lines:
		_overlay.draw_string(_font, Vector2(p.x + 6, y), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[2], l[1])
		y += 12.0
