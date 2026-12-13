class_name MapLayout extends Resource
## Every dimension of the map in ONE resource, so you can switch layouts while building the game.
## Assign one to MapView.layout (or Main.map_layout). Presets:
##   MapLayout.scrolling()   the tall, scrollable climb (the default values below)
##   MapLayout.compact()     the whole act on one screen, no scrolling
## In a debug build, F6 toggles between them while the map is open and F7 cycles the connector style.
## Make a .tres of this to keep your own tuned version of either.

@export_group("Spacing")
@export var col_spacing: float = 48.0
@export var row_spacing: float = 52.0
@export var node_size: Vector2 = Vector2(30, 28)
@export var boss_size: Vector2 = Vector2(64, 36)
## Extra air between the top floor and the detached boss.
@export var boss_gap: float = 28.0
@export var margin: Vector2 = Vector2(34, 16)
@export var wing_strip_height: float = 18.0

@export_group("Connectors")
## ELBOW: classic org chart (up, across, up). Corners of different connectors can touch and look like one line.
## CHAMFER: short vertical stubs, then a diagonal. Keeps the org-chart verticals but connectors never "kiss".
## STRAIGHT: node to node. The generator guarantees no crossings, so it is always unambiguous.
@export var path_style: MapEdgeView.PathStyle = MapEdgeView.PathStyle.CHAMFER
## CHAMFER only: how far the vertical stub sticks out beyond the node edge, in pixels.
@export var chamfer_stub: float = 6.0

@export_group("Art")
## Scale your node scenes (uniformly) to fit node_size, so art drawn for one layout still works in another.
@export var scale_art_to_node: bool = true


static func scrolling() -> MapLayout:
	return MapLayout.new()

static func compact() -> MapLayout:
	var l := MapLayout.new()
	l.col_spacing = 36.0
	l.row_spacing = 24.0
	l.node_size = Vector2(20, 18)
	l.boss_size = Vector2(44, 24)
	l.boss_gap = 14.0
	l.margin = Vector2(26, 8)
	l.chamfer_stub = 1.0
	return l
