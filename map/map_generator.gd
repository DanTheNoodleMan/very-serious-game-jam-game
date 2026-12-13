class_name MapGenerator extends RefCounted
## Builds one act's MapData. Pure logic, seeded: the same (run_seed, act) always gives the same map.
##   1. Topology: random walks upward, no crossing edges, forks/merges, funnel into the boss.
##   2. Types:    exact quotas from ActConfig, placed under the floor rules in MapConfig.
##   3. Wings:    department per node from its column.
##   4. Enemies:  pre-rolled from the act's pools, spread out so neighbours don't repeat.
## Maps that break a rule are thrown away and re-rolled (see validate()).
## Every random call goes through 'rng' so seeds really reproduce maps.

var rng := RandomNumberGenerator.new()
## Silences the "empty enemy pool" warning (the stats script generates thousands of maps)
var quiet := false
## How many tries the last generate() needed, and why the rejected ones failed.
var attempts_used := 0
var last_problems := PackedStringArray()

# Per-build geometry, set once at the start of _build()
var _floors := 10
var _columns := 10
var _band_lo := 3
var _band_hi := 6
var _boss_col := 4


func generate(cfg: MapConfig, act: int, run_seed: int) -> MapData:
	var act_cfg := cfg.get_act(act)
	var best: MapData = null
	var best_count := 1 << 30
	attempts_used = 0
	for attempt in cfg.max_attempts:
		attempts_used = attempt + 1
		rng.seed = hash("%d/%d/%d" % [run_seed, act, attempt])
		var data := _build(cfg, act_cfg, act, run_seed)
		var problems := validate(data, cfg, act_cfg)
		if problems.is_empty():
			last_problems = PackedStringArray()
			return data
		if problems.size() < best_count:
			best = data
			best_count = problems.size()
			last_problems = problems
	push_warning("MapGenerator: no perfect map for act %d after %d attempts; using the closest. Problems: %s" % [act, cfg.max_attempts, ", ".join(last_problems)])
	return best


# =====================================================================================
# BUILD
# =====================================================================================

func _build(cfg: MapConfig, act_cfg: ActConfig, act: int, run_seed: int) -> MapData:
	var data := MapData.new()
	data.act = act
	data.map_seed = run_seed
	data.floors = cfg.floors
	data.columns = cfg.columns()
	data.columns_per_wing = cfg.columns_per_wing
	data.wing_departments.assign(_wing_order(cfg))

	_floors = cfg.floors
	_columns = data.columns
	_band_lo = int((_columns - cfg.funnel_width) / 2.0)
	_band_hi = _band_lo + cfg.funnel_width - 1
	_boss_col = int((_columns - 1) / 2.0)

	var nodes := _build_topology(cfg, data)
	data.nodes.assign(nodes.values())
	data.nodes.sort_custom(func(a: MapNodeData, b: MapNodeData) -> bool:
		return a.row < b.row or (a.row == b.row and a.col < b.col))
	data.rebuild_index()

	var parents := _parents(data)
	_assign_types(cfg, act_cfg, data, parents)
	_assign_departments(cfg, data)
	_assign_enemies(act_cfg, data, parents)
	return data


func _wing_order(cfg: MapConfig) -> Array[SymbolData.Department]:
	var order: Array[SymbolData.Department] = []
	order.assign(cfg.departments)
	if cfg.shuffle_wings:
		_shuffle(order)
	return order


# ---- 1. Topology (your original approach, seeded and parameterised) ------------------

func _build_topology(cfg: MapConfig, data: MapData) -> Dictionary:
	var nodes := {}   # Vector2i -> MapNodeData
	for start_col in _start_columns(cfg, data):
		_build_path(cfg, nodes, start_col)
	_inject_branches(cfg, nodes)
	return nodes


# One start per wing (so your first click is also a department choice), extras anywhere.
func _start_columns(cfg: MapConfig, data: MapData) -> Array[int]:
	var cols: Array[int] = []
	var wings: Array[int] = []
	for w in data.wing_count():
		wings.append(w)
	_shuffle(wings)
	var target := mini(cfg.start_nodes, _columns)
	for i in mini(target, wings.size()):
		cols.append(wings[i] * cfg.columns_per_wing + rng.randi_range(0, cfg.columns_per_wing - 1))
	while cols.size() < target:
		var c := rng.randi_range(0, _columns - 1)
		if not cols.has(c):
			cols.append(c)
	return cols


