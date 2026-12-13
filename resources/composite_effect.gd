class_name CompositeEffect extends SymbolEffect

@export var effects: Array[SymbolEffect] = []

func flatten() -> Array[SymbolEffect]:
	var out: Array[SymbolEffect] = []
	for e in effects:
		if e != null:
			out.append_array(e.flatten())
	
	print("flatten ", effects.size())
	return out

func clone() -> SymbolEffect:
	var c := duplicate(false) as CompositeEffect
	c.effects = []
	for e in effects:
		if e != null: c.effects.append(e.clone())
	return c

func can_upgrade() -> bool:
	for e in effects:
		if e != null and e.can_upgrade(): return true
	return false

func upgrade() -> void:
	for e in effects:
		if e != null and e.can_upgrade():
			e.upgrade()
			return  # upgrades the first upgradable child

func get_upgrade_preview() -> String:
	for e in effects:
		if e != null and e.can_upgrade(): return e.get_upgrade_preview()
	return ""

func get_description() -> String:
	return _join(effects.map(func(e): return e.get_description()))

func get_short_label() -> String:
	return _join(effects.map(func(e): return e.get_short_label()))

func get_contextual_label(my_index: int, ctx: BattleContext) -> String:
	return _join(effects.map(func(e): return e.get_contextual_label(my_index, ctx)))

func _join(parts: Array) -> String:
	return " ".join(parts.filter(func(s): return s != ""))
