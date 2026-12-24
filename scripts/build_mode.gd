## Build Mode: a clipboard hanging over the hallway with three tools. Add opens
## the inventory (the clipboard then covers the screen), Move drags items around
## and between sections, and Put Away returns them to the inventory.
## hub.gd adds one when the Workshop door is clicked, and removes it on closed.
class_name BuildMode
extends CanvasLayer

signal closed

const CLIPBOARD_SCENE := preload("res://scenes/prefabs/Build Room/build_mode_clipboard.tscn")
const SLOT_SCENE := preload("res://sprites/build_mode/build_mode_item_slot.tscn")
const ADD_ICON := preload("res://sprites/build_mode/add_icon.png")
const MOVE_ICON := preload("res://sprites/build_mode/move_icon.png")
const TRASH_ICON := preload("res://sprites/build_mode/trash_icon.png")
const DOOR_TEXTURE := preload("res://sprites/hub_door.png")

enum Tool { NONE, MOVE, PUT_AWAY }

const SLOT_ART_SIZE := 261.0
const CLIPBOARD_CENTER := Vector2(560, 324) # of the drawing, within its scene
const CLIPBOARD_SIZE := Vector2(1017, 648)
const SCREEN := Vector2(1152, 648)
const PEEK_HEIGHT := 190.0 # how much of the clipboard shows with the tools on it
const FULL_SCALE := 1.16 # makes it cover the whole screen,
const FULL_CENTER_Y := 282.0 # with its center here
const SLIDE_TIME := 0.3
const EDGE_DWELL := 0.45 # holding an item at the screen edge this long moves on
const INK := Color(0.12, 0.2, 0.4)
const SELECTED_TINT := Color(1.0, 0.9, 0.45)
const HOVER_TINT := Color(1.25, 1.25, 1.25)
const BLOCKED_TINT := Color(1.0, 0.5, 0.5)

var _hub: Node2D
var _decor: HubDecor
var _tool := Tool.NONE
var _clipboard: Node2D
var _toolbar: Node2D # the three slots and the exit arrow, on the clipboard
var _tool_slots := {} # Tool -> its slot
var _inventory: Control
var _grid: GridContainer
var _empty_label: Label
var _hint: Label
var _slide: Tween
var _hovered := 0 # item id under the pointer, or 0
var _dragging := 0 # item id being dragged, or 0
var _grab := Vector2.ZERO # from the pointer to the dragged item's foot
var _pointer := Vector2.ZERO
var _edge_time := 0.0


func setup(hub: Node2D, decor: HubDecor) -> BuildMode:
	_hub = hub
	_decor = decor
	return self


func _init() -> void:
	layer = 4 # under the hallway's edge arrows


func _ready() -> void:
	# Takes every click on the hallway, so doors don't open while building.
	var catcher := Control.new()
	catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	catcher.gui_input.connect(_on_hallway_input)
	add_child(catcher)

	_hint = Label.new()
	_hint.position = Vector2(0, PEEK_HEIGHT + 4)
	_hint.size = Vector2(SCREEN.x, 30)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_color_override("font_outline_color", INK)
	_hint.add_theme_constant_override("outline_size", 8)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)

	_clipboard = CLIPBOARD_SCENE.instantiate()
	(_clipboard.get_node("Area2D") as Area2D).input_pickable = false
	add_child(_clipboard)
	# Sits at the top of the clipboard, so it's only on screen with the inventory.
	var back: TextureButton = _clipboard.get_node("BackButton")
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(_close_inventory)
	_build_toolbar()
	_build_inventory()

	var peek := _peek_position()
	_clipboard.position = peek - Vector2(0, PEEK_HEIGHT)
	_slide_clipboard(peek, 1.0)
	_say("Pick a tool to change the hallway.")


