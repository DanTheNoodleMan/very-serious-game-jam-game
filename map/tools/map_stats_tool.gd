@tool
extends EditorScript
## File > Run (Ctrl+Shift+X) with this script open. Prints a report for your MapConfig.

const CONFIG_PATH := "res://map/map_config.tres"   # change to wherever you save your MapConfig
const MAPS_PER_ACT := 500

func _run() -> void:
	var cfg: MapConfig = load(CONFIG_PATH) as MapConfig
	if cfg == null:
		print("No MapConfig at %s, using defaults" % CONFIG_PATH)
		cfg = MapConfig.make_default()
	MapStats.run(cfg, MAPS_PER_ACT)
