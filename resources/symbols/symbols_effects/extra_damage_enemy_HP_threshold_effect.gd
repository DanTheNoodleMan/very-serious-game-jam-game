class_name ExtraDamageEnemyHPThresholdEffect extends SymbolEffect

@export var amount: int = 10
@export var hp_threshold: float = 0.3

func apply_effect(my_index: int, ctx: BattleContext) -> void:
	if ctx.boss_max_hp <= 0:
		return
	var enemy_hp_ratio := float(ctx.boss_hp)/float(ctx.boss_max_hp)
	if enemy_hp_ratio <= hp_threshold:
		ctx.add_stat(my_index, "impact", amount, ctx.board[my_index].symbol_name)


func get_description() -> String:
	return "If the enemy is below %d%% HP, deal %d more damage. " % [roundi(hp_threshold*100), amount]
	
func get_contextual_label(my_index: int, ctx: BattleContext) -> String:
	return get_description()
