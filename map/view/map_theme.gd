class_name MapTheme extends Resource
## The look of the map. EVERYTHING here is optional: with an empty MapTheme the map draws itself using
## built-in pictograms and letter badges, so you can play before any art exists.
## Drop textures in as they get drawn; they replace the fallbacks one by one.

@export_group("Art (all optional)")
## Your pixel font. Empty = Godot's fallback font.
@export var font: Font
@export var icon_combat: Texture2D
@export var icon_elite: Texture2D
@export var icon_rest: Texture2D
@export var icon_shop: Texture2D
@export var icon_event: Texture2D
@export var icon_boss: Texture2D
@export var glyph_finance: Texture2D
@export var glyph_hr: Texture2D
@export var glyph_it: Texture2D
@export var glyph_management: Texture2D
@export var glyph_sales: Texture2D
@export var icon_size: Vector2 = Vector2(12, 12)
@export var glyph_size: Vector2 = Vector2(8, 8)

@export_group("Scenes (all optional)")
## Your own art as scenes. Each one is WRAPPED by the map code, so no scripts are needed on them.
## Node scene conventions (all optional): a descendant named "Icon" (Sprite2D/TextureRect), "Glyph" (department badge),
## and an AnimationPlayer with any of: reveal, select, hover, state_future, state_past, state_visited,
## state_reachable, state_current. Missing animations fall back to built-in tweens.
## Edge scene: a Line2D (or a scene containing a Line2D named "Line"). Code sets its points and tints it per state.
## Background scene: anything; if its root has a layout(info: Dictionary) method it receives the wing rects etc.
@export var node_scene_combat: PackedScene
@export var node_scene_elite: PackedScene
@export var node_scene_rest: PackedScene
@export var node_scene_shop: PackedScene
@export var node_scene_event: PackedScene
@export var node_scene_boss: PackedScene
@export var edge_scene: PackedScene
## false (default): your edge art keeps its own colours and is only faded per state.
## true: it is tinted with the edge colours below (use a white/neutral texture).
@export var tint_custom_edges: bool = false
@export var background_scene: PackedScene

@export_group("Hover focus")
## Hover a node: unrelated edges/nodes fade to these. Hover a wing label: other departments fade.
@export_range(0.0, 1.0) var dim_edges: float = 0.15
@export_range(0.0, 1.0) var dim_nodes: float = 0.5
@export var edge_width: float = 1.6

@export_group("Colors")
## No red/blue/green/yellow here on purpose: those mean damage/shield/heal/utility everywhere else.
@export var backdrop: Color = Color("#14111c")
@export var wing_band: Color = Color(1, 1, 1, 0.03)
@export var floor_line: Color = Color(1, 1, 1, 0.04)
@export var text: Color = Color("#e8e2d0")
@export var text_dim: Color = Color("#7d7a8c")
@export var node_bg: Color = Color("#26242e")
@export var node_bg_visited: Color = Color("#3b3849")
@export var node_border: Color = Color("#6b6880")
@export var highlight: Color = Color("#e8e2d0")
@export var boss_accent: Color = Color("#9B5DE5")
@export var edge_idle: Color = Color(0.55, 0.55, 0.62, 0.35)
@export var edge_available: Color = Color("#e8e2d0")
@export var edge_walked: Color = Color(0.91, 0.89, 0.82, 0.8)
@export var tooltip_bg: Color = Color("#0d0a14")

@export_group("Hover hints")
@export var hint_combat: String = "Reward: cash + a new hire"
@export var hint_elite: String = "Tougher. Reward: a policy (relic) + a hire"
@export var hint_rest: String = "Heal, or promote a symbol"
@export var hint_shop: String = "Spend Petty Cash"
@export var hint_event: String = "Something unscheduled"
@export var hint_boss: String = "Reward: a policy choice, bigger headcount"


func icon_for(type: MapNodeData.Type) -> Texture2D:
	match type:
		MapNodeData.Type.COMBAT: return icon_combat
		MapNodeData.Type.ELITE: return icon_elite
		MapNodeData.Type.REST: return icon_rest
		MapNodeData.Type.SHOP: return icon_shop
		MapNodeData.Type.EVENT: return icon_event
		MapNodeData.Type.BOSS: return icon_boss
	return null

func node_scene_for(type: MapNodeData.Type) -> PackedScene:
	match type:
		MapNodeData.Type.COMBAT: return node_scene_combat
		MapNodeData.Type.ELITE: return node_scene_elite
		MapNodeData.Type.REST: return node_scene_rest
		MapNodeData.Type.SHOP: return node_scene_shop
		MapNodeData.Type.EVENT: return node_scene_event
		MapNodeData.Type.BOSS: return node_scene_boss
	return null

func glyph_for(dept: SymbolData.Department) -> Texture2D:
	match dept:
		SymbolData.Department.FINANCE: return glyph_finance
		SymbolData.Department.HR: return glyph_hr
		SymbolData.Department.IT: return glyph_it
		SymbolData.Department.MANAGEMENT: return glyph_management
		SymbolData.Department.SALES: return glyph_sales
	return null

func hint_for(type: MapNodeData.Type) -> String:
	match type:
		MapNodeData.Type.COMBAT: return hint_combat
		MapNodeData.Type.ELITE: return hint_elite
		MapNodeData.Type.REST: return hint_rest
		MapNodeData.Type.SHOP: return hint_shop
		MapNodeData.Type.EVENT: return hint_event
		MapNodeData.Type.BOSS: return hint_boss
	return ""

static func dept_name(dept: SymbolData.Department) -> String:
	match dept:
		SymbolData.Department.FINANCE: return "Finance"
		SymbolData.Department.HR: return "HR"
		SymbolData.Department.IT: return "IT"
		SymbolData.Department.MANAGEMENT: return "Management"
		SymbolData.Department.SALES: return "Sales"
	return ""

## One-letter badge used until a department glyph texture exists.
static func dept_letter(dept: SymbolData.Department) -> String:
	match dept:
		SymbolData.Department.FINANCE: return "F"
		SymbolData.Department.HR: return "H"
		SymbolData.Department.IT: return "I"
		SymbolData.Department.MANAGEMENT: return "M"
		SymbolData.Department.SALES: return "S"
	return ""
