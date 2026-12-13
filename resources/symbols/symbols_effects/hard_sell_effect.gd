class_name HardSellEffect extends SymbolEffect

@export var damage_amount: int = 5

func _init() -> void:
	priority = 10 
	
# If enemy has no shield deal base damage + damage_amount instead
func apply_effect(my_index: int, ctx: BattleContext) -> void:
	print(ctx.boss_shield)
	if ctx.boss_shield > 0:
		return
	ctx.add_stat(my_index, "impact", damage_amount, "Hard Sell")

func get_description() -> String:
	return "If the enemy has no shield, deal  +" + str(damage_amount) + " Impact."
	
# Used for the final calculated label
func get_contextual_label(my_index: int, ctx: BattleContext) -> String:
	return get_description()
