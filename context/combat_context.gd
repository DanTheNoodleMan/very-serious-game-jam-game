class_name CombatContext extends RefCounted
## One encounter. Owns combat-only state and the combat RULES (damage, shields, statuses, turn ticks).
## Borrows RunState for anything that persists between fights (HP, deck, cash).
## No nodes in here, so it can be built and tested without a scene tree.
 
## Damage caused by a status/relic (not by a beat the manager is sequencing).
signal passive_damage(side: int, result: DamageResult, source: String)

## Emitted when a Relic or Status wants to show floating text over a character
## target: 0 = Player, 1 = Enemy
signal popup_requested(text: String, target: int)

signal next_turn_rerolls_changed(delta: int)

const MAX_NEXT_TURN_REROLL_SWING := 2     # cap stacked copies rule

var run: RunState
var enemy: BossData
var is_final_boss: bool = false

var enemy_hp: int
var enemy_max_hp: int
var enemy_shield := 0
var player_shield := 0
var turn_number: int = 0
var rerolls_left: int = 0
var next_turn_reroll_delta := 0
var next_action: EnemyAction
var ended := false

var this_turn := TurnStats.new()
var last_turn := TurnStats.new()

var player_statuses := StatusContainer.new(StatusContainer.Side.PLAYER)
var enemy_statuses := StatusContainer.new(StatusContainer.Side.ENEMY)
var machine_statuses := StatusContainer.new(StatusContainer.Side.MACHINE)

## SymbolData -> { stat: { source: amount } }
var _symbol_bonuses: Dictionary = {}

### TODO IMPORTANT: main with map will fill these up ###
var reward_source: RewardGenerator.Source = RewardGenerator.Source.ELITE
var act := 1
var department: SymbolData.Department = SymbolData.Department.NONE

func _init(_run: RunState, _enemy: BossData) -> void:
	run = _run
	enemy = _enemy
	enemy_max_hp = _enemy.boss_max_hp
	enemy_hp = enemy_max_hp
	for r in run.relics:
		player_statuses.apply(r, 1, -1)
		print(player_statuses.all().map(func(s): return s.effect.id))
 
# ---- Queries ---------------------------------------------------------------
func is_player_dead() -> bool: return run.hp <= 0
func is_enemy_dead() -> bool: return enemy_hp <= 0

# ---- Turn flow (rules only, no visuals) ------------------------------------
func begin_combat() -> void:
	player_statuses.tick_combat_start(self)

func end_combat(victory: bool) -> void:
	if ended: return
	ended = true
	player_statuses.on_combat_end(self, victory)


func begin_player_turn() -> void:
	last_turn = this_turn       # a "turn" runs from one begin_player_turn to the next,
	this_turn = TurnStats.new() # so it includes the enemy's attack in between

	player_shield = 0
	rerolls_left = maxi(player_statuses.modify_rerolls(run.base_rerolls) + next_turn_reroll_delta, 0) #min 0 rerolls
	next_turn_reroll_delta = 0
	next_turn_rerolls_changed.emit(0)

	next_action = enemy.pick_action(self)   # picked once, so the intent shown == what actually happens
	player_statuses.tick_turn_start(self)
	machine_statuses.tick_turn_start(self)
 
func end_player_turn() -> void:
	player_statuses.tick_turn_end(self)
	machine_statuses.tick_turn_end(self)    # machine sabotage lives and dies on the player's turn
 
func begin_enemy_turn() -> void:
	enemy_shield = 0
	enemy_statuses.tick_turn_start(self)
 
func end_enemy_turn() -> void:
	enemy_statuses.tick_turn_end(self)
	turn_number += 1

func get_cash_reward() -> int:
	return maxi(player_statuses.modify_cash_gain(enemy.cash_reward), 0)

# ---- Damage / shield / heal ------------------------------------------------
func damage_player(amount: int, true_damage := false, source := "") -> DamageResult:
	var original_attack_amount = amount # Save the number before relics touch it
	
	if not true_damage:
		amount = player_statuses.modify_damage_taken(amount)
	
	var r := _resolve_damage(amount, player_shield, true_damage)
	r.attempted = original_attack_amount
	
	player_shield = r.shield_after
	run.take_damage(r.hp_damage)
	this_turn.hp_lost += r.hp_damage
	r.source = source
	
	# If an attack was attempted at all, relics see the result, relics decide themselves to check whatever they want
	if r.attempted > 0:
		player_statuses.on_damage_taken(self, r)
	if source != "":
		passive_damage.emit(StatusContainer.Side.PLAYER, r, source)
	return r
 
