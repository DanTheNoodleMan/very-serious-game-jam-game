class_name NextTurnRerollsEffect extends SymbolEffect

@export var amount: int = -1

func on_commit(my_index: int, ctx: BattleContext) -> void:
	ctx.combat.add_next_turn_rerolls(amount)

func get_description() -> String:
	return "Next turn: %+d reroll%s." % [amount, "" if absi(amount) == 1 else "s"]
