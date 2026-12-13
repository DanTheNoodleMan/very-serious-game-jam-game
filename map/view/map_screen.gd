class_name MapScreen extends Control
## The whole map screen: backdrop, a slim HUD strip, and the MapView. Built in code, so there is no scene to maintain.
## It only REPORTS the player's choice (node_chosen); the run flow decides what happens next.
##
##   var screen := MapScreen.new()
##   screen.setup(run, "Cubicles", true, theme)      # before add_child is fine
##   screen.node_chosen.connect(...)

signal node_chosen(node: MapNodeData)

var view: MapView

var _backdrop: ColorRect
var _act_label: Label
var _stats_label: Label
var _relic_label: Label
var _theme: MapTheme


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	add_child(margin)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	margin.add_child(col)

	var hud := HBoxContainer.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(hud)
	_act_label = _make_label()
	_act_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.add_child(_act_label)
	_stats_label = _make_label()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(_stats_label)

	_relic_label = _make_label()
	col.add_child(_relic_label)

	view = MapView.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.node_selected.connect(func(n: MapNodeData) -> void: node_chosen.emit(n))
	col.add_child(view)


func setup(run: RunState, act_name: String, animate: bool = true, theme: MapTheme = null, layout: MapLayout = null) -> void:
	_theme = theme if theme != null else MapTheme.new()
	view.map_theme = _theme
	if layout != null:
		view.layout = layout
	_backdrop.color = _theme.backdrop
	for l in [_act_label, _stats_label, _relic_label]:
		if _theme.font != null:
			l.add_theme_font_override("font", _theme.font)
		l.add_theme_color_override("font_color", _theme.text)
	_relic_label.add_theme_color_override("font_color", _theme.text_dim)

	_act_label.text = "ACT %d  -  %s" % [run.act, act_name.to_upper()]
	_stats_label.text = "HP %d/%d    $%d    HEADCOUNT %d/%d" % [run.hp, run.max_hp, run.petty_cash, run.headcount(), run.max_headcount]
	var names: Array[String] = []
	for r in run.relics:
		names.append(r.status_name)
	_relic_label.text = "POLICIES: " + (", ".join(names) if not names.is_empty() else "none")
	view.setup(run.map, animate)


func _make_label() -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 9)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ---- Dev shortcuts (debug builds only) ---------------------------------------------------
# F6: toggle the scrolling layout <-> the compact one-screen layout.   F7: cycle the connector style.
var _compact := false

func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_F6:
			_compact = not _compact
			var style := view._lay.path_style
			view.layout = MapLayout.compact() if _compact else MapLayout.scrolling()
			view.layout.path_style = style              # keep the connector style you were looking at
			get_viewport().set_input_as_handled()
		KEY_F7:
			var l := view._lay
			l.path_style = ((l.path_style + 1) % 3) as MapEdgeView.PathStyle
			view.apply_layout_change()
			get_viewport().set_input_as_handled()