func damage_enemy(amount: int, true_damage := false, source := "") -> DamageResult:
	if not true_damage:
		amount = enemy_statuses.modify_damage_taken(amount)
	var r := _resolve_damage(amount, enemy_shield, true_damage)
	enemy_shield = r.shield_after
	enemy_hp = maxi(enemy_hp - r.hp_damage, 0)
	r.source = source
	if r.incoming > 0:
		enemy_statuses.on_damage_taken(self, r)
	if source != "":
		passive_damage.emit(StatusContainer.Side.ENEMY, r, source)
	return r
 
func add_player_shield(n: int) -> void: player_shield += n
func add_enemy_shield(n: int) -> void: enemy_shield += n
func heal_player(n: int) -> void: run.heal(n)
func heal_enemy(n: int) -> void: enemy_hp = mini(enemy_hp + n, enemy_max_hp)

 
func _resolve_damage(amount: int, shield: int, true_damage: bool) -> DamageResult:
	var r := DamageResult.new()
	r.incoming = maxi(amount, 0)
	r.shield_before = shield
	if true_damage:
		r.hp_damage = r.incoming
		r.shield_after = shield
	else:
		r.absorbed = mini(shield, r.incoming)
		r.shield_after = shield - r.absorbed
		r.hp_damage = r.incoming - r.absorbed
	r.shield_broke = shield > 0 and r.shield_after == 0
	r.exact_break = r.shield_broke and r.incoming == shield
	return r
 
# Stat scaling and other context based effects
func add_symbol_bonus(sym: SymbolData, stat: String, amount: int, source: String) -> void:
	if not _symbol_bonuses.has(sym):
		_symbol_bonuses[sym] = {}
	var by_stat: Dictionary = _symbol_bonuses[sym]
	if not by_stat.has(stat):
		by_stat[stat] = {}
	by_stat[stat][source] = by_stat[stat].get(source, 0) + amount

func get_symbol_bonus(sym: SymbolData, stat: String) -> int:
	var total := 0
	var sources := get_symbol_bonus_sources(sym, stat)
	for source in sources:
		total += sources[source]
	return total

func get_symbol_bonus_sources(sym: SymbolData, stat: String) -> Dictionary:
	if _symbol_bonuses.has(sym) and _symbol_bonuses[sym].has(stat):
		return _symbol_bonuses[sym][stat]
	return {}

# ---- Cash ------------------------------------------------------------------
func gain_cash(n: int) -> void: run.add_cash(n)
func spend_cash(n: int) -> void: run.spend_cash(n)

# ---- Pool ------------------------------------------------------------------
func get_pool() -> Array[SymbolData]:
	return run.symbol_pool.duplicate() #create a shallow copy so effects cant sneakily mutate the pool

func get_pool_where(pred: Callable) -> Array[SymbolData]:
	return run.get_symbols_where(pred)

func count_in_pool(pred: Callable) -> int:
	return run.get_symbols_where(pred).size()

# ---- Machine ---------------------------------------------------------------
func get_reel_rules() -> Array[ReelRules]:
	var out: Array[ReelRules] = []
	for i in 3:
		var r := ReelRules.new()
		machine_statuses.modify_reel_rules(i, r)
		out.append(r)
	return out
 
func add_next_turn_rerolls(n: int) -> void:
	next_turn_reroll_delta = clampi(next_turn_reroll_delta + n, -MAX_NEXT_TURN_REROLL_SWING, MAX_NEXT_TURN_REROLL_SWING)
	next_turn_rerolls_changed.emit(next_turn_reroll_delta) # TODO: to show player pending change, connect the signal to a small indicator next to the reroll button

func use_reroll() -> void:
	rerolls_left -= 1
	this_turn.rerolls_used += 1

# ---- Spin snapshot ---------------------------------------------------------
func make_battle_context(board: Array[SymbolData]) -> BattleContext:
	var b := BattleContext.new(board)
	b.this_turn = this_turn
	b.last_turn = last_turn
	
	b.player_max_hp = run.max_hp
	b.player_hp = run.hp
	b.player_shield = player_shield
	
	b.boss_max_hp = enemy_max_hp
	b.boss_hp = enemy_hp
	b.boss_shield = enemy_shield
	
	b.wallet = run.petty_cash
	
	b.turn_number = turn_number
	b.rerolls_left = rerolls_left
	b.combat = self                         # only on_commit() may mutate through this
	b.reel_rules = get_reel_rules()
	b.status_sources.append(player_statuses)
	b.status_sources.append(machine_statuses)
	return b