func _process(delta: float) -> void:
	if _dragging != 0:
		_update_drag(delta)
	elif covers_screen():
		_set_hovered(0)
	else:
		_set_hovered(_decor.item_at(_pointer) if _tool != Tool.NONE else 0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if covers_screen():
			_close_inventory()
		else:
			_close()


## True while the inventory is open.
func covers_screen() -> bool:
	return _inventory.visible


func is_dragging() -> bool:
	return _dragging != 0


func _close() -> void:
	_drop()
	_set_hovered(0)
	closed.emit()


func _say(text: String) -> void:
	_hint.text = text


## ---------------------------------------------------------------------------
## The clipboard
## ---------------------------------------------------------------------------

func _peek_position() -> Vector2:
	return Vector2(SCREEN.x / 2.0, PEEK_HEIGHT - CLIPBOARD_SIZE.y / 2.0) - CLIPBOARD_CENTER


func _slide_clipboard(to: Vector2, to_scale: float) -> Tween:
	if _slide != null:
		_slide.kill()
	_slide = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide.tween_property(_clipboard, "position", to, SLIDE_TIME)
	_slide.tween_property(_clipboard, "scale", Vector2.ONE * to_scale, SLIDE_TIME)
	return _slide


func _build_toolbar() -> void:
	# Laid out in screen positions for while the clipboard peeks in.
	_toolbar = Node2D.new()
	_toolbar.position = -_peek_position()
	_clipboard.add_child(_toolbar)
	var tools := [
		["Add", ADD_ICON, _open_inventory, Tool.NONE],
		["Move", MOVE_ICON, _select_tool.bind(Tool.MOVE), Tool.MOVE],
		["Put away", TRASH_ICON, _select_tool.bind(Tool.PUT_AWAY), Tool.PUT_AWAY],
	]
	for i in tools.size():
		var slot := _make_slot(tools[i][1], 92.0, tools[i][2], tools[i][0])
		slot.position = Vector2(SCREEN.x / 2.0 + (i - 1) * 160.0 - 46.0, 16)
		_toolbar.add_child(slot)
		if tools[i][3] != Tool.NONE:
			_tool_slots[tools[i][3]] = slot
	# The clipboard's own back button is off screen while it peeks in, so this is
	# a second one, which leaves Build Mode.
	var exit: TextureButton = _clipboard.get_node("BackButton").duplicate(0) # 0: without its signals
	exit.name = "ExitButton"
	exit.position = Vector2(900, 30)
	exit.pressed.connect(_close)
	_toolbar.add_child(exit)


## An item slot with an icon in it and a caption below, that can be clicked.
func _make_slot(icon: Texture2D, side: float, action: Callable, caption: String,
		overlay: Texture2D = null) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = Vector2(side, side + 28.0)
	slot.size = slot.custom_minimum_size

	var art: Node2D = SLOT_SCENE.instantiate()
	art.name = "Art"
	(art.get_node("Area2D") as Area2D).input_pickable = false
	art.position = Vector2.ONE * side / 2.0
	art.scale = Vector2.ONE * side / SLOT_ART_SIZE
	slot.add_child(art)

	slot.add_child(_make_icon(icon, Rect2(Vector2.ONE * side * 0.18, Vector2.ONE * side * 0.64)))
	if overlay != null: # the sign on a door
		var sign_icon := _make_icon(overlay, Rect2(side * 0.4, side * 0.27, side * 0.2, side * 0.16))
		sign_icon.modulate = Color(0.6, 0.56, 0.51)
		slot.add_child(sign_icon)

	var label := Label.new()
	label.text = caption
	label.position = Vector2(-20, side)
	label.size = Vector2(side + 40, 26)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", INK)
	label.add_theme_color_override("font_outline_color", Color.WHITE)
	label.add_theme_constant_override("outline_size", 6)
	slot.add_child(label)

	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.size = Vector2(side, side)
	# So the inventory can still be scrolled by dragging on a touchscreen.
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.pressed.connect(action)
	slot.add_child(button)
	return slot


func _make_icon(texture: Texture2D, rect: Rect2) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = rect.position
	icon.size = rect.size
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _select_tool(tool: Tool) -> void:
	_tool = tool
	for t in _tool_slots:
		_tool_slots[t].get_node("Art").modulate = SELECTED_TINT if t == tool else Color.WHITE
	match tool:
		Tool.MOVE:
			_say("Drag an item to move it. Hold it at the edge of the screen to change section.")
		Tool.PUT_AWAY:
			_say("Click an item to put it back in your inventory.")


## ---------------------------------------------------------------------------
## Add: the inventory
## ---------------------------------------------------------------------------

func _build_inventory() -> void:
	_inventory = Control.new()
	_inventory.set_anchors_preset(Control.PRESET_FULL_RECT)
	_inventory.mouse_filter = Control.MOUSE_FILTER_IGNORE # the back button is behind it
	_inventory.visible = false
	add_child(_inventory)

	var title := Label.new()
	title.text = "Your items"
	title.position = Vector2(105, 127)
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", INK)
	title.add_theme_color_override("font_outline_color", Color.WHITE)
	title.add_theme_constant_override("outline_size", 8)
	_inventory.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(105, 178)
	scroll.size = Vector2(942, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_inventory.add_child(scroll)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 6)
	scroll.add_child(margin)
	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 60)
	_grid.add_theme_constant_override("v_separation", 14)
	margin.add_child(_grid)

	_empty_label = Label.new()
	_empty_label.text = "Nothing here yet. The Online Store on the office PC\nsells things for the hallway."
	_empty_label.position = Vector2(105, 310)
	_empty_label.size = Vector2(942, 60)
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.add_theme_font_size_override("font_size", 22)
	_empty_label.add_theme_color_override("font_color", INK)
	_empty_label.add_theme_color_override("font_outline_color", Color.WHITE)
	_empty_label.add_theme_constant_override("outline_size", 8)
	_inventory.add_child(_empty_label)


