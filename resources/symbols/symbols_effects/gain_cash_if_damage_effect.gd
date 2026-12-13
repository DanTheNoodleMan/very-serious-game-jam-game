class_name GainCashIfDamageEffect extends SymbolEffect

@export var base_amount := 3
@export var bonus_amount := 8
@export var damage_threshold := 15

func apply_payoff(my_index: int, ctx: BattleContext, totals: Dictionary) -> void:
	ctx.gain_cash(bonus_amount if totals["impact"] >= damage_threshold else base_amount, my_index)

func get_description() -> String:
	return "Gain $%d. If this spin will deal %d+ damage, gain $%d instead." % [base_amount, damage_threshold, bonus_amount]

func get_short_label() -> String:   # on landing: base value, ghost of the bonus
	return "[b][color=#ffd060]$%d[/color][/b] [color=#9a8a55]› %d[/color]" % [base_amount, bonus_amount]

func get_contextual_label(my_index: int, ctx: BattleContext) -> String:
	var amt: int = ctx.cash_by_index.get(my_index, base_amount)
	var col := "#ffe066" if amt > base_amount else "#ffd060"
	return "[b][color=%s]$%d[/color][/b]" % [col, amt]
