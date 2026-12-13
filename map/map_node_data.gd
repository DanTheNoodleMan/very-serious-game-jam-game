class_name MapNodeData extends Resource
## One node on act map. Pure data, saved with the run.
## Rows count up from 0 (first floor) to MapData.floors (the boss row)

enum Type { COMBAT, ELITE, REST, SHOP, EVENT, BOSS }

@export var row: int = 0
@export var col: int = 0
@export var type: Type = Type.COMBAT
## Only set on the node types listed in MapConfig.types_with_department. NONE otherwise
@export var department: SymbolData.Department = SymbolData.Department.NONE
## Pre-rolled from the act's enemy pools when the map is generated (so a seed reproduces the run)
## The map UI should NOT reveal it: the player only sees the node type. Null on non-fight nodes
@export var enemy: BossData
## Where you can go from here (always row + 1)
@export var next: Array[Vector2i] = []

func id() -> Vector2i:
	return Vector2i(row, col)
func floor_number() -> int:
	return row + 1

func is_fight() -> bool:
	return type == Type.COMBAT or type == Type.ELITE or type == Type.BOSS

## Which reward table this node pays out from (see RewardGenerator)
func reward_source() -> RewardGenerator.Source:
	match type:
		Type.ELITE: return RewardGenerator.Source.ELITE
		Type.BOSS: return RewardGenerator.Source.BOSS
		Type.REST: return RewardGenerator.Source.REST
	return RewardGenerator.Source.NORMAL

## The context for fighting this node. The RUN supplies act and total acts,
## the NODE supplies enemy, reward source and department. 
## Main passes the result to the combat scene

func make_combat_context(run: RunState) -> CombatContext:
	var c:= CombatContext.new(run, enemy)
	c.reward_source = reward_source()
	c.act = run.act
	c.department = department
	c.is_final_boss = type == Type.BOSS and run.act >= run.total_acts
	return c
	
	
## Player-facing names (tooltips, legends)
static func type_label(t: Type) -> String:
	match t:
		Type.COMBAT: return "Meeting"
		Type.ELITE: return "Executive"
		Type.REST: return "Break Room"
		Type.SHOP: return "Vending Machine"
		Type.EVENT: return "Memo"
		Type.BOSS: return "Corner Office"
	return "?"
