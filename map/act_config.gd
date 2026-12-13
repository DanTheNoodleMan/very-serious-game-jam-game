@tool
class_name ActConfig extends Resource

## The configuration of each Act with their rules and such, listed in MapConfig.acts
## Floors start at 1 

@export var max_headcount: int = 8 #TODO: consider if headcoiunt should be base from specific acts or not
@export var act_name: String = "Cubicles"
@export var act_id: int = 1

@export_group("Node counts per Act")
@export var elite_count: int = 3
@export var shop_count: int = 4
## Extra rests excluding the pre-boss rest
@export var rest_count: int = 2
@export var event_count: int = 0 #TODO: when make events change this
## Zones: list of ranges (min, max) of floors within which at least one shop must exist
## shop_count >= shop_zones.length
@export var shop_zones := [Vector2i(3, 5), Vector2(6,8)]

@export_group("Enemies")
## Combats on 1st floor draw from the weak pool or normal fallback
@export var weak_floors: int = 2
@export var weak_enemies: Array[BossData] = []
@export var normal_enemies: Array[BossData] = []
@export var elite_enemies: Array[BossData] = []
@export var boss_enemies: Array[BossData] = []
