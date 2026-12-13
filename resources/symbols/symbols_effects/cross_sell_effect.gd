class_name CrossSellEffect extends SymbolEffect

@export var buff_amount: int = 4

func _init() -> void:
	priority = 10
	
func apply_effect(my_index: int, ctx: BattleContext) -> void:
	var sales_count: int = 0
	for i in 3:
		if i == my_index or ctx.board[i] == null:
			continue
		if ctx.board[i].department == ctx.board[i].Department.SALES:
			sales_count += 1
		
	var bonus = buff_amount * sales_count
	
	ctx.add_stat(my_index, "impact", bonus, "Cross-Sell")

func get_description() -> String:
	return "Gains " + str(buff_amount) + " Impact for each other Sales symbol rolled."
	
func get_contextual_label(my_index: int, ctx: BattleContext) -> String:
	return ""
