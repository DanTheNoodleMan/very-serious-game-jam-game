extends Node
## Run flow v0: map -> fight -> map. This is the skeleton that replaces the combat scene's dev harness.
## It owns the RunState, swaps scenes behind a fade, and passes state down explicitly:
##   node -> make_combat_context(run) -> combat scene.setup(ctx);   combat_finished -> run -> back to the map.
## Rest just heals for now and the shop is a placeholder: both get real scenes next.
##
## Make this the project's main scene (a bare Node with this script) and assign the exports.
##
## ON THE "PAUSE" BETWEEN SCENES: it's instantiating the combat scene and running its _ready(), not loading.
## _swap() now does that work while the fade has the screen covered, so the player never sees the hitch.
## ON THE StS LOOK (map over the combat room, sides still showing the room): give room_background a scene.
## It lives in Main, behind every screen, so it never changes when you swap. Make the map backdrop translucent
## (MapTheme.backdrop alpha ~0.85) and the sides show the room. The combat scene should then not draw its own
## full-screen background.

@export var combat_scene: PackedScene
@export var map_config: MapConfig
@export var map_theme: MapTheme                 # optional; empty = built-in look
@export var map_layout: MapLayout               # optional; empty = the scrolling layout. Try MapLayout.compact() values.
@export var starter_pool: Array[SymbolData] = []
@export var starting_relics: Array[RelicData] = []
@export var room_background: PackedScene        # optional persistent backdrop behind map AND combat
@export var fade_time: float = 0.18

var run: RunState
var _current: Node
var _fade: SceneFade
var _busy := false


func _ready() -> void:
	if room_background != null:
		add_child(room_background.instantiate())
	_fade = SceneFade.new()
	add_child(_fade)
	start_new_run()


func start_new_run() -> void:
	run = RunState.create(starter_pool, GlobalSettings.easy_mode_hp_buff)
	run.run_seed = randi()
	for r in starting_relics:
		run.add_relic(r)
	run.begin_act(map_config, 1)
	_show_map(true)


# ---- Map ---------------------------------------------------------------------------
func _show_map(animate: bool) -> void:
	_swap(func() -> Node:
		var screen := MapScreen.new()
		screen.setup(run, map_config.get_act(run.act).act_name, animate, map_theme, map_layout)
		screen.node_chosen.connect(_on_node_chosen)
		return screen)

func _on_node_chosen(node: MapNodeData) -> void:
	if _busy or run.map.enter(node.id()) == null:
		return
	match node.type:
		MapNodeData.Type.COMBAT, MapNodeData.Type.ELITE, MapNodeData.Type.BOSS:
			_start_fight(node)
		MapNodeData.Type.REST:
			_do_rest()
		MapNodeData.Type.SHOP:
			_do_shop()
		_:
			push_warning("Node type %s has no scene yet" % MapNodeData.type_label(node.type))
			_show_map(false)


# ---- Fights ------------------------------------------------------------------------
func _start_fight(node: MapNodeData) -> void:
	_swap(func() -> Node:
		var fight := combat_scene.instantiate()
		fight.setup(node.make_combat_context(run))     # state goes in BEFORE the scene enters the tree
		fight.combat_finished.connect(_on_fight_finished.bind(node))
		return fight)

func _on_fight_finished(victory: bool, cash: int, node: MapNodeData) -> void:
	if not victory:
		return            # the combat scene's game-over screen restarts (reloading this scene = a new run)
	run.add_cash(cash)
	if node.type == MapNodeData.Type.BOSS:
		if run.act >= run.total_acts:
			return        # final boss: the combat scene shows its own victory screen
		run.begin_act(map_config, run.act + 1)
		_show_map(true)
	else:
		_show_map(false)


# ---- Non-fight nodes (placeholders until their scenes exist) ----------------------------
func _do_rest() -> void:
	run.heal(ceili(run.max_hp * 0.3))
	_show_map(false)

func _do_shop() -> void:
	push_warning("Shop scene not built yet: skipping")
	_show_map(false)


# ---- Scene swapping behind a fade -----------------------------------------------------
# `make` builds the next scene. It runs while the screen is covered, so heavy instancing is invisible.
func _swap(make: Callable) -> void:
	if _busy:
		return
	_busy = true
	if is_instance_valid(_current):
		await _fade.fade_out(fade_time)
		_current.queue_free()
		_current = null
	var next: Node = make.call()
	_current = next
	add_child(next)
	await get_tree().process_frame            # let _ready() and the first frame run under the cover
	await _fade.fade_in(fade_time)
	_busy = false
