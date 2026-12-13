class_name BattleContext extends RefCounted

var board: Array[SymbolData]
var buckets: Array[Dictionary] = []
var stat_logs: Array[Dictionary] = []  # per index: {"impact": [], "bandwidth": [], "morale": []}
var popups: Array[ReelPopup] = []

var combat: CombatContext
var reel_rules: Array[ReelRules] = []
var status_sources: Array[StatusContainer] = []
# --- Useful Game State Data ---
var player_max_hp: int = 0
var player_hp: int = 0
var player_shield: int = 0

var boss_max_hp: int = 0
var boss_hp: int = 0
var boss_shield: int = 0

var turn_number: int = 0
var rerolls_left: int = 0

var wallet: int = 0       # snapshot of run.petty_cash
var cash_gain: int = 0
var cash_spent: int = 0
var cash_by_index := {}   # reel -> gain, for commit popups

# fallbacks so tests without a combatcontext work:
var this_turn := TurnStats.new()
var last_turn := TurnStats.new()
var pool_fallback: Array[SymbolData] = []

func _init(_board: Array[SymbolData]):
	board = _board
	# Automatically setup the buckets when created
	for i in 3:
		buckets.append({
			"impact": 0, 
			"bandwidth": 0, 
			"morale": 0, 
			"multiplier_bonus": 0, # Flat additions (Leverage)
			"multiplier_scale": 1,  # Multiplicative chaining (A.I. into A.I.)
			"impact_add": 0, "impact_mult": 1,
			"bandwidth_add": 0, "bandwidth_mult": 1,
			"morale_add": 0, "morale_mult": 1,
		})
		stat_logs.append({"impact": [], "bandwidth": [], "morale": []})

func log_step(index: int, stat: String, text: String) -> void:
	stat_logs[index][stat].append(text)

func get_stat(index: int, stat: String) -> int:
	return buckets[index][stat]

func gain_cash(amount: int, index: int) -> void:
	if amount == 0: return
	cash_gain += amount
	cash_by_index[index] = cash_by_index.get(index, 0) + amount

func spend_up_to(amount: int) -> int:
	var n := clampi(wallet - cash_spent, 0, amount)
	cash_spent += n
	return n

func add_stat(index: int, stat: String, amount: int, source: String) -> void:
	if amount == 0: return
	buckets[index][stat] += amount
	buckets[index][stat + "_add"] += amount
	var sign_str := "+" if amount > 0 else ""
	log_step(index, stat, "%s%d (%s)" % [sign_str, amount, source])

func mult_stat(index: int, stat: String, factor: int, source: String) -> void:
	if factor == 1: return
	buckets[index][stat] *= factor
	buckets[index][stat + "_mult"] *= factor
	log_step(index, stat, "×%d (%s)" % [factor, source])

func scale_symbol(index: int, stat: String, amount: int, source: String, permanent := false) -> void:
	var sym := board[index]
	if sym == null: return
	if permanent or combat == null:   # no combat (e.g. a unit test) falls back to base
		var prop := "base_" + stat
		sym.set(prop, sym.get(prop) + amount)
	else:
		combat.add_symbol_bonus(sym, stat, amount, source)

func get_pool_where(pred: Callable) -> Array[SymbolData]:
	if combat == null:
		return pool_fallback.filter(pred)  
	return combat.get_pool_where(pred)


func popup(index: int, text: String, style: ReelPopup.Style = ReelPopup.Style.BUFF) -> void:
	popups.append(ReelPopup.new(index, text, style))

func drain_popups() -> Array[ReelPopup]:
	var out := popups
	popups = []
	return out
