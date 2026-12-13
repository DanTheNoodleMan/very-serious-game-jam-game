@tool
class_name MapConfig extends Resource
## The rules for generating act maps. One .tres of map config and tune from inspector.
## Per-act numbers (encounter counts, enemy pools...) live in ActConfigs listed in "acts"
## Floors are "1-based" in the floor rules below

@export_group("Shape")
@export var floors: int = 10
@export var columns_per_wing: int = 2
## One wing per department, left-to-right. Columns = departments * columns_per_wing
@export var departments: Array[SymbolData.Department] = [
	SymbolData.Department.FINANCE, SymbolData.Department.HR, SymbolData.Department.IT,
	SymbolData.Department.MANAGEMENT, SymbolData.Department.SALES,
]
@export var shuffle_wings: bool = true
@export var start_nodes: int = 5
## Width of the band every path funnels into before the boss
@export var funnel_width = 4

@export_group("Paths")
@export_range(0.0, 1.0) var branch_chance: float = 0.35
@export_range(0.0, 1.0) var merge_bias: float = 0.25
## Floors from min_nodes_from_floor to (floors-2) must have at least this many nodes
@export var min_nodes_per_floor: int = 3
@export var min_nodes_from_floor: int = 2

@export_group("Floor rules (1-based)")
@export var combat_only_floors: int = 2
@export var shop_min_floor: int = 3
@export var elite_min_floor: int = 4
@export var rest_min_floor: int = 4
@export var event_min_floor: int = 3
## The last regular floor is all Rest ("break room before the boss").
@export var last_floor_all_rest: bool = true
@export var allow_adjacent_same: bool = false

@export_group("Departments")
## Only these node types carry a department (and so bias rewards/shop stock).
@export var types_with_department: Array[MapNodeData.Type] = [
	MapNodeData.Type.COMBAT, MapNodeData.Type.ELITE, MapNodeData.Type.SHOP,
]

@export_group("Acts")
@export var acts: Array[ActConfig] = []

@export_group("Generator")
## Rejected maps are re-rolled up to this many times
@export var max_attempts: int = 60

func columns() -> int:
	return departments.size() * columns_per_wing
	
func total_acts() -> int:
	return maxi(acts.size(), 1)

## Falls back to a default ActConfig if the act isn't listed, so an empty MapConfig still works
func get_act(act: int) -> ActConfig:
	if act >= 1 and act <= acts.size() and acts[act - 1] != null:
		return acts[act - 1]
	return ActConfig.new()

## A ready-made 3-act config for tests (no .tres needed).
static func make_default() -> MapConfig:
	var cfg := MapConfig.new()
	var names := ["Cubicles", "Management", "Boardroom"]
	var caps := [8, 10, 12]
	for i in 3:
		var a := ActConfig.new()
		a.act_name = names[i]
		a.max_headcount = caps[i]
		cfg.acts.append(a)
	return cfg
