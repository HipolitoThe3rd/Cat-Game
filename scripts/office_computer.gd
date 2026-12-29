### The office PC: a home screen with the account login and the online store.
### Built in code like WelcomeBack; office.gd adds one when the PC is clicked.
class_name OfficeComputer
extends CanvasLayer

const COLOR_SCREEN := Color(0.13, 0.2, 0.25)
const COLOR_BORDER := Color(0.35, 0.5, 0.58)
const COLOR_GOLD := Color(1.0, 0.84, 0.3)
const COLOR_ERROR := Color(0.95, 0.5, 0.45)
const COLOR_OK := Color(0.4, 0.85, 0.4)
const COLOR_HINT := Color(0.7, 0.7, 0.7)
const FOOD_BAG_ICON := "res://sprites/mood_and_room_icons/food_bag.png"
const LITTER_MAT_ICON := "res://sprites/mood_and_room_icons/litter_bag.png"
const CAT_WASH_ICON := "res://sprites/mood_and_room_icons/cat_wash.png"
const BUILD_HINT := "Place it in the hallway from the Workshop door."

var _panel: PanelContainer
var _title: Label
var _wallet: Label
var _home_button: Button
var _content: MarginContainer # holds whichever screen is showing
var _status: Label
var _patterns_grid: GridContainer
var _food_status: Label
var _mat_status: Label
var _wash_status: Label
var _wash_button: Button


func _init() -> void:
	layer = 10


func _ready() -> void:
	# Swallows clicks so the office behind the screen cannot be pressed through it.
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_SCREEN
	style.border_color = COLOR_BORDER
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(960, 560)
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 20)
	_panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	# Title bar: [< Home]  Title  ...  Kitcoins  [Close]
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	box.add_child(bar)
	_home_button = _button("< Home", 18, _show_home)
	bar.add_child(_home_button)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 28)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_title)
	_wallet = Label.new()
	_wallet.add_theme_font_size_override("font_size", 22)
	_wallet.add_theme_color_override("font_color", COLOR_GOLD)
	bar.add_child(_wallet)
	var close := _button("Close", 18, _turn_off)
	close.pressed.disconnect(_play_click) # turning off has its own sound
	bar.add_child(close)

	box.add_child(HSeparator.new())

	_content = MarginContainer.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_content)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 18)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)

	_show_home()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _panel.visible:
		_turn_off()
		get_viewport().set_input_as_handled()


## Leaving the PC sounds like switching it off.
func _turn_off() -> void:
	_play_sfx("PCOff")
	queue_free()


func _process(_delta: float) -> void:
	_wallet.text = "%d Kitcoins" % Global.kitcoins
	_refresh_food_bag()
	_refresh_litter_mats()
	_refresh_cat_wash()


## ---------------------------------------------------------------------------
## Screens
## ---------------------------------------------------------------------------

func _show_screen(title: String, screen: Control, show_home_button: bool) -> void:
	for child in _content.get_children():
		child.queue_free()
	_title.text = title
	_home_button.visible = show_home_button
	_status.text = ""
	_content.add_child(screen)


func _show_home() -> void:
	var apps := HBoxContainer.new()
	apps.alignment = BoxContainer.ALIGNMENT_CENTER
	apps.add_theme_constant_override("separation", 48)
	apps.add_child(_app_button("Account", "Log in to save your progress\nand get your friend code", _show_account))
	apps.add_child(_app_button("Online Store", "Letter designs, supplies\nand furniture for Crispy", _show_store))
	_show_screen("Desktop", apps, false)


func _app_button(label: String, blurb: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = "%s\n\n%s" % [label, blurb]
	button.custom_minimum_size = Vector2(320, 220)
	button.add_theme_font_size_override("font_size", 22)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(_play_click)
	button.pressed.connect(action)
	return button


## The login panel is its own overlay; the PC hides while it is up.
func _show_account() -> void:
	var account := AccountPanel.new()
	account.layer = layer + 1
	account.on_click = _play_click
	account.on_close = func():
		account.queue_free()
		_panel.visible = true
	_panel.visible = false
	add_child(account)


func _show_store() -> void:
	var tabs := TabContainer.new()
	tabs.add_theme_font_size_override("font_size", 20)
	tabs.tab_clicked.connect(func(_tab): _play_click())
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var patterns := ScrollContainer.new()
	patterns.name = "Mail Patterns"
	patterns.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_patterns_grid = GridContainer.new()
	_patterns_grid.columns = 3
	_patterns_grid.add_theme_constant_override("h_separation", 20)
	_patterns_grid.add_theme_constant_override("v_separation", 20)
	_patterns_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	patterns.add_child(_patterns_grid)
	tabs.add_child(patterns)

	var supplies := ScrollContainer.new()
	supplies.name = "Supplies"
	supplies.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 16)
	list.add_child(_food_bag_card())
	list.add_child(_litter_mat_card())
	supplies.add_child(list)
	tabs.add_child(supplies)

	var furniture := ScrollContainer.new()
	furniture.name = "Furniture"
	furniture.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var pieces := VBoxContainer.new()
	pieces.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pieces.add_theme_constant_override("separation", 16)
	pieces.add_child(_cat_wash_card())
	furniture.add_child(pieces)
	tabs.add_child(furniture)

	_show_screen("Online Store", tabs, true)
	_fill_patterns()
	_refresh_feat_patterns()
	_refresh_food_bag()
	_refresh_litter_mats()
	_refresh_cat_wash()


