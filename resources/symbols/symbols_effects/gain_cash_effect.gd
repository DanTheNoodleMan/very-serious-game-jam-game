class_name GainCashEffect extends SymbolEffect

@export var gain_amount: int = 0

func _init() -> void:
	priority = 10 

func apply_effect(my_index: int, ctx: BattleContext) -> void:
	ctx.gain_cash(gain_amount, my_index)

func get_description() -> String:
	return "Gain " + str(gain_amount) + "$ Petty Cash."
	
func get_short_label() -> String:
	return "[b][color=#ffd060]+%d$[/color][/b]" % gain_amount

func get_contextual_label(my_index: int, ctx: BattleContext) -> String:
	# If your ctx tracks cash per slot (looks like cash_by_index), use the
	# modified amount here so a buffed gain shows up as a pop.
	var amt: int = ctx.cash_by_index.get(my_index, gain_amount)
	var color := "#ffe066" if amt != gain_amount else "#ffd060"
	return "[b][color=%s]+%d$[/color][/b]" % [color, amt]