func _open_inventory() -> void:
	_fill_inventory()
	_hint.visible = false
	_toolbar.visible = false
	_inventory.visible = true
	_inventory.modulate.a = 0.0
	var tween := _slide_clipboard(Vector2(SCREEN.x / 2.0, FULL_CENTER_Y) - CLIPBOARD_CENTER * FULL_SCALE, FULL_SCALE)
	tween.tween_property(_inventory, "modulate:a", 1.0, SLIDE_TIME)


func _close_inventory() -> void:
	_inventory.visible = false
	_toolbar.visible = true
	_hint.visible = true
	_slide_clipboard(_peek_position(), 1.0)


## One slot per kind of item, with how many there are. Mats that were used once
## and food bags that were opened get their own slots.
func _fill_inventory() -> void:
	for child in _grid.get_children():
		child.queue_free()
	var stacks := {} # caption -> items
	for entry in Global.stored_hub_items():
		var caption := _caption(entry)
		if not stacks.has(caption):
			stacks[caption] = []
		stacks[caption].append(entry)
	for caption in stacks:
		var entry: Dictionary = stacks[caption][0]
		var info: Dictionary = Global.HUB_ITEMS[entry.item]
		var icon := Global.trimmed_texture(info.icon)
		var is_door := info.has("door")
		var count: int = stacks[caption].size()
		_grid.add_child(_make_slot(DOOR_TEXTURE if is_door else icon, 120.0,
			_add_item.bind(int(entry.id)),
			caption if count == 1 else "%s x%d" % [caption, count],
			icon if is_door else null))
	_empty_label.visible = stacks.is_empty()


func _caption(entry: Dictionary) -> String:
	var item_name: String = Global.HUB_ITEMS[entry.item].name
	if entry.item == "litter_mat" and int(entry.get("uses", 0)) > 0:
		return "Used " + item_name
	if entry.item == "food_bag":
		var left := float(entry.get("seconds_left", 0.0))
		if left < Global.FOOD_BAG_SECONDS:
			return "%s (%dd %dh)" % [item_name, int(left / 86400.0), int(fmod(left, 86400.0) / 3600.0)]
	return item_name


