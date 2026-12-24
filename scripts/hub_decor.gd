## Shows the placed items of Global.hub_items in the hallway and works out where
## they can go. Doors are the buttons already in hub.tscn; everything else is
## spawned here. Positions are an item's bottom center within its section.
class_name HubDecor
extends Node

const DOOR_SIZE := Vector2(145, 256)
const EDGE_MARGIN := 48.0 # keeps items clear of the edges that switch sections
# How the items that are not doors look (their size is in Global.HUB_ITEMS). foot
# is from the scene's origin to its bottom center, and min_y/max_y is how far up
# and down the floor its foot can go (y is where it lands when first placed).
const PROPS := {
	"cat_wash": {"scene": preload("res://scenes/prefabs/cat_wash.tscn"),
		"foot": Vector2(0, 95), "y": 600.0, "min_y": 540.0, "max_y": 630.0},
	"food_bag": {"scene": preload("res://scenes/prefabs/food_bag.tscn"),
		"foot": Vector2(0, 53), "y": 560.0, "min_y": 510.0, "max_y": 630.0},
	"litter_mat": {"scene": preload("res://scenes/prefabs/litter_mat.tscn"),
		"foot": Vector2(0, 30), "y": 615.0, "min_y": 550.0, "max_y": 635.0},
}

var _hub: Node2D
var _open_sections: Array
var _section_width := 1152.0
var _doors := {} # door item -> its button
var _props := {} # item id -> the holder of its prop
var _door_homes := {} # door item -> its spot in hub.tscn


func setup(hub: Node2D, open_sections: Array, section_width: float) -> void:
	_hub = hub
	_open_sections = open_sections
	_section_width = section_width
	for section in open_sections:
		var props := Node2D.new()
		props.name = "Props"
		props.y_sort_enabled = true # items further down the floor are in front
		hub.get_node(section).add_child(props)
	for item in Global.HUB_ITEMS:
		if Global.HUB_ITEMS[item].has("door"):
			var path: String = Global.HUB_ITEMS[item].door
			var door: Control = hub.get_node(path)
			_door_homes[item] = {"section": path.get_slice("/", 0),
				"x": door.position.x + DOOR_SIZE.x / 2.0, "y": door.position.y + DOOR_SIZE.y}
			_doors[item] = door
	refresh()
	Global.hub_items_changed.connect(refresh)


## Brings the hallway in line with Global.hub_items.
func refresh() -> void:
	for item in _doors:
		_doors[item].visible = not Global.placed_hub_items(item).is_empty()
	for id in _props.keys():
		if not Global.hub_item(id).get("placed", false):
			_props[id].queue_free()
			_props.erase(id)
	for entry in Global.placed_hub_items():
		if PROPS.has(entry.item) and not _props.has(int(entry.id)):
			_props[int(entry.id)] = _spawn(entry)
		var spot := spot_of(entry)
		show_at(int(entry.id), spot.section, Vector2(spot.x, spot.y))


func _spawn(entry: Dictionary) -> Node2D:
	var info: Dictionary = PROPS[entry.item]
	var holder := Node2D.new()
	var prop: Node2D = info.scene.instantiate()
	prop.position = -info.foot
	if prop is LitterMat:
		prop.item_id = int(entry.id)
	holder.add_child(prop)
	return holder


## {section, x, y} of a placed item. Doors that were never moved are where
## hub.tscn has them, as is anything saved in a section that is not open.
func spot_of(entry: Dictionary) -> Dictionary:
	var home: Dictionary = _door_homes.get(entry.item,
		{"section": Global.HUB_SECTION, "x": _section_width / 2.0, "y": PROPS.get(entry.item, {}).get("y", 0.0)})
	if not entry.has("x") or not entry.get("section", "") in _open_sections:
		return home
	var foot := clamp_foot(entry.item, Vector2(float(entry.x), float(entry.y)))
	return {"section": entry.section, "x": foot.x, "y": foot.y}


## Moves an item's node without saving it, e.g. while it is being dragged.
func show_at(id: int, section: String, foot: Vector2) -> void:
	var node := node_of(id)
	var is_door := node is TextureButton
	var parent_path := section + ("/Doors" if is_door else "/Props")
	var parent := _hub.get_node(parent_path)
	if node.get_parent() == null:
		parent.add_child(node)
	elif node.get_parent() != parent:
		node.reparent(parent, false)
	node.position = foot - Vector2(DOOR_SIZE.x / 2.0, DOOR_SIZE.y) if is_door else foot


