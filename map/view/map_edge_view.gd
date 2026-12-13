class_name MapEdgeView extends Control
## One connector between two nodes. Code decides the PATH (elbow or straight) and the grow-in; art decides the STROKE.
##
## YOUR ART: give MapTheme an edge_scene that is a Line2D (or contains a Line2D named "Line"). Set its texture,
## texture mode (Tile), width, joint/cap modes and filter in the editor. The code only writes its points and tints
## it per state (idle / available / walked / skipped) through modulate, so a white or neutral texture works best.
## With no scene assigned, a plain Line2D is created.

enum Kind { IDLE, AVAILABLE, WALKED, PAST, BOSS }
enum PathStyle { ELBOW, STRAIGHT, CHAMFER }

var from_id: Vector2i
var to_id: Vector2i
var line: Line2D
var kind: Kind = Kind.IDLE
var dim := 1.0
var highlighted := false

var _theme: MapTheme
var _a := Vector2.ZERO
var _b := Vector2.ZERO
var _progress := 1.0
var _style: PathStyle = PathStyle.ELBOW
var _stub_a := 0.0     # CHAMFER: vertical stub length at each end
var _stub_b := 0.0
var _custom := false
var _t := 0.0


func setup(from: Vector2i, to: Vector2i, theme: MapTheme, art_scene: PackedScene, style: PathStyle) -> void:
	from_id = from
	to_id = to
	_theme = theme
	_style = style
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if art_scene != null:
		var art := art_scene.instantiate()
		add_child(art)
		line = art as Line2D
		if line == null:
			line = art.find_child("Line", true, false) as Line2D
		_custom = line != null
		if not _custom:
			push_warning("MapTheme.edge_scene needs a Line2D (root, or a descendant named \"Line\"). Using the built-in line.")
	if line == null:
		line = Line2D.new()
		line.width = theme.edge_width
		line.joint_mode = Line2D.LINE_JOINT_SHARP
		line.default_color = Color.WHITE
		add_child(line)
	_apply_look()

func set_endpoints(a: Vector2, b: Vector2, stub_a: float = 0.0, stub_b: float = 0.0) -> void:
	_a = a
	_b = b
	_stub_a = stub_a
	_stub_b = stub_b
	_update_points()

func set_style(style: PathStyle) -> void:
	_style = style
	_update_points()

func set_progress(p: float) -> void:
	_progress = clampf(p, 0.0, 1.0)
	_update_points()

func set_kind(k: Kind) -> void:
	kind = k
	_apply_look()

func set_dim(d: float) -> void:
	dim = d
	_apply_look()

func set_highlight(h: bool) -> void:
	if h == highlighted:
		return
	highlighted = h
	if h:
		get_parent().move_child(self, -1)       # draw the focused connector on top of its neighbours
	_apply_look()

func _process(delta: float) -> void:
	_t += delta
	if kind == Kind.AVAILABLE and not highlighted:
		var c := _theme.edge_available
		if _custom and not _theme.tint_custom_edges:
			c = Color.WHITE
		modulate = Color(c.r, c.g, c.b, c.a * dim * (0.7 + 0.3 * sin(_t * 5.0)))

func _apply_look() -> void:
	if _theme == null:
		return
	var c := _theme.edge_idle
	var w := _theme.edge_width
	match kind:
		Kind.AVAILABLE:
			c = _theme.edge_available
			w *= 1.15
		Kind.WALKED:
			c = _theme.edge_walked
			w *= 1.15
		Kind.PAST:
			c = Color(c.r, c.g, c.b, c.a * 0.5)
		Kind.BOSS:
			c = Color(_theme.boss_accent.r, _theme.boss_accent.g, _theme.boss_accent.b, 0.4)
	if highlighted:
		c = _theme.edge_available
		w *= 1.3
	if _custom and not _theme.tint_custom_edges:
		c = Color(1, 1, 1, _art_alpha())          # keep the artist's colours, only fade per state
	modulate = Color(c.r, c.g, c.b, c.a * dim)
	if not _custom:
		line.width = w
	set_process(kind == Kind.AVAILABLE and not highlighted)

func _art_alpha() -> float:
	if highlighted:
		return 1.0
	match kind:
		Kind.AVAILABLE, Kind.WALKED: return 1.0
		Kind.PAST: return 0.3
		Kind.BOSS: return 0.8
	return 0.6

# Org-chart connector: up, across, up (or a straight line). Grows in by _progress.
func _update_points() -> void:
	if line == null:
		return
	var pts: PackedVector2Array
	if _style == PathStyle.ELBOW:
		var mid_y := lerpf(_a.y, _b.y, 0.5)
		pts = [_a, Vector2(_a.x, mid_y), Vector2(_b.x, mid_y), _b]
	elif _style == PathStyle.CHAMFER:
		# stub up from A, diagonal across, stub into B. If A and B share a column it is just a vertical line.
		var dy := _b.y - _a.y
		var dir := signf(dy)
		var room := absf(dy) * 0.4
		var pa := Vector2(_a.x, _a.y + dir * minf(_stub_a, room))
		var pb := Vector2(_b.x, _b.y - dir * minf(_stub_b, room))
		pts = [_a, pa, pb, _b]
	else:
		pts = [_a, _b]
	var lens: Array[float] = []
	var total := 0.0
	for i in pts.size() - 1:
		var d := pts[i].distance_to(pts[i + 1])
		lens.append(d)
		total += d
	var target := total * _progress
	var drawn: PackedVector2Array = [pts[0]]
	var acc := 0.0
	for i in lens.size():
		if acc + lens[i] <= target:
			drawn.append(pts[i + 1])
			acc += lens[i]
		else:
			var f := 0.0 if lens[i] == 0.0 else (target - acc) / lens[i]
			drawn.append(pts[i].lerp(pts[i + 1], f))
			break
	line.points = drawn if drawn.size() >= 2 else PackedVector2Array()
