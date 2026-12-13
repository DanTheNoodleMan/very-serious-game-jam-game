class_name BuffSelfByDepartmentQueryRosterEffect extends SymbolEffect

@export var target_department := SymbolData.Department.HR
@export var target_type := SymbolData.EffectType.SHIELD
## Bonus granted per matching symbol in the roster.
@export var per_symbol := 1

func _init() -> void: priority = 10

func apply_effect(my_index: int, ctx: BattleContext) -> void:
	var stat: String = ComboDictionary.STAT_BY_TYPE.get(target_type, "")
	if stat == "" or not ComboDictionary.DEPT_NAMES.has(target_department): return
	
	var matches := ctx.get_pool_where(
		func(s: SymbolData) -> bool: return s.department == target_department)
	

	if matches.size() > 0:
		var total := matches.size() * per_symbol
		# add_stat already ignores 0 so we chilling but still why even run it if it'll be 0 :D
		ctx.add_stat(my_index, stat, total, ctx.board[my_index].symbol_name)

func get_description() -> String:
	var dept: String = ComboDictionary.DEPT_NAMES.get(target_department, "matching")
	var stat: String = ComboDictionary.STAT_LABELS.get(target_type, "")
	return "+%d %s per %s symbol in your roster." % [per_symbol, stat, dept]