## The door or prop of an item, or null if it is not in the hallway.
func node_of(id: int) -> CanvasItem:
	if _props.has(id):
		return _props[id]
	return _doors.get(Global.hub_item(id).get("item", ""))


func size_of(item: String) -> Vector2:
	return Global.HUB_ITEMS[item].get("size", DOOR_SIZE)


## The nearest spot an item may stand: doors slide along the wall, the rest
## stays on the floor.
func clamp_foot(item: String, foot: Vector2) -> Vector2:
	var margin := EDGE_MARGIN + size_of(item).x / 2.0
	foot.x = clampf(foot.x, margin, _section_width - margin)
	if PROPS.has(item):
		foot.y = clampf(foot.y, PROPS[item].min_y, PROPS[item].max_y)
	else:
		foot.y = _door_homes[item].y
	return foot


## Doors may not cover each other, or one could not be clicked. Everything else
## may not stand on a puddle.
func can_stand(id: int, item: String, section: String, foot: Vector2) -> bool:
	if PROPS.has(item):
		return not _on_puddle(item, section, foot)
	return _is_clear(id, item, section, foot.x, DOOR_SIZE.x)


## Goes by the puddles in the hallway, so ones placed by hand in hub.tscn count.
func _on_puddle(item: String, section: String, foot: Vector2) -> bool:
	var rect := Global.hub_item_rect(item, foot)
	for puddle: PeePuddle in get_tree().get_nodes_in_group("pee_puddles"):
		if not puddle.wiped_up and not puddle.is_queued_for_deletion() \
				and puddle.get_parent().name == section \
				and rect.intersects(Global.puddle_rect(puddle.position)):
			return true
	return false


func _is_clear(id: int, item: String, section: String, x: float, distance: float) -> bool:
	for other in Global.placed_hub_items():
		if int(other.id) == id or PROPS.has(other.item) != PROPS.has(item):
			continue
		var spot := spot_of(other)
		if spot.section == section and absf(spot.x - x) < distance:
			return false
	return true


## Where to put a new item in a section: the clear spot closest to the middle, or
## null if there is none. Items other than doors may overlap each other when the
## section is full, but never a puddle.
func free_spot(id: int, item: String, section: String) -> Variant:
	var rows: Array[float] = [0.0] # doors only have the one
	if PROPS.has(item):
		rows = [PROPS[item].y]
		for y in range(int(PROPS[item].max_y), int(PROPS[item].min_y) - 1, -10):
			rows.append(float(y))
	for may_overlap in ([false, true] if PROPS.has(item) else [false]):
		for y in rows:
			for step in int(_section_width / 20.0):
				for side in [1, -1]:
					var foot := clamp_foot(item, Vector2(_section_width / 2.0 + side * step * 10.0, y))
					if (may_overlap or _is_clear(id, item, section, foot.x, size_of(item).x)) \
							and can_stand(id, item, section, foot):
						return foot
	return null


## The id of the placed item at a point on the screen, or 0. Items standing in
## front win.
func item_at(point: Vector2) -> int:
	var best := 0
	var best_depth := -INF
	for entry in Global.placed_hub_items():
		var spot := spot_of(entry)
		var size := size_of(entry.item)
		var foot := Vector2(_hub.get_node(spot.section).position.x + spot.x, spot.y)
		var depth: float = spot.y + (10000.0 if PROPS.has(entry.item) else 0.0)
		if depth > best_depth and Rect2(foot - Vector2(size.x / 2.0, size.y), size).has_point(point):
			best = int(entry.id)
			best_depth = depth
	return best


## The placed Cat Wash as {prop, section, x, y} (x, y being its center within
## the section), or empty if there is none.
func cat_wash() -> Dictionary:
	for entry in Global.placed_hub_items("cat_wash"):
		var spot := spot_of(entry)
		var foot: Vector2 = PROPS.cat_wash.foot
		return {"prop": _props[int(entry.id)].get_child(0), "section": spot.section,
			"x": spot.x - foot.x, "y": spot.y - foot.y}
	return {}
