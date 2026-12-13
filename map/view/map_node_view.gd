class_name MapNodeView extends Control
## One node on the map. MapView creates one per MapNodeData and drives it; it never decides game logic.
##
## YOUR ART: give MapTheme a scene per node type (node_scene_combat, ...). It is wrapped here, so the scene
## needs NO script. Optional conventions inside it:
##   - a descendant named "Icon" (Sprite2D or TextureRect): gets the theme's type icon if it has no texture
##   - a descendant named "Glyph": gets the department glyph, hidden on nodes without a department
##   - an AnimationPlayer with any of: reveal, select, hover, state_future, state_past, state_visited,
##     state_reachable, state_current. Anything you don't make falls back to a built-in tween/tint.
## With no scene assigned, the node draws itself (frame + built-in pictogram + letter badge) so nothing breaks.
##
## Size comes from MapView.node_size / boss_size: make your art fit, or change those numbers.

enum State { FUTURE, PAST, VISITED, REACHABLE, CURRENT }

const REF_HEIGHT := 18.0     # the built-in pictograms are drawn for an 18px-tall node and scale from there
const STATE_NAMES := ["future", "past", "visited", "reachable", "current"]

var data: MapNodeData
var state: State = State.FUTURE
var dim := 1.0
var hovered := false
var revealed := false

var _theme: MapTheme
var _art: Node
var _anim: AnimationPlayer
var _icon: Node
var _glyph: Node
var _font: Font
var _t := 0.0
var _state_set := false
var _reveal_scale := 1.0
var _hover_scale := 1.0
var _pop := 0.0
var _reveal_tween: Tween
var _pop_tween: Tween
var _card := StyleBoxFlat.new()
var _shadow := StyleBoxFlat.new()


func setup(n: MapNodeData, theme: MapTheme, art_scene: PackedScene, base_size: Vector2, fit_art: bool = true) -> void:
	data = n
	_theme = theme
	size = base_size
	custom_minimum_size = base_size
	pivot_offset = base_size * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.set_corner_radius_all(3)
	if art_scene != null:
		_art = art_scene.instantiate()
		add_child(_art)
		if _art is Control:
			var k := 1.0
			if fit_art and _art.size.x > 0.0 and _art.size.y > 0.0:
				k = minf(base_size.x / _art.size.x, base_size.y / _art.size.y)
				_art.scale = Vector2(k, k)
			_art.position = (base_size - _art.size * k) * 0.5
		elif _art is Node2D:
			_art.position = base_size * 0.5
		_ignore_mouse(_art)
		_anim = _find_player(_art)
		_icon = _art.find_child("Icon", true, false)
		_glyph = _art.find_child("Glyph", true, false)
		_apply_textures()
	_update_modulate()


# ---- Called by MapView -----------------------------------------------------------
func set_state(s: State) -> void:
	if _state_set and s == state:
		return
	_state_set = true
	state = s
	var anim_name: String = "state_" + STATE_NAMES[s]
	if _has_anim(anim_name):
		_anim.play(anim_name)
	_update_modulate()
	queue_redraw()

func set_dim(d: float) -> void:
	dim = d
	_update_modulate()

func set_hovered(h: bool) -> void:
	if h == hovered:
		return
	hovered = h
	if _has_anim("hover"):
		if h:
			_anim.play("hover")
		elif _has_anim("RESET"):
			_anim.play("RESET")
	queue_redraw()

## Hidden until the build animation reaches this node's floor.
func hide_for_build() -> void:
	revealed = false
	visible = false
	_reveal_scale = 0.0

func reveal() -> void:
	revealed = true
	visible = true
	if _reveal_tween != null:
		_reveal_tween.kill()
	if _has_anim("reveal"):
		_reveal_scale = 1.0
		_anim.play("reveal")
	else:
		_reveal_scale = 0.0
		_reveal_tween = create_tween()
		_reveal_tween.tween_property(self, "_reveal_scale", 1.0, 0.16) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func show_instant() -> void:
	if _reveal_tween != null:
		_reveal_tween.kill()
	revealed = true
	visible = true
	_reveal_scale = 1.0