func _build_path(cfg: MapConfig, nodes: Dictionary, start_col: int) -> void:
	var last_row := _floors - 1
	var col := start_col
	for row in _floors:   # rows 0 .. floors-1, each one connects up to row + 1
		var cur := _node(nodes, row, col)
		var next_row := row + 1
		var next_col := col

		if next_row == _floors:
			next_col = _boss_col
		else:
			var valid: Array[int] = []
			var valid_any: Array[int] = []    # ignores crossing, only used if nothing else fits
			for off in [-1, 0, 1]:
				var c: int = col + off
				if c < 0 or c >= _columns:
					continue
				# Must still be able to reach the funnel band by the last regular row
				if _band_distance(c) > last_row - next_row:
					continue
				valid_any.append(c)
				if not _would_cross(nodes, row, col, next_row, c):
					valid.append(c)
			if valid.is_empty():
				valid = valid_any
			if valid.is_empty():
				valid.append(col)

			# Merge bias: sometimes step onto an existing node so paths share nodes
			var existing: Array[int] = []
			for c in valid:
				if nodes.has(Vector2i(next_row, c)):
					existing.append(c)
			if not existing.is_empty() and rng.randf() < cfg.merge_bias:
				next_col = _pick(existing)
			else:
				next_col = _pick(valid)

		var target := _node(nodes, next_row, next_col)
		if not cur.next.has(target.id()):
			cur.next.append(target.id())
		col = next_col


# Nodes with a single exit sometimes get a second one onto an EXISTING neighbour on the next row.
func _inject_branches(cfg: MapConfig, nodes: Dictionary) -> void:
	for node: MapNodeData in nodes.values():
		if node.row >= _floors - 2:
			continue
		if node.next.size() == 1 and rng.randf() < cfg.branch_chance:
			var offsets := [-1, 1]
			_shuffle(offsets)
			for off in offsets:
				var c: int = node.col + off
				var cand := Vector2i(node.row + 1, c)
				if nodes.has(cand) and not node.next.has(cand) \
						and not _would_cross(nodes, node.row, node.col, node.row + 1, c):
					node.next.append(cand)
					break


func _node(nodes: Dictionary, row: int, col: int) -> MapNodeData:
	var id := Vector2i(row, col)
	if not nodes.has(id):
		var n := MapNodeData.new()
		n.row = row
		n.col = col
		nodes[id] = n
	return nodes[id]


func _band_distance(c: int) -> int:
	if c < _band_lo:
		return _band_lo - c
	if c > _band_hi:
		return c - _band_hi
	return 0


# Two edges between the same pair of rows cross if one steps right while the other steps left.
func _would_cross(nodes: Dictionary, r1: int, c1: int, r2: int, c2: int) -> bool:
	for node: MapNodeData in nodes.values():
		if node.row != r1:
			continue
		for t in node.next:
			if t.x != r2:
				continue
			if node.col < c1 and t.y > c2:
				return true
			if node.col > c1 and t.y < c2:
				return true
	return false


func _parents(data: MapData) -> Dictionary:
	var out := {}   # Vector2i -> Array[Vector2i]
	for n in data.nodes:
		for t in n.next:
			if not out.has(t):
				out[t] = []
			out[t].append(n.id())
	return out


# ---- 2. Node types: exact quotas, floor rules, spread out ---------------------------

func _assign_types(cfg: MapConfig, act_cfg: ActConfig, data: MapData, parents: Dictionary) -> void:
	for n in data.nodes:
		if n.row == _floors:
			n.type = MapNodeData.Type.BOSS
		elif n.row == _floors - 1 and cfg.last_floor_all_rest:
			n.type = MapNodeData.Type.REST
		else:
			n.type = MapNodeData.Type.COMBAT   # default; quotas below overwrite some of these

	# Shops: one in each guaranteed zone first, the rest anywhere allowed
	var shops_left := act_cfg.shop_count
	for zone in act_cfg.shop_zones:
		if shops_left <= 0:
			break
		shops_left -= _place_many(MapNodeData.Type.SHOP, 1, zone.x, zone.y, cfg, data, parents)
	_place_many(MapNodeData.Type.SHOP, shops_left, cfg.shop_min_floor, _floors, cfg, data, parents)

	_place_many(MapNodeData.Type.ELITE, act_cfg.elite_count, cfg.elite_min_floor, _floors, cfg, data, parents)
	_place_many(MapNodeData.Type.REST, act_cfg.rest_count, cfg.rest_min_floor, _floors, cfg, data, parents)
	_place_many(MapNodeData.Type.EVENT, act_cfg.event_count, cfg.event_min_floor, _floors, cfg, data, parents)


