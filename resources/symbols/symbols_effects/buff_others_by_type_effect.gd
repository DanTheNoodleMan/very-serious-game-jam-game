class_name BuffOthersByTypeEffect extends SymbolEffect

@export var target_type := SymbolData.EffectType.DAMAGE
@export var amount := 3

func _init() -> void: priority = 10

func apply_effect(my_index: int, ctx: BattleContext) -> void:
	var stat: String = {SymbolData.EffectType.DAMAGE: "impact", SymbolData.EffectType.SHIELD: "bandwidth", SymbolData.EffectType.HEAL: "morale"}.get(target_type, "")
	if stat == "": return
	for i in 3:
		var s: SymbolData = ctx.board[i]
		if i != my_index and s != null and s.effect_type == target_type:
			ctx.add_stat(i, stat, amount, ctx.board[my_index].symbol_name)

func get_description() -> String:
	var color := "other"
	match target_type:
		SymbolData.EffectType.DAMAGE: color = "Impact"
		SymbolData.EffectType.SHIELD: color = "Bandwidth"
		SymbolData.EffectType.HEAL: color = "Morale"
	return "Your other %s symbols get +%d this spin." % [color, amount]