## Plays the "chosen" feedback and returns how long it takes, so MapView knows how long to wait.
func select() -> float:
	if _has_anim("select"):
		_anim.play("select")
		return _anim.get_animation("select").length
	if _pop_tween != null:
		_pop_tween.kill()
	_pop = 0.0
	_pop_tween = create_tween()
	_pop_tween.tween_property(self, "_pop", 1.0, 0.18)
	return 0.18


# ---- Per-frame -------------------------------------------------------------------
func _process(delta: float) -> void:
	_t += delta
	var hover_target := 1.1 if (hovered and state == State.REACHABLE and not _has_anim("hover")) else 1.0
	_hover_scale = lerpf(_hover_scale, hover_target, 1.0 - exp(-delta * 18.0))
	var pulse := 1.0
	if state == State.REACHABLE and not _has_anim("state_reachable"):
		pulse = 1.0 + 0.05 * (0.5 + 0.5 * sin(_t * 5.0))
	scale = Vector2.ONE * (_reveal_scale * _hover_scale * pulse * (1.0 + 0.3 * sin(_pop * PI)))
	if _art == null and state == State.CURRENT:
		queue_redraw()                  # the "you are here" ring animates

func _update_modulate() -> void:
	var a := dim
	var tint := 1.0
	if _has_anim("state_" + STATE_NAMES[state]):
		pass                            # your animation owns the look of this state
	else:
		match state:
			State.PAST: a *= 0.3
			State.FUTURE: a *= 0.85
			State.VISITED: tint = 0.85
	modulate = Color(tint, tint, tint, a)


# ---- Helpers ---------------------------------------------------------------------
func _has_anim(anim_name: String) -> bool:
	return _anim != null and _anim.has_animation(anim_name)

func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var found := _find_player(c)
		if found != null:
			return found
	return null

# Clicks are handled centrally by MapView (it knows the layout), so art must never swallow the mouse.
func _ignore_mouse(n: Node) -> void:
	if n is Control:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)

func _apply_textures() -> void:
	var tex := _theme.icon_for(data.type)
	if _icon != null and tex != null:
		_set_tex(_icon, tex)
	if _glyph != null:
		if data.department == SymbolData.Department.NONE:
			_glyph.visible = false
		else:
			_glyph.visible = true
			var g := _theme.glyph_for(data.department)
			if g != null:
				_set_tex(_glyph, g)

func _set_tex(n: Node, tex: Texture2D) -> void:
	if n is Sprite2D or n is TextureRect:
		n.texture = tex