# Returns how many it managed to place (validate() rejects maps that fall short).
func _place_many(type: MapNodeData.Type, count: int, min_floor: int, max_floor: int,
		cfg: MapConfig, data: MapData, parents: Dictionary) -> int:
	var placed := 0
	while placed < count:
		var cands := _eligible(type, min_floor, max_floor, cfg, data, parents)
		if cands.is_empty():
			break
		_pick_spread(cands, type, data).type = type
		placed += 1
	return placed


func _eligible(type: MapNodeData.Type, min_floor: int, max_floor: int,
		cfg: MapConfig, data: MapData, parents: Dictionary) -> Array[MapNodeData]:
	var out: Array[MapNodeData] = []
	for n in data.nodes:
		if n.type != MapNodeData.Type.COMBAT:
			continue   # already assigned (or boss / last-floor rest)
		var f := n.floor_number()
		if f < min_floor or f > max_floor or f <= cfg.combat_only_floors:
			continue
		if not cfg.allow_adjacent_same and _has_adjacent(n, type, data, parents):
			continue
		out.append(n)
	return out


func _has_adjacent(n: MapNodeData, type: MapNodeData.Type, data: MapData, parents: Dictionary) -> bool:
	for t in n.next:
		if data.get_node_at(t).type == type:
			return true
	for p in parents.get(n.id(), []):
		if data.get_node_at(p).type == type:
			return true
	return false


# Best of 3 random candidates: the one farthest from existing nodes of the same type.
func _pick_spread(cands: Array[MapNodeData], type: MapNodeData.Type, data: MapData) -> MapNodeData:
	var best: MapNodeData = null
	var best_score := -1.0
	for i in 3:
		var c := cands[rng.randi_range(0, cands.size() - 1)]
		var score := 99.0
		for other in data.nodes:
			if other != c and other.type == type:
				score = minf(score, absf(other.row - c.row) + 0.25 * absf(other.col - c.col))
		if score > best_score:
			best = c
			best_score = score
	return best


# ---- 3. Departments -----------------------------------------------------------------

func _assign_departments(cfg: MapConfig, data: MapData) -> void:
	for n in data.nodes:
		if cfg.types_with_department.has(n.type):
			n.department = data.department_of_wing(data.wing_of(n.col))
		else:
			n.department = SymbolData.Department.NONE


# ---- 4. Enemies ---------------------------------------------------------------------

# Floor by floor: skip enemies already on a parent node, then prefer the least-used one so every
# enemy in the pool shows up before any repeats. 4 normal enemies over ~20 combat nodes -> ~5 each.
func _assign_enemies(act_cfg: ActConfig, data: MapData, parents: Dictionary) -> void:
	var usage := {}   # BossData -> times used on this map
	var warned := false
	for n in data.nodes:   # already sorted by row, so parents come first
		var pool := _enemy_pool(n, act_cfg)
		if pool.is_empty():
			if n.is_fight() and not warned and not quiet:
				push_warning("MapGenerator: act %d has no enemies in the pool for %s nodes" % [data.act, MapNodeData.type_label(n.type)])
				warned = true
			continue
		var avoid: Array = []
		for p in parents.get(n.id(), []):
			var pe := data.get_node_at(p).enemy
			if pe != null:
				avoid.append(pe)
		var options := pool.filter(func(e: BossData) -> bool: return not avoid.has(e))
		if options.is_empty():
			options = pool
		var lowest := 1 << 30
		for e in options:
			lowest = mini(lowest, usage.get(e, 0))
		var least := options.filter(func(e: BossData) -> bool: return usage.get(e, 0) == lowest)
		n.enemy = _pick(least)
		usage[n.enemy] = usage.get(n.enemy, 0) + 1