## Puts an item in the middle of the section on screen, ready to be dragged.
func _add_item(id: int) -> void:
	var entry := Global.hub_item(id)
	_close_inventory()
	if entry.is_empty():
		return
	var item_name: String = Global.HUB_ITEMS[entry.item].name
	if not Global.can_place_hub_item(entry.item):
		_say("There is already a %s in the hallway." % item_name)
		return
	var section: String = _hub.current_section()
	var foot = _decor.free_spot(id, entry.item, section)
	if foot == null:
		if Global.HUB_ITEMS[entry.item].has("door"):
			_say("There's no room for another door here. Try another section.")
		else:
			_say("There are puddles in the way. Wipe them up or try another section.")
		return
	if Global.place_hub_item(id, section, foot.x, foot.y):
		_select_tool(Tool.MOVE)
		_say("%s added! Drag it where you want it." % item_name)


## ---------------------------------------------------------------------------
## Move and Put away
## ---------------------------------------------------------------------------

func _on_hallway_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_pointer = event.position
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not event.pressed:
		_drop()
		return
	if covers_screen():
		return
	var id := _decor.item_at(_pointer)
	if id == 0:
		return
	match _tool:
		Tool.NONE:
			_say("Pick Move or Put away first.")
		Tool.MOVE:
			_start_drag(id)
		Tool.PUT_AWAY:
			_put_away(id)


func _put_away(id: int) -> void:
	var item: String = Global.hub_item(id).item
	var item_name: String = Global.HUB_ITEMS[item].name
	if Global.store_hub_item(id):
		_hovered = 0
		_say("%s is back in your inventory." % item_name)
	elif item == "cat_wash":
		_say("Crispy is using the Cat Wash right now.")
	else:
		_say("The %s has to stay in the hallway." % item_name)


func _start_drag(id: int) -> void:
	var entry := Global.hub_item(id)
	if entry.item == "cat_wash" and Global.cat_washing:
		_say("Crispy is using the Cat Wash right now.")
		return
	var spot := _decor.spot_of(entry)
	_dragging = id
	_grab = Vector2(_hub.get_node(spot.section).position.x + spot.x, spot.y) - _pointer
	_edge_time = 0.0
	if entry.item == "food_bag":
		_say("Food Bag: %s left." % Global.format_time_left(Global.food_bag_seconds_left()))


func _drag_foot(item: String) -> Vector2:
	var section_x: float = _hub.get_node(_hub.current_section()).position.x
	return _decor.clamp_foot(item, _pointer + _grab - Vector2(section_x, 0))


func _update_drag(delta: float) -> void:
	var entry := Global.hub_item(_dragging)
	if entry.is_empty(): # a food bag can run out while it is being held
		_dragging = 0
		return
	var side: int = _hub.edge_at(_pointer)
	_edge_time = _edge_time + delta if side != 0 else 0.0
	if _edge_time >= EDGE_DWELL:
		_edge_time = 0.0
		_hub.go_side(side)

	var section: String = _hub.current_section()
	var foot := _drag_foot(entry.item)
	_decor.show_at(_dragging, section, foot)
	_decor.node_of(_dragging).modulate = \
		HOVER_TINT if _decor.can_stand(_dragging, entry.item, section, foot) else BLOCKED_TINT


func _drop() -> void:
	if _dragging == 0:
		return
	var id := _dragging
	_dragging = 0
	var entry := Global.hub_item(id)
	if entry.is_empty():
		return
	_decor.node_of(id).modulate = Color.WHITE
	_hovered = 0
	var section: String = _hub.current_section()
	var foot := _drag_foot(entry.item)
	if _decor.can_stand(id, entry.item, section, foot):
		Global.place_hub_item(id, section, foot.x, foot.y)
	else:
		_decor.refresh() # back where it was
		_say("Doors can't cover each other." if Global.HUB_ITEMS[entry.item].has("door")
			else "There's a puddle there. Wipe it up first.")


func _set_hovered(id: int) -> void:
	if id == _hovered:
		return
	var old := _decor.node_of(_hovered)
	if is_instance_valid(old):
		old.modulate = Color.WHITE
	_hovered = id
	if id != 0:
		var blocked := _tool == Tool.PUT_AWAY and not Global.can_store_hub_item(id)
		_decor.node_of(id).modulate = BLOCKED_TINT if blocked else HOVER_TINT