func _a(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


# =====================================================================================
# BUILT-IN LOOK (only used when no node scene was assigned)
# =====================================================================================

func _draw() -> void:
	if _art != null or data == null or _theme == null:
		return
	var th := _theme
	_font = th.font if th.font != null else ThemeDB.fallback_font
	var is_boss := data.type == MapNodeData.Type.BOSS
	var rect := Rect2(Vector2.ZERO, size)
	var u := size.y / REF_HEIGHT

	var bg := th.node_bg
	var border := th.boss_accent if is_boss else th.node_border
	var icon_color := th.text
	var border_w := 1
	match state:
		State.CURRENT:
			bg = th.node_bg_visited
			border = th.highlight
			border_w = 2
		State.VISITED:
			bg = th.node_bg_visited
			border = border.lerp(th.highlight, 0.45)
		State.REACHABLE:
			border = th.highlight if not is_boss else th.boss_accent.lerp(th.highlight, 0.6)
			border_w = 2
		State.FUTURE:
			icon_color = _a(th.text, 0.85)

	_shadow.bg_color = Color(0, 0, 0, 0.35)
	draw_style_box(_shadow, Rect2(rect.position + Vector2(1.5, 1.5), rect.size))
	_card.bg_color = bg
	_card.border_color = border
	_card.set_border_width_all(border_w)
	_card.set_corner_radius_all(int(rect.size.y * 0.5) if data.type == MapNodeData.Type.REST else 3)
	draw_style_box(_card, rect)
	if data.type == MapNodeData.Type.ELITE:
		draw_rect(rect.grow(-2.5 * u), border, false, 1.0)          # double frame = dangerous

	_draw_icon(data.type, rect.get_center(), u, icon_color, bg, th)
	if data.department != SymbolData.Department.NONE:
		var gs := th.glyph_size * u
		_draw_badge(Rect2(rect.end - gs * 0.5 - Vector2(1, 1), gs), data.department, th)

	if state == State.CURRENT:
		var phase := fmod(_t * 1.2, 1.0)
		draw_rect(rect.grow(2.0 + 4.0 * phase), _a(th.highlight, 0.6 * (1.0 - phase)), false, 1.0)


func _draw_badge(r: Rect2, dept: SymbolData.Department, th: MapTheme) -> void:
	draw_rect(r.grow(1.0), Color(0.043, 0.027, 0.078, 0.9))
	var tex := th.glyph_for(dept)
	if tex != null:
		draw_texture_rect(tex, r, false, th.text)
	else:
		draw_string(_font, Vector2(r.position.x + 1, r.end.y - 0.5), MapTheme.dept_letter(dept),
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(maxf(r.size.y, 6.0)), th.text)


func _draw_icon(type: MapNodeData.Type, c: Vector2, u: float, col: Color, bg: Color, th: MapTheme) -> void:
	var tex := th.icon_for(type)
	if tex != null:
		var isz := th.icon_size * u
		draw_texture_rect(tex, Rect2(c - isz * 0.5, isz), false, col)
		return
	# Built-in pictograms, drawn in a 12x12 box scaled by u
	match type:
		MapNodeData.Type.COMBAT:      # meeting: speech bubble
			draw_rect(Rect2(_p(c, u, -5, -5), Vector2(10, 7) * u), col)
			draw_colored_polygon(PackedVector2Array([_p(c, u, -3, 2), _p(c, u, -3, 5.5), _p(c, u, 1, 2)]), col)
			draw_rect(Rect2(_p(c, u, -3.5, -3.5), Vector2(7, 1) * u), bg)
			draw_rect(Rect2(_p(c, u, -3.5, -1.5), Vector2(4.5, 1) * u), bg)
		MapNodeData.Type.ELITE:       # executive: necktie
			draw_rect(Rect2(_p(c, u, -1.5, -5.5), Vector2(3, 2.5) * u), col)
			draw_colored_polygon(PackedVector2Array([_p(c, u, -1.5, -3), _p(c, u, 1.5, -3),
				_p(c, u, 3, 3), _p(c, u, 0, 5.5), _p(c, u, -3, 3)]), col)
			draw_line(_p(c, u, 0, -2), _p(c, u, 0, 3.5), bg, 1.0)
		MapNodeData.Type.REST:        # break room: coffee cup
			draw_rect(Rect2(_p(c, u, -4.5, -1), Vector2(7, 6) * u), col)
			draw_arc(_p(c, u, 3.2, 1.8), 2.2 * u, -PI * 0.5, PI * 0.5, 8, col, 1.2)
			draw_line(_p(c, u, -5.5, 5.8), _p(c, u, 4.5, 5.8), col, 1.0)
			draw_line(_p(c, u, -2.5, -2), _p(c, u, -2.5, -5), _a(col, 0.7), 1.0)
			draw_line(_p(c, u, 0.5, -2.5), _p(c, u, 0.5, -5.5), _a(col, 0.7), 1.0)
		MapNodeData.Type.SHOP:        # vending machine
			draw_rect(Rect2(_p(c, u, -4.5, -6), Vector2(9, 12) * u), col)
			draw_rect(Rect2(_p(c, u, -3, -4.5), Vector2(6, 5) * u), bg)
			for x in [-3.0, -0.75, 1.5]:
				draw_rect(Rect2(_p(c, u, x, 2), Vector2(1.5, 1.5) * u), bg)
			draw_rect(Rect2(_p(c, u, -3, 4.2), Vector2(6, 1.3) * u), bg)
		MapNodeData.Type.EVENT:
			draw_string(_font, _p(c, u, -3, 4), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u), col)
		MapNodeData.Type.BOSS:        # corner office: crown
			draw_colored_polygon(PackedVector2Array([_p(c, u, -6, 3), _p(c, u, -6, -3), _p(c, u, -3, 0),
				_p(c, u, 0, -5), _p(c, u, 3, 0), _p(c, u, 6, -3), _p(c, u, 6, 3)]), col)
			draw_rect(Rect2(_p(c, u, -6, 3.5), Vector2(12, 2) * u), col)

func _p(c: Vector2, u: float, x: float, y: float) -> Vector2:
	return c + Vector2(x, y) * u