func _enemy_pool(n: MapNodeData, act_cfg: ActConfig) -> Array:
	match n.type:
		MapNodeData.Type.COMBAT:
			if n.floor_number() <= act_cfg.weak_floors and not act_cfg.weak_enemies.is_empty():
				return act_cfg.weak_enemies
			if not act_cfg.normal_enemies.is_empty():
				return act_cfg.normal_enemies
			return act_cfg.weak_enemies
		MapNodeData.Type.ELITE:
			return act_cfg.elite_enemies
		MapNodeData.Type.BOSS:
			return act_cfg.boss_enemies
	return []


# =====================================================================================
# VALIDATION
# =====================================================================================

## Returns a list of rule violations. Empty = the map is good.
func validate(data: MapData, cfg: MapConfig, act_cfg: ActConfig) -> PackedStringArray:
	var p := PackedStringArray()
	data.rebuild_index()

	if data.start_nodes().size() < mini(cfg.start_nodes, 2):
		p.append("too few start nodes")

	# Density: no thin floors (ghost-town maps)
	for r in range(cfg.min_nodes_from_floor - 1, _floors - 2):
		var count := data.nodes_in_row(r).size()
		if count < cfg.min_nodes_per_floor:
			p.append("floor %d has only %d nodes" % [r + 1, count])

	# Geometry: no crossing edges, no sideways jumps (except into the boss)
	for r in _floors:
		var edges: Array[Vector2i] = []   # (from col, to col)
		for n in data.nodes_in_row(r):
			for t in n.next:
				edges.append(Vector2i(n.col, t.y))
				if r + 1 < _floors and absi(t.y - n.col) > 1:
					p.append("jump edge at floor %d" % (r + 1))
		for i in edges.size():
			for j in range(i + 1, edges.size()):
				var a := edges[i]
				var b := edges[j]
				if (a.x < b.x and a.y > b.y) or (a.x > b.x and a.y < b.y):
					p.append("crossing edges at floor %d" % (r + 1))

	# Quotas
	var counts := {}
	var shops_by_zone: Array[int] = []
	for z in act_cfg.shop_zones:
		shops_by_zone.append(0)
	for n in data.nodes:
		if n.row == _floors - 1 and cfg.last_floor_all_rest:
			continue
		counts[n.type] = counts.get(n.type, 0) + 1
		if n.type == MapNodeData.Type.SHOP:
			for i in act_cfg.shop_zones.size():
				var z: Vector2i = act_cfg.shop_zones[i]
				if n.floor_number() >= z.x and n.floor_number() <= z.y:
					shops_by_zone[i] += 1
	_check_count(p, counts, MapNodeData.Type.ELITE, act_cfg.elite_count)
	_check_count(p, counts, MapNodeData.Type.SHOP, act_cfg.shop_count)
	_check_count(p, counts, MapNodeData.Type.REST, act_cfg.rest_count)
	_check_count(p, counts, MapNodeData.Type.EVENT, act_cfg.event_count)
	for i in shops_by_zone.size():
		if shops_by_zone[i] < 1:
			p.append("no shop in floors %d-%d" % [act_cfg.shop_zones[i].x, act_cfg.shop_zones[i].y])

	# Fairness: there must be at least one route that avoids every elite
	if not has_elite_free_path(data):
		p.append("every route crosses an elite")
	return p


func _check_count(p: PackedStringArray, counts: Dictionary, type: MapNodeData.Type, want: int) -> void:
	var got: int = counts.get(type, 0)
	if got != want:
		p.append("%s count is %d, wanted %d" % [MapNodeData.type_label(type), got, want])


func has_elite_free_path(data: MapData) -> bool:
	var safe := {}   # id -> bool
	for r in range(data.floors, -1, -1):
		for n in data.nodes_in_row(r):
			if n.type == MapNodeData.Type.ELITE:
				safe[n.id()] = false
			elif r == data.floors:
				safe[n.id()] = true
			else:
				var ok := false
				for t in n.next:
					if safe.get(t, false):
						ok = true
				safe[n.id()] = ok
	for s in data.start_nodes():
		if safe.get(s.id(), false):
			return true
	return false


# =====================================================================================
# Seeded helpers (Array.shuffle()/pick_random() use the GLOBAL rng and would break seeds)
# =====================================================================================

func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _pick(arr: Array):
	return arr[rng.randi_range(0, arr.size() - 1)]
