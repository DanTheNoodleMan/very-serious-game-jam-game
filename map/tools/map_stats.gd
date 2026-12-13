class_name MapStats extends RefCounted
## Generates many maps per act and reports what a player will actually see. Use it to tune MapConfig/ActConfig
## with data instead of by eye. From the editor: run map_stats_tool.gd (File > Run).
##   MapStats.run(cfg, 500)  ->  a printable report (also returned as a String)

static func run(cfg: MapConfig, maps_per_act: int = 500, base_seed: int = 12345) -> String:
	var out := PackedStringArray()
	for act in range(1, cfg.total_acts() + 1):
		out.append(_act_report(cfg, act, maps_per_act, base_seed))
	var text := "\n".join(out)
	print(text)
	return text


static func _act_report(cfg: MapConfig, act: int, count: int, base_seed: int) -> String:
	var act_cfg := cfg.get_act(act)
	var gen := MapGenerator.new()
	gen.quiet = true

	var types := MapNodeData.Type.values()
	var node_total := 0
	var type_sum := {}          # type -> total nodes over all maps
	var path_sum := {}          # type -> avg-per-path summed over maps
	var path_count_sum := 0.0
	var noshop_pct := 0.0
	var noelite_pct := 0.0
	var attempts_sum := 0
	var attempts_max := 0
	var failed := 0
	var min_elites_on_path := 99
	var max_elites_on_path := 0
	var elite_floors := {}
	var shop_floors := {}
	var dept_counts := {}
	var row_sum := {}
	for t in types:
		type_sum[t] = 0
		path_sum[t] = 0.0

	for i in count:
		var m := gen.generate(cfg, act, base_seed + i)
		attempts_sum += gen.attempts_used
		attempts_max = maxi(attempts_max, gen.attempts_used)
		if not gen.last_problems.is_empty():
			failed += 1
		node_total += m.nodes.size()
		for n in m.nodes:
			type_sum[n.type] += 1
			row_sum[n.row] = row_sum.get(n.row, 0) + 1
			if n.type == MapNodeData.Type.ELITE:
				elite_floors[n.floor_number()] = elite_floors.get(n.floor_number(), 0) + 1
			if n.type == MapNodeData.Type.SHOP:
				shop_floors[n.floor_number()] = shop_floors.get(n.floor_number(), 0) + 1
			if n.type == MapNodeData.Type.COMBAT:
				dept_counts[n.department] = dept_counts.get(n.department, 0) + 1

		# Per-route averages over EVERY route from a start node to the boss (DP over the DAG)
		var paths := {}     # id -> number of routes reaching it
		var sums := {}      # id -> { type: total count of that type over those routes }
		var elite_min := {}
		var elite_max := {}
		var noshop := {}      # id -> routes reaching it with no shop on them
		var noelite := {}
		for r in m.rows():
			for n in m.nodes_in_row(r):
				var id := n.id()
				var parents := m.parents_of(id)
				var cnt := 1 if r == 0 else 0
				var ns := 1 if r == 0 else 0
				var ne := 1 if r == 0 else 0
				var s := {}
				for t in types:
					s[t] = 0
				var emin := 0
				var emax := 0
				if r > 0:
					emin = 1 << 30
					emax = 0
				for p in parents:
					var pid := p.id()
					cnt += paths[pid]
					ns += noshop[pid]
					ne += noelite[pid]
					for t in types:
						s[t] += sums[pid][t]
					emin = mini(emin, elite_min[pid])
					emax = maxi(emax, elite_max[pid])
				if r == 0:
					emin = 0
					emax = 0
				var is_elite := 1 if n.type == MapNodeData.Type.ELITE else 0
				for t in types:
					s[t] += cnt * (1 if n.type == t else 0)
				paths[id] = cnt
				noshop[id] = 0 if n.type == MapNodeData.Type.SHOP else ns
				noelite[id] = 0 if n.type == MapNodeData.Type.ELITE else ne
				sums[id] = s
				elite_min[id] = emin + is_elite
				elite_max[id] = emax + is_elite
		var boss := m.boss_node()
		var bid := boss.id()
		path_count_sum += paths[bid]
		noshop_pct += float(noshop[bid]) / float(paths[bid])
		noelite_pct += float(noelite[bid]) / float(paths[bid])
		for t in types:
			path_sum[t] += float(sums[bid][t]) / float(paths[bid])
		min_elites_on_path = mini(min_elites_on_path, elite_min[bid])
		max_elites_on_path = maxi(max_elites_on_path, elite_max[bid])

	var lines := PackedStringArray()
	lines.append("=== ACT %d: %s  (%d maps, seed %d+) ===" % [act, act_cfg.act_name, count, base_seed])
	lines.append("attempts per map: avg %.2f, max %d | maps that never passed validation: %d" % [float(attempts_sum) / count, attempts_max, failed])
	lines.append("nodes per map (avg): %.1f total" % (float(node_total) / count))
	var per_map := PackedStringArray()
	for t in types:
		per_map.append("%s %.1f" % [MapNodeData.type_label(t), float(type_sum[t]) / count])
	lines.append("  by type: " + " | ".join(per_map))
	var rows := PackedStringArray()
	for r in range(cfg.floors + 1):
		rows.append("%d" % roundi(float(row_sum.get(r, 0)) / count))
	lines.append("  nodes per floor (1..boss): " + " ".join(rows))
	lines.append("routes per map (start -> boss): avg %.1f" % (path_count_sum / count))
	var per_route := PackedStringArray()
	for t in types:
		per_route.append("%s %.1f" % [MapNodeData.type_label(t), path_sum[t] / count])
	lines.append("  what an average route passes through: " + " | ".join(per_route))
	lines.append("  elites on a route: fewest %d, most %d" % [min_elites_on_path, max_elites_on_path])
	lines.append("  routes that never see a shop: %.0f%% | routes with no elite: %.0f%%" % [100.0 * noshop_pct / count, 100.0 * noelite_pct / count])
	lines.append("elites by floor: " + _hist(elite_floors, cfg.floors))
	lines.append("shops by floor:  " + _hist(shop_floors, cfg.floors))
	var depts := PackedStringArray()
	for d in dept_counts.keys():
		depts.append("%s %.1f" % [SymbolData.Department.keys()[d], float(dept_counts[d]) / count])
	lines.append("combat nodes per department (avg): " + " | ".join(depts))
	return "\n".join(lines)


static func _hist(h: Dictionary, floors: int) -> String:
	var parts := PackedStringArray()
	for f in range(1, floors + 1):
		parts.append("%d:%d" % [f, h.get(f, 0)])
	return " ".join(parts)