## ---------------------------------------------------------------------------
## Store: mail patterns
## ---------------------------------------------------------------------------

## Fetches the player's progress in our other games, then redraws the designs
## in case one just unlocked (e.g. they beat Jelly Fight! 1-3 since launch).
func _refresh_feat_patterns() -> void:
	if not Account.is_logged_in():
		return
	await Account.refresh_game_progress()
	if is_instance_valid(_patterns_grid) and _patterns_grid.is_inside_tree():
		_fill_patterns()


func _fill_patterns() -> void:
	for child in _patterns_grid.get_children():
		child.queue_free()
	for id in Global.MAIL_PATTERNS:
		if Global.mail_pattern_available(id):
			_patterns_grid.add_child(_pattern_card(id))


func _pattern_card(id: String) -> Control:
	var info: Dictionary = Global.MAIL_PATTERNS[id]
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 6)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var preview := TextureRect.new()
	preview.texture = Global.mail_pattern_texture(id)
	preview.custom_minimum_size = Vector2(272, 153)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card.add_child(preview)

	var name_label := Label.new()
	var min_tier := Global.mail_pattern_min_tier(id)
	name_label.text = str(info.name)
	if min_tier > 0:
		name_label.text += " (%s+ supporters)" % Account.tier_name(min_tier)
		name_label.add_theme_color_override("font_color", Account.tier_color(min_tier))
	name_label.add_theme_font_size_override("font_size", 18)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(name_label)

	var price := Global.mail_pattern_price(id)
	var button: Button
	if Global.mail_pattern == id:
		button = _button("In use", 16, Callable())
		button.disabled = true
	elif Global.owns_mail_pattern(id):
		button = _button("Use", 16, _use_pattern.bind(id))
	elif Account.supporter_tier < min_tier:
		button = _button("For %s supporters" % Account.tier_name(min_tier), 16, Callable())
		button.disabled = true
	elif not Global.can_get_mail_pattern(id):
		button = _button(Global.mail_pattern_feat_hint(id), 16, Callable())
		button.disabled = true
	elif price == 0:
		button = _button("Claim - free", 16, _buy_pattern.bind(id))
	else:
		button = _button("Buy - %d Kitcoins" % price, 16, _buy_pattern.bind(id))
	card.add_child(button)
	return card


func _buy_pattern(id: String) -> void:
	var info: Dictionary = Global.MAIL_PATTERNS[id]
	var price := Global.mail_pattern_price(id)
	if Global.kitcoins < price:
		_say("You need %d more Kitcoins for %s." % [price - Global.kitcoins, info.name], COLOR_ERROR)
		return
	if Global.buy_mail_pattern(id):
		Global.set_mail_pattern(id)
		_say("%s is yours! Your letters will use it." % info.name, COLOR_OK)
	_fill_patterns()


func _use_pattern(id: String) -> void:
	Global.set_mail_pattern(id)
	_say("Your letters will use %s." % Global.MAIL_PATTERNS[id].name, COLOR_OK)
	_fill_patterns()


## ---------------------------------------------------------------------------
## Store: supplies and furniture
## ---------------------------------------------------------------------------

## One row of the Supplies or Furniture tab: icon, name, description, a status line (which
## the card's refresh function fills in) and a Buy button. Returns
## [card, status label, button].
func _supply_card(icon_path: String, title_text: String, blurb_text: String,
		price: int, action: Callable) -> Array:
	var card := HBoxContainer.new()
	card.add_theme_constant_override("separation", 20)

	var icon := TextureRect.new()
	icon.texture = Global.trimmed_texture(icon_path)
	icon.custom_minimum_size = Vector2(96, 96)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card.add_child(icon)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(text)
	var title := Label.new()
	title.text = title_text
	title.add_theme_font_size_override("font_size", 24)
	text.add_child(title)
	var blurb := Label.new()
	blurb.text = blurb_text
	blurb.add_theme_font_size_override("font_size", 16)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(blurb)
	var status := Label.new()
	status.add_theme_font_size_override("font_size", 16)
	text.add_child(status)

	var button := _button("Buy - %d Kitcoins" % price, 18, action)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.add_child(button)
	return [card, status, button]


