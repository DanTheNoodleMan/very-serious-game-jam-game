class_name SelfDamageEffect extends SymbolEffect

@export var amount: int = 3
@export var can_kill: bool = false

func on_commit(my_index: int, ctx: BattleContext) -> void:
	var hp := ctx.player_hp
	var dmg := amount if can_kill else mini(amount, maxi(hp - 1, 0))
	if dmg > 0:
		ctx.combat.damage_player(dmg, true, ctx.board[my_index].symbol_name)
	
func get_description() -> String: return "Lose %d HP." % amount