func _food_bag_card() -> Control:
	var parts := _supply_card(FOOD_BAG_ICON, "Food Bag",
		("While it stands in the hallway, Crispy feeds himself: his Hunger won't "
		+ "drop below %d. Lasts 7 days once placed. Putting it back in your "
		+ "inventory pauses it.") % int(Global.FOOD_BAG_MIN_HUNGER),
		Global.FOOD_BAG_PRICE, _buy_food_bag)
	_food_status = parts[1]
	return parts[0]


func _litter_mat_card() -> Control:
	var parts := _supply_card(LITTER_MAT_ICON, "Litter Bag",
		("A bag of %d litter mats to place in the hallway. They catch Crispy's "
		+ "accidents so you don't have to wipe up puddles. Each mat lasts "
		+ "%d accidents.")
		% [Global.LITTER_BAG_MATS, Global.LITTER_MAT_USES],
		Global.LITTER_MAT_PRICE, _buy_litter_mat)
	_mat_status = parts[1]
	return parts[0]


func _cat_wash_card() -> Control:
	var parts := _supply_card(CAT_WASH_ICON, "Cat Wash",
		("Place it in the hallway and Crispy will wash himself in it whenever "
		+ "his Hygiene runs out. Slower than giving him a shower yourself."),
		Global.CAT_WASH_PRICE, _buy_cat_wash)
	_wash_status = parts[1]
	_wash_button = parts[2]
	return parts[0]


## Whether a store label is still on screen: they are freed along with the store
## screen when another screen is shown.
func _is_showing(label) -> bool:
	return is_instance_valid(label) and not label.is_queued_for_deletion()


func _set_status(label: Label, placed_text: String, stored: int) -> void:
	var parts: Array[String] = []
	if not placed_text.is_empty():
		parts.append(placed_text)
	if stored > 0:
		parts.append("%d in your inventory." % stored)
	label.text = " ".join(parts) if not parts.is_empty() else "You have none."
	label.add_theme_color_override("font_color", COLOR_HINT if placed_text.is_empty() else COLOR_OK)


func _refresh_food_bag() -> void:
	if not _is_showing(_food_status):
		return
	_set_status(_food_status,
		"In the hallway: %s left." % Global.format_time_left(Global.food_bag_seconds_left())
			if Global.food_bag_active() else "",
		Global.stored_hub_items("food_bag").size())


func _refresh_litter_mats() -> void:
	if not _is_showing(_mat_status):
		return
	var placed: int = Global.placed_hub_items("litter_mat").size()
	_set_status(_mat_status, "%d in the hallway." % placed if placed > 0 else "",
		Global.stored_hub_items("litter_mat").size())


func _refresh_cat_wash() -> void:
	if not _is_showing(_wash_status):
		return
	_set_status(_wash_status,
		"" if Global.placed_hub_items("cat_wash").is_empty() else "In the hallway.",
		Global.stored_hub_items("cat_wash").size())
	if not Global.owned_hub_items("cat_wash").is_empty():
		_wash_button.text = "Owned"
		_wash_button.disabled = true


## Says how many Kitcoins are missing and returns false if it costs too much.
func _can_afford(price: int, item_name: String) -> bool:
	if Global.kitcoins >= price:
		return true
	_say("You need %d more Kitcoins for a %s." % [price - Global.kitcoins, item_name], COLOR_ERROR)
	return false


func _buy_litter_mat() -> void:
	if _can_afford(Global.LITTER_MAT_PRICE, "Litter Bag") and Global.buy_litter_mat():
		_say("%d litter mats added to your inventory. Place them in the hallway from the Workshop door."
			% Global.LITTER_BAG_MATS, COLOR_OK)


func _buy_food_bag() -> void:
	if _can_afford(Global.FOOD_BAG_PRICE, "Food Bag") and Global.buy_food_bag():
		_say("Food Bag added to your inventory. " + BUILD_HINT, COLOR_OK)


func _buy_cat_wash() -> void:
	if _can_afford(Global.CAT_WASH_PRICE, "Cat Wash") and Global.buy_cat_wash():
		_say("The Cat Wash is yours! " + BUILD_HINT, COLOR_OK)


## ---------------------------------------------------------------------------
## Helpers
## ---------------------------------------------------------------------------

func _button(text: String, font_size: int, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", font_size)
	button.pressed.connect(_play_click)
	if action.is_valid():
		button.pressed.connect(action)
	return button


func _play_click() -> void:
	_play_sfx("Click")


## The sounds live in the office scene (Office/SFX), so they keep playing after
## the PC closes.
func _play_sfx(sound: String) -> void:
	var player := get_parent().get_node_or_null("SFX/" + sound) as AudioStreamPlayer
	if player != null:
		player.play()


func _say(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)
