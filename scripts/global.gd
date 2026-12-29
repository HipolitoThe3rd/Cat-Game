## Global variables
extends Node

# Browsers ignore cursor images larger than 128x128, so web builds use the
# small smcursor_* set. Detected from the export so it can't be left wrong.
var web_version: bool = OS.has_feature("web")

var cursor_default = load("res://sprites/cursors/cursor_default.png")
var cursor_pet = load("res://sprites/cursors/cursor_pet.png")
var cursor_shift = load("res://sprites/cursors/cursor_shift.png")
var cursor_shower = load("res://sprites/cursors/cursor_shower-head.png")
var cursor_shower_pour = load("res://sprites/cursors/cursor_shower-head_pressed.png")
var cursor_scooper = load("res://sprites/cursors/cursor_scooper.png")
var cursor_scooper_pressed = load("res://sprites/cursors/cursor_scooper_pressed.png")
var cursor_laser = load("res://sprites/cursors/cursor_laser.png")
var cursor_laser_pressed = load("res://sprites/cursors/cursor_laser_pressed.png")
var cursor_secret = load("res://sprites/cursors/cursor_secret.png")
var cursor_wipe = load("res://sprites/cursors/cursor_wipe.png")

# small cursors for web version
var smcursor_default = load("res://sprites/cursors/smcursor_default.png")
var smcursor_pet = load("res://sprites/cursors/smcursor_pet.png")
var smcursor_shift = load("res://sprites/cursors/smcursor_shift.png")
var smcursor_shower = load("res://sprites/cursors/smcursor_shower-head.png")
var smcursor_shower_pour = load("res://sprites/cursors/smcursor_shower-head_pressed.png")
var smcursor_scooper = load("res://sprites/cursors/smcursor_scooper.png")
var smcursor_scooper_pressed = load("res://sprites/cursors/smcursor_scooper_pressed.png")
var smcursor_laser = load("res://sprites/cursors/smcursor_laser.png")
var smcursor_laser_pressed = load("res://sprites/cursors/smcursor_laser_pressed.png")
var smcursor_secret = load("res://sprites/cursors/smcursor_secret.png")
var smcursor_wipe = load("res://sprites/cursors/smcursor_wipe.png")


# Tracks the cursor path
var cursor_path: Resource = null

# Touchscreens never draw a mouse cursor, so while a finger is down these are
# drawn as a sprite under it instead. Points are fractions of the image size:
#   grip - the spot on the handle the finger "holds", so the business end of
#          the tool pokes out above the fingertip rather than hiding under it
#   tip  - where the tool actually acts (the spray, the scoop, the laser dot);
#          rooms aim their hitboxes here on touchscreens via pointer_position()
const TOUCH_TOOLS := {
	"shower": {"grip": Vector2(0.78, 0.80), "tip": Vector2(0.20, 0.34)},
	"scooper": {"grip": Vector2(0.74, 0.80), "tip": Vector2(0.28, 0.22)},
	"laser": {"grip": Vector2(0.74, 0.80), "tip": Vector2(0.06, 0.05)},
}
@onready var touch_cursors := {
	cursor_shower_pour: "shower", smcursor_shower_pour: "shower",
	cursor_scooper_pressed: "scooper", smcursor_scooper_pressed: "scooper",
	cursor_laser_pressed: "laser", smcursor_laser_pressed: "laser",
}
# Used for sizing, since the hit point has to be known even on the frame a
# finger lands, before the room has swapped to the pressed cursor.
@onready var _touch_tool_textures := {
	"shower": smcursor_shower_pour,
	"scooper": smcursor_scooper_pressed,
	"laser": smcursor_laser_pressed,
}
# The full-size cursors range up to 1280px, so every touch cursor is drawn at
# this size (in game pixels, longest side) regardless of which one is active.
const TOUCH_CURSOR_SIZE := 128.0
var _touch_cursor: Sprite2D
var _touches := {} # finger index -> screen position
# While a finger or pen is in use the system mouse cursor is hidden, so it does
# not sit next to the tool sprite drawn above (on a 2-in-1 both used to show).
# A real mouse moving again brings it back; emulated or leftover mouse events
# that trail just behind a touch are ignored.
const TOUCH_MOUSE_GRACE_MS := 500
var _touch_mode := false
var _last_touch_ms := -TOUCH_MOUSE_GRACE_MS

# Cat mood system globals
var mood = 50 # how happy the cat is, 0 to 100: the average of the six needs below (see update_mood())

# Cat mood contributors
var hunger = 30 # 0 to 100, affects mood and behavior, default 30
var energy = 80 # 0 to 100, decreases with activity, default 80
var cleanliness = 95 # 0 to 100, decreases over time, affects mood, default 95
var entertainment = 50 # 0 to 100, boredom level; too low means bored, default 50
var affection = 40 # 0 to 100, needs player interaction to increase, default 40
var bladder = 100 # 0 to 100, decreases over time/activity; at 0 cat soils itself and resets to 100, default 100

# Misc variables
var poop_in_litterbox = 0 # how much poop is in the litterbox; default 0

# Accidents ------------------------------------------------------------------
# Every accident leaves a puddle in the hallway that has to be wiped up, unless
# a litter mat has been placed: the mat catches it instead, turning yellow after
# the first use and being thrown away after the second.
const ACCIDENT_CLEANLINESS_COST := 30.0
const LITTER_MAT_PRICE := 30 # for a whole Litter Bag
const LITTER_BAG_MATS := 5 # mats in one Litter Bag from the store
const LITTER_MAT_USES := 2
const HUB_SECTION := "HallwayStart" # where puddles go if the cat was elsewhere
const PUDDLE_MIN_X := 110.0 # section-local x range, clear of the swipe edges
const PUDDLE_MAX_X := 1042.0
const PUDDLE_MIN_Y := 560.0 # on the hallway floor, in front of the wall line
const PUDDLE_MAX_Y := 610.0
const PUDDLE_VARIANTS := 4
const PUDDLE_SIZE := Vector2(125, 44) # on screen, around its x, y
# A puddle this close to another one counts as the same spot and is dropped, so
# puddles can never pile up without limit (at most ~11 fit across a section).
const PUDDLE_SAME_SPOT_X := 90.0
const PUDDLE_SAME_SPOT_Y := 40.0
var pee_puddles: Array = [] # {id, section, x, y, variant, flip}
var _next_puddle_id := 1
## Fires after every accident. puddle is the new puddle, or empty if a litter
## mat caught it; mat_id is then that mat's hub item id (else 0).
signal accident_happened(puddle: Dictionary, mat_id: int)

# Hallway items (Build Mode) ---------------------------------------------------
# Everything that can stand in the hallway: the doors, and what the player buys.
# An item only does its job while it is placed; otherwise it waits in the
# player's inventory. How each one looks in the hallway is in hub_decor.gd.
#   door       - this item is a door in hub.tscn, at this path. Everyone owns it.
#   fixed      - can be moved but never put away
#   max_owned  - the store won't sell more than this many
#   max_placed - how many can be out at once (no limit if missing)
#   size       - how much of the hallway it visibly covers, for all but doors.
#                Puddles and these items are kept off each other.
const HUB_ITEMS := {
	"door_kitchen": {"name": "Kitchen Door", "door": "HallwayStart/Doors/Door1",
		"icon": "res://sprites/mood_and_room_icons/hunger.png"},
	"door_bath": {"name": "Bath Door", "door": "HallwayStart/Doors/Door2",
		"icon": "res://sprites/mood_and_room_icons/hygiene.png"},
	"door_litter": {"name": "Litter Room Door", "door": "HallwayStart/Doors/Door3",
		"icon": "res://sprites/mood_and_room_icons/bladder.png"},
	"door_bedroom": {"name": "Bedroom Door", "door": "HallwayStart/Doors/Door4",
		"icon": "res://sprites/mood_and_room_icons/energy.png"},
	"door_playroom": {"name": "Playroom Door", "door": "HallwayStart/Doors/Door5",
		"icon": "res://sprites/mood_and_room_icons/fun.png"},
	"door_office": {"name": "Office Door", "door": "HallwayLeft1/Doors/DoorOffice", "fixed": true,
		"icon": "res://sprites/office/office_icon.png"},
	"door_workshop": {"name": "Workshop Door", "door": "HallwayLeft1/Doors/DoorWorkshop", "fixed": true,
		"icon": "res://sprites/mood_and_room_icons/build_mode.png"},
	"door_options": {"name": "Options Door", "door": "HallwayLeft1/Doors/DoorOptions", "fixed": true,
		"icon": "res://sprites/mood_and_room_icons/settings.png"},
	"cat_wash": {"name": "Cat Wash", "max_owned": 1, "size": Vector2(196, 194),
		"icon": "res://sprites/mood_and_room_icons/cat_wash.png"},
	"food_bag": {"name": "Food Bag", "max_placed": 1, "size": Vector2(110, 118),
		"icon": "res://sprites/mood_and_room_icons/food_bag.png"},
	"litter_mat": {"name": "Litter Mat", "size": Vector2(202, 60),
		"icon": "res://sprites/hub_props/litter_mat.png"},
}
# Every item the player owns, one Dictionary each: {id, item, placed} plus
#   section, x, y - where it stands: its bottom center, within that section.
#                   Doors have none until moved, and stay where hub.tscn has them.
#   uses          - litter_mat: accidents it has caught
#   until_unix    - food_bag, while placed: when it runs out
#   seconds_left  - food_bag, while in the inventory: its time is on hold
var hub_items: Array = []
var _next_hub_item_id := 1
## An item was bought, placed, moved, put away or used up.
signal hub_items_changed

# Crispy washes himself in the Cat Wash once his cleanliness hits 0. It is much
# slower than the shower (WASH_AMOUNT_PER_TICK in cat_bath.gd: 1 per second).
const CAT_WASH_PRICE := 500
const CAT_WASH_PER_SECOND := 0.4
var cat_washing := false # he is in (or on his way to) the Cat Wash

# Playroom laser maze; dynamic difficulty adjustment nudges this up on every
# win and back down every time the player has to hit Reset. 0 is gentlest.
var playroom_difficulty: float = 0.15

# game's currency. can be used to buy clothes, skins, furniture, toys, etc.
# a paycheck with Kitcoins is earned every week.
var kitcoins: int = 0
const CHEAT_KITCOINS := 999999

# Office PC store -------------------------------------------------------------
# Food bag: while one stands in the hallway, Crispy feeds himself and hunger
# never drops below FOOD_BAG_MIN_HUNGER. It lasts FOOD_BAG_SECONDS of real time
# in the hallway; putting it back in the inventory stops the clock.
const FOOD_BAG_PRICE := 40
const FOOD_BAG_SECONDS := 7 * 24 * 3600.0
const FOOD_BAG_MIN_HUNGER := 75.0

# Letter designs, from res://backgrounds/Mail/mbg_<id>.jpg. Price 0 (and no
# min_tier) means every player has it from the start. min_tier designs are for
# supporters of that tier or higher (see Account.Tier); they claim them for
# the price, and keep them if they stop backing. A design whose image is not
# there yet is left out of the store, so the tier ones appear once drawn.
# "requires" names a feat from MAIL_PATTERN_FEATS (e.g. a fight beaten in one of
# our other games): the design can be claimed once it is done, and is kept after.
# Phones cannot see our other games' saves, so on Android and iOS a design with
# a "mobile_price" is sold for that many Kitcoins instead, unless the player's
# account already shows the feat (then it is free there too).
# Keep the ids in step with MAIL_PATTERNS in mail-api.mjs on the website.
const MAIL_PATTERN_PATH := "res://backgrounds/Mail/mbg_%s.jpg"
const MAIL_PATTERNS := {
	"default": {"name": "Classic", "price": 0},
	"inverse": {"name": "Classic Inverse", "price": 0},
	"crispy": {"name": "Crispy", "price": 0},
	"crispy_inv": {"name": "Crispy Inverse", "price": 0},
	"blue": {"name": "Blue", "price": 75},
	"green": {"name": "Green", "price": 75},
	"red": {"name": "Red", "price": 75},
	"mintyocean": {"name": "Minty Ocean", "price": 120},
	"strawberry": {"name": "Strawberry", "price": 120},
	"stargrazer": {"name": "Stargrazer", "price": 0, "requires": "jelly_fight_1_3", "mobile_price": 120},
	"bronze_guppy": {"name": "Bronze Guppy", "price": 0, "min_tier": 1},
	"silver_bass": {"name": "Silver Bass", "price": 0, "min_tier": 2},
	"golden_shark": {"name": "Golden Shark", "price": 0, "min_tier": 3},
	"platinum_ray": {"name": "Platinum Ray", "price": 0, "min_tier": 4},
}
# Feats a design can require. Jelly Fight! keeps its save at
# user://progress.json, which on desktop is <data dir>/Godot/app_userdata/
# Jelly Fight!/progress.json; a fight counts as beaten once fight_score has a
# score above 0 for its index (stage * 100 + fight, so 1-3 is "103"). Logged-in
# players also get the fights Jelly Fight! reported to their SFS account
# (Account.has_beaten_fight), which is how web and mobile builds unlock these.
const JELLY_FIGHT_SAVE_DIR := "Godot/app_userdata/Jelly Fight!"
const MAIL_PATTERN_FEATS := {
	"jelly_fight_1_3": {"hint": "Beat Fight 1-3 in Jelly Fight!", "jelly_fight": 103},
}
# MAIL_PATTERN_FEATS keys -> the game id the account API knows them by.
const FEAT_GAMES := {
	"jelly_fight": "jelly-fight",
}
var owned_mail_patterns: Array = [] # bought ones only; free ones are implied
var mail_pattern := "default" # the design the player has chosen

# Mail / paycheck system ------------------------------------------------------
# Crispy's anonymous owner pays out once per real-world Friday (local time):
# base pay plus a bonus scaled by the cat's average mood since the last payday.
const PAYDAY_WEEKDAY := 5 # Time.WEEKDAY_FRIDAY
const PAYCHECK_BASE_PAY := 50
const PAYCHECK_MAX_BONUS := 50 # paid in full at an average mood of 100
# The mysterious owner signs every letter they send the same way.
const OWNER_SENDER := "???"
const PAYCHECK_SENDER := OWNER_SENDER
const MAIL_RECIPIENT := "Crispy's Caretaker"

# Oldest letters are dropped past this so the save file stays small.
const MAX_MAIL := 50

enum mail_kinds { LETTER, PAYCHECK, PLAYER }

# Each letter is a Dictionary built by receive_mail(); oldest first.
var mail: Array = []
var _next_mail_id := 1

# Start (unix, UTC) of the last payday that has been paid out. 0 means the
# mail system has not been set up yet for this save.
var last_payday_unix := 0.0

# Time-weighted running average of mood since the last payday. Covers both
# time spent playing and (via _apply_offline_decay) time spent away.
var mood_seconds := 0.0
var mood_weighted_sum := 0.0

# Rooms (a hub badge, say) can listen for this to react to new mail.
signal mail_received(letter: Dictionary)

# Crispy only brings mail to you himself when he is in a good mood. Otherwise
# it waits in the office mailbox until you go and get it.
const MAIL_DELIVERY_MIN_MOOD := 75

# Set by the office mailbox so the inbox skips Crispy's delivery and returns
# to the office. Not saved.
var inbox_via_mailbox := false

# Which hallway section the hub was showing, so coming back out of a room
# lands you in front of the same doors. Not saved.
var hub_section := "HallwayStart"
# Where Crispy is in the hallway. He follows you between sections unless his
# mood is CAT_FOLLOW_MAX_GRUMPY_MOOD or lower, when he stays where he is. Not saved.
const CAT_FOLLOW_MAX_GRUMPY_MOOD := 25
var hub_cat_section := "HallwayStart"

# Which skin the Cat has active, which affects his coloring
# CRISPY is the default skin
enum skins { CRISPY, COLTRANE }
var skin = skins.CRISPY

# Each skin is a folder of sprites sharing a filename prefix, e.g.
# crispy_walk_0.png <-> Coltrane_walk_0.png. Scenes are authored with Crispy's
# sprites and swapped to the active skin as their nodes enter the tree.
const SKIN_FOLDERS := {
	skins.CRISPY: "res://sprites/skins/Crispy/",
	skins.COLTRANE: "res://sprites/skins/Coltrane/",
}
const SKIN_PREFIXES := {
	skins.CRISPY: "crispy",
	skins.COLTRANE: "Coltrane",
}
# Window/taskbar icon per skin in downloaded builds; skins not listed use the
# default. These .ico files are not imported resources, so export_presets.cfg
# includes "*.ico" on the desktop presets to ship them.
const DEFAULT_WINDOW_ICON := "res://sprites/cat_icon.ico"
const SKIN_WINDOW_ICONS := {
	skins.COLTRANE: "res://sprites/skins/Coltrane/Coltrane_icon.ico",
}
var _window_icon_shown := ""
var _icon_cache := {}

# Save system ---------------------------------------------------------------
# The save for playing without an account. A logged-in player gets a separate
# save (see account_save_path()) that Account keeps in sync with the cloud, so
# logging out brings the device's own save back untouched.
const SAVE_PATH := "user://catgame_save.cfg"
const SAVE_VERSION := 1

# Written by account.gd; read here at startup to pick the right save before
# Account itself is ready.
const ACCOUNT_FILE := "user://account.cfg"

# Whichever save is in use right now.
var save_path := SAVE_PATH

# Fires after every successful save, so Account can upload it.
signal game_saved(cfg: ConfigFile)

# How often the game quietly writes to disk, in seconds.
const AUTOSAVE_INTERVAL := 10.0

# Absences shorter than this are ignored, so refreshing the page is free.
const MIN_OFFLINE_SECONDS := 60.0

# Offline decay is far gentler than the in-game tick in cat_hub.gd, which drains
# hunger at 0.3/second. At that rate one night away would zero out every stat.
# These are per REAL hour, starting from the cat's stats when you left.
const OFFLINE_HUNGER_PER_HOUR := 8.0         # starving after ~12h away
const OFFLINE_CLEANLINESS_PER_HOUR := 4.0    # grubby after about a day
const OFFLINE_ENTERTAINMENT_PER_HOUR := 5.0  # bored after ~20h
const OFFLINE_AFFECTION_PER_HOUR := 3.0      # misses you
const OFFLINE_BLADDER_PER_HOUR := 6.0
const OFFLINE_ENERGY_PER_HOUR := 10.0        # goes UP: the cat naps while away

const OFFLINE_MAX_ACCIDENTS := 2

# Every absence longer than this is treated identically. Two days away should
# not be meaningfully worse than two weeks away.
const MAX_OFFLINE_HOURS := 48.0

# False when the browser denies us persistent storage. The game still plays, it
# just will not remember anything between sessions.
var save_available := true

# Filled in by load_game(); read it to show a "while you were away" popup.
# Empty for a new save or a short absence.
var offline_summary := {}

var _autosave_countdown := AUTOSAVE_INTERVAL


func _ready() -> void:
	# Private browsing, or a browser with IndexedDB blocked, means user:// writes
	# silently evaporate. Detect it once so we can warn instead of pretending.
	save_available = OS.is_userfs_persistent()
	if not save_available:
		push_warning("Cat Game: persistent storage unavailable; progress will not be saved.")
	save_path = _startup_save_path()
	_ensure_doors()
	load_game()
	update_mood() # a brand new save never reaches apply_save()
	_start_mail_if_new()
	check_payday()
	_update_window_icon()

	# Reskin every cat sprite as it is spawned, in whatever room it lives in.
	get_tree().node_added.connect(_apply_skin_to_node)
	# Console is autoloaded after us, so wait for it before registering.
	_register_skin_commands.call_deferred()

	# Top-most layer so the cursor is never hidden behind a room's UI.
	var layer := CanvasLayer.new()
	layer.layer = 128
	add_child(layer)
	_touch_cursor = Sprite2D.new()
	_touch_cursor.centered = false # offset is set per cursor from its grip point
	_touch_cursor.visible = false
	layer.add_child(_touch_cursor)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		_note_touch()
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		_note_touch()
	elif event is InputEventMouseMotion and _touch_mode \
			and event.device != InputEvent.DEVICE_ID_EMULATION \
			and _touches.is_empty() \
			and Time.get_ticks_msec() - _last_touch_ms > TOUCH_MOUSE_GRACE_MS:
		_touch_mode = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _note_touch() -> void:
	_last_touch_ms = Time.get_ticks_msec()
	if not _touch_mode:
		_touch_mode = true
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _process(delta: float) -> void:
	_update_touch_cursor()
	_remove_empty_food_bags()
	if food_bag_active():
		hunger = maxf(hunger, FOOD_BAG_MIN_HUNGER)
	update_mood()
	_track_mood(mood, delta)

	# Autosave on a timer rather than only on quit. A browser tab can be closed
	# without ever delivering a close notification, so the timer is the real
	# safety net and the _notification() handler below is a bonus.
	_autosave_countdown -= delta
	if _autosave_countdown <= 0.0:
		_autosave_countdown = AUTOSAVE_INTERVAL
		# Piggybacks on the autosave timer so a paycheck still arrives if the
		# game is left open past midnight into Friday.
		check_payday()
		save_game()


func _notification(what: int) -> void:
	# Desktop window close, plus Android back/home. Best effort only.
	if what == NOTIFICATION_WM_CLOSE_REQUEST \
			or what == NOTIFICATION_WM_GO_BACK_REQUEST \
			or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()


# only sets cursor to new_cursor if the current cursor does not already match it
# this is to prevent a glitch in the web version where the cursor rapidly switches
# back and forth between the OS default and the custom cursor when it processes
# every frame
func set_cursor(new_cursor:Resource) -> void:
	if cursor_path != new_cursor:
		Input.set_custom_mouse_cursor(new_cursor)
		cursor_path = new_cursor


func _update_touch_cursor() -> void:
	if _touches.is_empty() or not cursor_path in touch_cursors:
		_touch_cursor.visible = false
		return
	_touch_cursor.texture = cursor_path
	var size: Vector2 = cursor_path.get_size()
	_touch_cursor.offset = -size * TOUCH_TOOLS[touch_cursors[cursor_path]].grip
	_touch_cursor.scale = Vector2.ONE * (TOUCH_CURSOR_SIZE / maxf(size.x, size.y))
	_touch_cursor.position = _touch_position()
	_touch_cursor.visible = true


# Follows the first finger that went down.
func _touch_position() -> Vector2:
	return _touches[_touches.keys()[0]]


## Where a room should aim the tool's hitbox. With a mouse that is the mouse
## position, as before. On a touchscreen it is the tool's tip as drawn above the
## finger, minus hitbox_offset (the hitbox Area2D's offset from the node being
## positioned) so the Area2D itself lands on the tip.
func pointer_position(tool: String, hitbox_offset := Vector2.ZERO) -> Vector2:
	var viewport := get_viewport()
	if _touches.is_empty():
		return viewport.get_mouse_position()
	var size: Vector2 = _touch_tool_textures[tool].get_size()
	size *= TOUCH_CURSOR_SIZE / maxf(size.x, size.y)
	var t: Dictionary = TOUCH_TOOLS[tool]
	return _touch_position() + (t.tip - t.grip) * size - hitbox_offset


## Mood is simply how well Crispy's needs are met on average, so it rises the
## moment you look after him and falls as his needs run down.
func update_mood() -> void:
	mood = clampf((hunger + energy + cleanliness + entertainment + affection + bladder) / 6.0, 0.0, 100.0)


func feed_cat(hunger_amount:int = 30) -> void:
	Global.hunger = min(100, Global.hunger + hunger_amount)


## ---------------------------------------------------------------------------
## Store
## ---------------------------------------------------------------------------

## Takes Kitcoins if the player has enough. Returns whether it did.
func spend_kitcoins(amount: int) -> bool:
	if amount < 0 or kitcoins < amount:
		return false
	kitcoins -= amount
	return true


## When the food bag in the hallway runs out (unix time), or 0 if none is out.
func food_bag_until() -> float:
	var until := 0.0
	for bag in placed_hub_items("food_bag"):
		until = maxf(until, float(bag.get("until_unix", 0.0)))
	return until


func food_bag_active() -> bool:
	return Time.get_unix_time_from_system() < food_bag_until()


func food_bag_seconds_left() -> float:
	return maxf(0.0, food_bag_until() - Time.get_unix_time_from_system())


func _remove_empty_food_bags() -> void:
	var now := Time.get_unix_time_from_system()
	for bag in placed_hub_items("food_bag"):
		if float(bag.get("until_unix", 0.0)) <= now:
			hub_items.erase(bag)
			hub_items_changed.emit()


## Buys a food bag. It goes to the inventory and starts working once placed.
## Returns whether it worked.
func buy_food_bag() -> bool:
	if not spend_kitcoins(FOOD_BAG_PRICE):
		return false
	_add_hub_item("food_bag", {"seconds_left": FOOD_BAG_SECONDS})
	save_game()
	return true


## Buys a Litter Bag: LITTER_BAG_MATS mats for the inventory, each of which can
## be placed. Returns whether it worked.
func buy_litter_mat() -> bool:
	if not spend_kitcoins(LITTER_MAT_PRICE):
		return false
	for i in LITTER_BAG_MATS:
		_add_hub_item("litter_mat", {"uses": 0})
	save_game()
	return true


## Buys the Cat Wash, for the inventory. Returns whether it worked.
func buy_cat_wash() -> bool:
	if owned_hub_items("cat_wash").size() >= int(HUB_ITEMS.cat_wash.max_owned):
		return false
	if not spend_kitcoins(CAT_WASH_PRICE):
		return false
	_add_hub_item("cat_wash")
	save_game()
	return true


## ---------------------------------------------------------------------------
## Hallway items
## ---------------------------------------------------------------------------

func _add_hub_item(item: String, state := {}) -> Dictionary:
	var entry := {"id": _next_hub_item_id, "item": item, "placed": false}
	entry.merge(state)
	_next_hub_item_id += 1
	hub_items.append(entry)
	hub_items_changed.emit()
	return entry


## Everyone has every door; one missing from the save goes in its usual place.
func _ensure_doors() -> void:
	for item in HUB_ITEMS:
		if HUB_ITEMS[item].has("door") and owned_hub_items(item).is_empty():
			_add_hub_item(item, {}).placed = true


## The item with this id, or an empty dictionary if it is gone.
func hub_item(id: int) -> Dictionary:
	for entry in hub_items:
		if int(entry.id) == id:
			return entry
	return {}


## Items of a kind (or all of them), placed or not.
func owned_hub_items(item := "") -> Array:
	return hub_items.filter(func(e): return item.is_empty() or e.item == item)


func placed_hub_items(item := "") -> Array:
	return hub_items.filter(func(e): return e.placed and (item.is_empty() or e.item == item))


func stored_hub_items(item := "") -> Array:
	return hub_items.filter(func(e): return not e.placed and (item.is_empty() or e.item == item))


## Whether one more of this kind may be put in the hallway.
func can_place_hub_item(item: String) -> bool:
	var limit := int(HUB_ITEMS[item].get("max_placed", 0))
	return limit == 0 or placed_hub_items(item).size() < limit


## Puts an item from the inventory in the hallway, or moves one already there.
## x, y is its bottom center within the section. Returns whether it worked.
func place_hub_item(id: int, section: String, x: float, y: float) -> bool:
	var entry := hub_item(id)
	if entry.is_empty() or (not entry.placed and not can_place_hub_item(entry.item)):
		return false
	if not entry.placed and entry.item == "food_bag":
		entry["until_unix"] = Time.get_unix_time_from_system() \
			+ float(entry.get("seconds_left", FOOD_BAG_SECONDS))
		entry.erase("seconds_left")
	entry["placed"] = true
	entry["section"] = section
	entry["x"] = x
	entry["y"] = y
	hub_items_changed.emit()
	save_game()
	return true


## Whether an item in the hallway can be put back in the inventory.
func can_store_hub_item(id: int) -> bool:
	var entry := hub_item(id)
	return not entry.is_empty() and entry.placed \
		and not HUB_ITEMS[entry.item].get("fixed", false) \
		and not (entry.item == "cat_wash" and cat_washing)


## Takes an item out of the hallway, back into the inventory. Returns whether
## it worked.
func store_hub_item(id: int) -> bool:
	if not can_store_hub_item(id):
		return false
	var entry := hub_item(id)
	if entry.item == "food_bag":
		entry["seconds_left"] = maxf(0.0,
			float(entry.get("until_unix", 0.0)) - Time.get_unix_time_from_system())
		entry.erase("until_unix")
	entry["placed"] = false
	for key in ["section", "x", "y"]:
		entry.erase(key)
	hub_items_changed.emit()
	save_game()
	return true


## The placed mat that catches an accident at spot: the closest one in that
## section if there is one, otherwise any. Empty if no mat is down.
func _mat_for_accident(spot: Dictionary) -> Dictionary:
	var best := {}
	var best_distance := INF
	for mat in placed_hub_items("litter_mat"):
		var distance := absf(float(mat.get("x", 0.0)) - float(spot.get("x", 0.0)))
		if mat.get("section", "") != spot.get("section", ""):
			distance += 100000.0
		if distance < best_distance:
			best = mat
			best_distance = distance
	return best


## Reads the hallway items out of a save, converting saves from before Build
## Mode, when an open food bag and a litter mat were in the hallway by themselves.
func _load_hub_items(cfg: ConfigFile) -> void:
	hub_items = []
	_next_hub_item_id = maxi(1, int(cfg.get_value("hub", "next_item_id", 1)))
	var saved = cfg.get_value("hub", "items") if cfg.has_section_key("hub", "items") else null
	if saved is Array:
		for entry in saved:
			if entry is Dictionary and entry.has("id") and entry.get("item") in HUB_ITEMS:
				entry["placed"] = bool(entry.get("placed", false))
				hub_items.append(entry)
				_next_hub_item_id = maxi(_next_hub_item_id, int(entry.id) + 1)
	else:
		var mats := maxi(0, int(cfg.get_value("world", "litter_mats", 0)))
		for i in mats:
			_add_hub_item("litter_mat", {"uses": 0})
		if mats > 0:
			var uses := int(cfg.get_value("world", "litter_mat_uses", 0))
			owned_hub_items("litter_mat")[0].merge({"placed": true, "section": HUB_SECTION,
				"x": 930.0, "y": 615.0, "uses": clampi(uses, 0, LITTER_MAT_USES - 1)}, true)
		var until := float(cfg.get_value("store", "food_bag_until_unix", 0.0))
		# Compared with when the game was last played, so that the part of an
		# absence it covered still counts (see _apply_offline_decay()).
		if until > float(cfg.get_value("meta", "last_played_unix", 0.0)):
			_add_hub_item("food_bag", {"until_unix": until}).merge({"placed": true,
				"section": HUB_SECTION, "x": 690.0, "y": 560.0}, true)
	_ensure_doors()
	cat_washing = bool(cfg.get_value("hub", "cat_washing", false)) \
		and not placed_hub_items("cat_wash").is_empty()


## Crispy's bladder ran out. spot is {section, x} for where he was standing in
## the hallway; without one the puddle lands somewhere random. Returns the new
## puddle, or an empty dictionary if a litter mat caught it.
func have_accident(spot: Dictionary = {}) -> Dictionary:
	bladder = 100
	var puddle := {}
	var mat_id := 0
	var mat := _mat_for_accident(spot)
	if not mat.is_empty():
		mat_id = int(mat.id)
		mat["uses"] = int(mat.get("uses", 0)) + 1
		if mat.uses >= LITTER_MAT_USES:
			hub_items.erase(mat)
	else:
		cleanliness = maxf(0.0, cleanliness - ACCIDENT_CLEANLINESS_COST)
		var x := randf_range(PUDDLE_MIN_X, PUDDLE_MAX_X)
		if spot.has("x"):
			x = clampf(float(spot.x), PUDDLE_MIN_X, PUDDLE_MAX_X)
		puddle = {
			"id": _next_puddle_id,
			"section": str(spot.get("section", HUB_SECTION)),
			"x": x,
			"y": randf_range(PUDDLE_MIN_Y, PUDDLE_MAX_Y),
			"variant": randi() % PUDDLE_VARIANTS,
			"flip": randf() < 0.5,
		}
		_move_puddle_off_items(puddle)
		_next_puddle_id += 1
		if not puddle_spot_taken(puddle):
			pee_puddles.append(puddle)
	accident_happened.emit(puddle, mat_id)
	return puddle


## Slides a new puddle sideways to the nearest floor that no item covers.
func _move_puddle_off_items(puddle: Dictionary) -> void:
	var from_x: float = puddle.x
	for step in int((PUDDLE_MAX_X - PUDDLE_MIN_X) / 5.0) + 1:
		for side in [1, -1]:
			var x: float = from_x + side * step * 5.0
			if x >= PUDDLE_MIN_X and x <= PUDDLE_MAX_X \
					and not _item_covers(puddle.section, puddle_rect(Vector2(x, puddle.y))):
				puddle["x"] = x
				return


## Whether a placed item (doors aside) covers any of this part of a section.
func _item_covers(section: String, rect: Rect2) -> bool:
	for entry in placed_hub_items():
		if HUB_ITEMS[entry.item].has("size") and entry.get("section", "") == section \
				and hub_item_rect(entry.item, Vector2(entry.x, entry.y)).intersects(rect):
			return true
	return false


static func puddle_rect(center: Vector2) -> Rect2:
	return Rect2(center - PUDDLE_SIZE / 2.0, PUDDLE_SIZE)


## What an item that is not a door covers when its bottom center is at foot.
static func hub_item_rect(item: String, foot: Vector2) -> Rect2:
	var size: Vector2 = HUB_ITEMS[item].size
	return Rect2(foot - Vector2(size.x / 2.0, size.y), size)


## Whether a puddle at this spot would land on one that is already there.
func puddle_spot_taken(puddle: Dictionary) -> bool:
	for other in pee_puddles:
		if int(other.get("id", -1)) != int(puddle.get("id", -2)) and puddles_overlap(other, puddle):
			return true
	return false


static func puddles_overlap(a: Dictionary, b: Dictionary) -> bool:
	return str(a.get("section", HUB_SECTION)) == str(b.get("section", HUB_SECTION)) \
		and absf(float(a.get("x", 0.0)) - float(b.get("x", 0.0))) < PUDDLE_SAME_SPOT_X \
		and absf(float(a.get("y", 0.0)) - float(b.get("y", 0.0))) < PUDDLE_SAME_SPOT_Y


func wipe_pee_puddle(id: int) -> void:
	for i in pee_puddles.size():
		if int(pee_puddles[i].get("id", -1)) == id:
			pee_puddles.remove_at(i)
			return


func owns_mail_pattern(id: String) -> bool:
	if not id in MAIL_PATTERNS:
		return false
	if id in owned_mail_patterns:
		return true
	return mail_pattern_price(id) == 0 and mail_pattern_min_tier(id) == 0 \
		and mail_pattern_feat(id).is_empty()


## The supporter tier a design needs (0 for everyone).
func mail_pattern_min_tier(id: String) -> int:
	return int(MAIL_PATTERNS.get(id, {}).get("min_tier", 0))


## The MAIL_PATTERN_FEATS id a design needs ("" for none).
func mail_pattern_feat(id: String) -> String:
	if _uses_mobile_price(id):
		return ""
	return str(MAIL_PATTERNS.get(id, {}).get("requires", ""))


## What a design costs in Kitcoins on this platform.
func mail_pattern_price(id: String) -> int:
	var info: Dictionary = MAIL_PATTERNS.get(id, {})
	if _uses_mobile_price(id):
		return int(info.mobile_price)
	return int(info.get("price", 0))


func _uses_mobile_price(id: String) -> bool:
	var info: Dictionary = MAIL_PATTERNS.get(id, {})
	return info.has("mobile_price") and (OS.has_feature("android") or OS.has_feature("ios")) \
		and not is_feat_done(str(info.get("requires", "")))


## Shown on a design the player cannot get yet because of its feat.
func mail_pattern_feat_hint(id: String) -> String:
	return str(MAIL_PATTERN_FEATS.get(mail_pattern_feat(id), {}).get("hint", ""))


## Whether the player's current tier and feats let them get a design.
func can_get_mail_pattern(id: String) -> bool:
	if Account.supporter_tier < mail_pattern_min_tier(id):
		return false
	var feat := mail_pattern_feat(id)
	return feat.is_empty() or is_feat_done(feat)


func is_feat_done(feat: String) -> bool:
	var info: Dictionary = MAIL_PATTERN_FEATS.get(feat, {})
	if info.has("jelly_fight"):
		var fight := int(info.jelly_fight)
		return Account.has_beaten_fight(FEAT_GAMES.jelly_fight, fight) or jelly_fight_beaten(fight)
	return false


## The account API game ids of every game whose progress a design can need.
func feat_games() -> Array:
	return FEAT_GAMES.values()


## Whether Jelly Fight!'s save on this computer has a score for the fight.
func jelly_fight_beaten(fight_index: int) -> bool:
	if OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios"):
		return false
	var path := OS.get_data_dir().path_join(JELLY_FIGHT_SAVE_DIR).path_join("progress.json")
	if not FileAccess.file_exists(path):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var scores = parsed.get("fight_score", {})
	return typeof(scores) == TYPE_DICTIONARY and int(scores.get(str(fight_index), 0)) > 0


## Designs whose image exists in this build.
func mail_pattern_available(id: String) -> bool:
	return ResourceLoader.exists(MAIL_PATTERN_PATH % id)


func buy_mail_pattern(id: String) -> bool:
	if not id in MAIL_PATTERNS or owns_mail_pattern(id) or not can_get_mail_pattern(id):
		return false
	if not spend_kitcoins(mail_pattern_price(id)):
		return false
	owned_mail_patterns.append(id)
	save_game()
	return true


func set_mail_pattern(id: String) -> void:
	if owns_mail_pattern(id):
		mail_pattern = id
		save_game()


func mail_pattern_texture(id: String = mail_pattern) -> Texture2D:
	var path := MAIL_PATTERN_PATH % id
	return load(path) if ResourceLoader.exists(path) else null


## ---------------------------------------------------------------------------
## Skins
## ---------------------------------------------------------------------------

func _register_skin_commands() -> void:
	Console.add_command("charles", set_skin.bind(skins.CRISPY))
	Console.add_command("051426", set_skin.bind(skins.COLTRANE))
	# Debug helpers until the hub has a way into the inbox.
	Console.add_command("inbox", func(): get_tree().change_scene_to_file("res://scenes/inbox.tscn"))
	# Until every room has a door, jump straight to any of them.
	Console.add_command("room", _cmd_room, ["room name"], 1, "Go to a room, e.g. room office")
	Console.add_command_autocomplete_list("room", PackedStringArray(room_names()))
	# Developer only: this feature is set when the game is run from the Godot
	# editor and never in an exported build, so players don't have these.
	if OS.has_feature("editor"):
		Console.add_command("payday", _cmd_payday, [], 0, "Get a paycheck now (editor only)")
		Console.add_command("kitcoins", _cmd_max_kitcoins, [], 0, "Max out Kitcoins (editor only)")


func _cmd_payday() -> void:
	last_payday_unix = 0.0
	check_payday()


func _cmd_max_kitcoins() -> void:
	kitcoins = CHEAT_KITCOINS
	save_game()
	Console.print_line("You have %d Kitcoins." % kitcoins)


## Some art is drawn on a big transparent canvas; this trims it to the drawing so
## it fills an icon slot instead of sitting small in one corner.
var _trimmed := {} # path -> texture
func trimmed_texture(path: String) -> Texture2D:
	if not _trimmed.has(path):
		_trimmed[path] = _trim_texture(path)
	return _trimmed[path]


func _trim_texture(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	var texture: Texture2D = load(path)
	var image := texture.get_image()
	if image == null:
		return texture
	if image.is_compressed():
		image.decompress()
	var used := image.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0 or used.size == image.get_size():
		return texture
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(used)
	return atlas


## "6 days, 3 hours", for anything that runs out.
static func format_time_left(seconds: float) -> String:
	var hours := int(ceil(seconds / 3600.0))
	if hours >= 24:
		var days := hours / 24
		var rest := hours % 24
		return "%d day%s%s" % [days, "" if days == 1 else "s",
			"" if rest == 0 else ", %d hour%s" % [rest, "" if rest == 1 else "s"]]
	return "%d hour%s" % [hours, "" if hours == 1 else "s"]


## Every scene directly in res://scenes, by file name without ".tscn".
func room_names() -> Array[String]:
	var names: Array[String] = []
	for file in ResourceLoader.list_directory("res://scenes"):
		if file.ends_with(".tscn"):
			names.append(file.get_basename())
	return names


func _cmd_room(room_name: String) -> void:
	var room := room_name.strip_edges().to_lower()
	if not room in room_names():
		Console.print_line("No room called \"%s\". Rooms: %s" % [room, ", ".join(room_names())])
		return
	get_tree().change_scene_to_file("res://scenes/%s.tscn" % room)


## Switches the cat's skin, reskins the current room immediately, and saves so
## the choice survives restarts.
func set_skin(new_skin: skins) -> void:
	skin = new_skin
	print("Cat's skin changed to %s" % SKIN_PREFIXES[skin])
	_apply_skin_recursive(get_tree().root)
	_update_window_icon()
	save_game()


## Shows the active skin's icon on the window and taskbar. Desktop builds only:
## the browser tab and phone home screen icons cannot change at runtime.
func _update_window_icon() -> void:
	if OS.has_feature("web") or OS.has_feature("mobile") or DisplayServer.get_name() == "headless":
		return
	var path: String = SKIN_WINDOW_ICONS.get(skin, DEFAULT_WINDOW_ICON)
	if path == _window_icon_shown:
		return
	if not _icon_cache.has(path):
		_icon_cache[path] = load_ico(path)
	var image: Image = _icon_cache[path]
	if image == null:
		push_warning("Cat Game: could not load window icon %s" % path)
		return
	DisplayServer.set_icon(image)
	_window_icon_shown = path


## Reads the largest image out of a Windows .ico file. Handles both kinds of
## entry: embedded PNG, and 32-bit BMP (what most icon tools write).
static func load_ico(path: String) -> Image:
	var data := FileAccess.get_file_as_bytes(path)
	if data.size() < 6 or data.decode_u16(2) != 1:
		return null
	var best_offset := -1
	var best_size := 0
	var best_width := 0
	for i in data.decode_u16(4):
		var entry := 6 + 16 * i
		if entry + 16 > data.size():
			break
		var width := data[entry] if data[entry] != 0 else 256
		if width > best_width:
			best_width = width
			best_size = data.decode_u32(entry + 8)
			best_offset = data.decode_u32(entry + 12)
	if best_offset < 0 or best_offset + best_size > data.size():
		return null
	var blob := data.slice(best_offset, best_offset + best_size)

	if blob.size() > 8 and blob[0] == 0x89 and blob[1] == 0x50 and blob[2] == 0x4E and blob[3] == 0x47:
		var png := Image.new()
		return png if png.load_png_from_buffer(blob) == OK else null

	# BMP without its file header: BITMAPINFOHEADER, then bottom-up BGRA rows,
	# then a 1-bit transparency mask. The header height covers both, so halve it.
	var header := blob.decode_u32(0)
	var w := blob.decode_s32(4)
	var h := blob.decode_s32(8) / 2
	if blob.decode_u16(14) != 32 or w <= 0 or h <= 0 or header + w * h * 4 > blob.size():
		return null
	var rgba := PackedByteArray()
	rgba.resize(w * h * 4)
	var any_alpha := false
	for y in h:
		var src := header + (h - 1 - y) * w * 4
		var dst := y * w * 4
		for x in w:
			var s := src + x * 4
			var d := dst + x * 4
			rgba[d] = blob[s + 2]
			rgba[d + 1] = blob[s + 1]
			rgba[d + 2] = blob[s]
			rgba[d + 3] = blob[s + 3]
			any_alpha = any_alpha or blob[s + 3] != 0
	# Old-style icons leave alpha empty and rely on the mask instead.
	if not any_alpha:
		var mask := header + w * h * 4
		var stride := ((w + 31) / 32) * 4
		for y in h:
			for x in w:
				var m := mask + (h - 1 - y) * stride + x / 8
				var hidden := m < blob.size() and (blob[m] >> (7 - x % 8)) & 1 == 1
				rgba[(y * w + x) * 4 + 3] = 0 if hidden else 255
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)


## Returns the active skin's version of a skinned texture. Textures that are not
## part of any skin (backgrounds, icons, etc.) are returned unchanged, as are
## sprites the active skin has no version of.
func skinned_texture(tex: Texture2D) -> Texture2D:
	if tex == null:
		return tex
	var path := tex.resource_path
	for s in SKIN_FOLDERS:
		var prefix: String = SKIN_FOLDERS[s] + SKIN_PREFIXES[s]
		if not path.begins_with(prefix):
			continue
		if s == skin:
			return tex
		var suffix := path.substr(prefix.length()) # e.g. "_walk_0.png"
		var target: String = SKIN_FOLDERS[skin] + SKIN_PREFIXES[skin] + suffix
		if ResourceLoader.exists(target):
			return load(target)
		# Fall back to the default skin rather than leave a stale one showing.
		var fallback: String = SKIN_FOLDERS[skins.CRISPY] + SKIN_PREFIXES[skins.CRISPY] + suffix
		return load(fallback) if ResourceLoader.exists(fallback) else tex
	return tex


func _apply_skin_recursive(node: Node) -> void:
	_apply_skin_to_node(node)
	for child in node.get_children():
		_apply_skin_recursive(child)


func _apply_skin_to_node(node: Node) -> void:
	if node is Sprite2D:
		node.texture = skinned_texture(node.texture)
	elif node is TextureButton:
		node.texture_normal = skinned_texture(node.texture_normal)
		node.texture_pressed = skinned_texture(node.texture_pressed)
		node.texture_hover = skinned_texture(node.texture_hover)
		node.texture_disabled = skinned_texture(node.texture_disabled)
		node.texture_focused = skinned_texture(node.texture_focused)
	elif node is AnimatedSprite2D:
		_apply_skin_to_frames(node.sprite_frames)
	elif node is AnimationPlayer:
		_apply_skin_to_animations(node)


func _apply_skin_to_frames(frames: SpriteFrames) -> void:
	if frames == null:
		return
	for anim in frames.get_animation_names():
		for i in frames.get_frame_count(anim):
			frames.set_frame(anim, i, skinned_texture(frames.get_frame_texture(anim, i)),
					frames.get_frame_duration(anim, i))


# Animation keys hold the textures directly, so they need swapping too or the
# first animation that plays would put the old skin straight back.
func _apply_skin_to_animations(player: AnimationPlayer) -> void:
	for anim_name in player.get_animation_list():
		var anim := player.get_animation(anim_name)
		for track in anim.get_track_count():
			if anim.track_get_type(track) != Animation.TYPE_VALUE:
				continue
			for key in anim.track_get_key_count(track):
				var value = anim.track_get_key_value(track, key)
				if value is Texture2D:
					anim.track_set_key_value(track, key, skinned_texture(value))


## ---------------------------------------------------------------------------
## Save / load
## ---------------------------------------------------------------------------

## Writes every stat above to disk, stamped with the current time so the next
## load knows how long the cat was left alone.
func save_game() -> void:
	if not save_available:
		return

	var cfg := build_save()
	var err := cfg.save(save_path)
	if err != OK:
		push_warning("Cat Game: could not write save (error %d)." % err)
		save_available = false
		return
	game_saved.emit(cfg)


## The whole game state as a ConfigFile, for writing to disk or the cloud.
func build_save() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", SAVE_VERSION)
	cfg.set_value("meta", "last_played_unix", Time.get_unix_time_from_system())

	cfg.set_value("cat", "mood", mood)
	cfg.set_value("cat", "hunger", hunger)
	cfg.set_value("cat", "energy", energy)
	cfg.set_value("cat", "cleanliness", cleanliness)
	cfg.set_value("cat", "entertainment", entertainment)
	cfg.set_value("cat", "affection", affection)
	cfg.set_value("cat", "bladder", bladder)

	cfg.set_value("world", "poop_in_litterbox", poop_in_litterbox)
	cfg.set_value("world", "playroom_difficulty", playroom_difficulty)
	cfg.set_value("world", "pee_puddles", pee_puddles)
	cfg.set_value("world", "next_puddle_id", _next_puddle_id)

	cfg.set_value("hub", "items", hub_items)
	cfg.set_value("hub", "next_item_id", _next_hub_item_id)
	cfg.set_value("hub", "cat_washing", cat_washing)

	cfg.set_value("cosmetic", "skin", skin)

	cfg.set_value("wallet", "kitcoins", kitcoins)

	cfg.set_value("store", "owned_mail_patterns", owned_mail_patterns)
	cfg.set_value("store", "mail_pattern", mail_pattern)

	cfg.set_value("mail", "letters", mail)
	cfg.set_value("mail", "next_id", _next_mail_id)
	cfg.set_value("mail", "last_payday_unix", last_payday_unix)
	cfg.set_value("mail", "mood_seconds", mood_seconds)
	cfg.set_value("mail", "mood_weighted_sum", mood_weighted_sum)
	return cfg


## A few numbers that sum up a save, shown when choosing between two of them.
func save_summary() -> Dictionary:
	return {"kitcoins": kitcoins, "mood": roundi(mood), "letters": mail.size()}


## Restores the last session and then ages the cat by however long it was left
## alone. Safe to call when no save exists; the defaults declared above stand.
func load_game() -> void:
	offline_summary = {}

	if not FileAccess.file_exists(save_path):
		return # brand new player

	var cfg := ConfigFile.new()
	var err := cfg.load(save_path)
	if err != OK:
		push_warning("Cat Game: save unreadable (error %d). Starting fresh." % err)
		return
	apply_save(cfg)


## Loads a save built by build_save(), from disk or the cloud. Returns false
## (changing nothing) if it is from another save version.
func apply_save(cfg: ConfigFile) -> bool:
	offline_summary = {}
	if int(cfg.get_value("meta", "version", 0)) != SAVE_VERSION:
		# Ignore rather than half-apply an unknown layout. Migrations go here
		# if the stat list ever changes.
		push_warning("Cat Game: save is from another version. Starting fresh.")
		return false

	# Clamped on the way in: cat_hub.gd drains hunger with min(100, ...) instead
	# of max(0, ...), so a stored value can legitimately be negative.
	mood = clamp(float(cfg.get_value("cat", "mood", mood)), 0.0, 100.0)
	hunger = clamp(float(cfg.get_value("cat", "hunger", hunger)), 0.0, 100.0)
	energy = clamp(float(cfg.get_value("cat", "energy", energy)), 0.0, 100.0)
	cleanliness = clamp(float(cfg.get_value("cat", "cleanliness", cleanliness)), 0.0, 100.0)
	entertainment = clamp(float(cfg.get_value("cat", "entertainment", entertainment)), 0.0, 100.0)
	affection = clamp(float(cfg.get_value("cat", "affection", affection)), 0.0, 100.0)
	bladder = clamp(float(cfg.get_value("cat", "bladder", bladder)), 0.0, 100.0)
	update_mood()

	poop_in_litterbox = int(cfg.get_value("world", "poop_in_litterbox", poop_in_litterbox))
	playroom_difficulty = float(cfg.get_value("world", "playroom_difficulty", playroom_difficulty))
	pee_puddles = []
	var saved_puddles = cfg.get_value("world", "pee_puddles", [])
	if saved_puddles is Array:
		for p in saved_puddles:
			if p is Dictionary and p.has("id") and p.has("x"):
				pee_puddles.append(p)
	_next_puddle_id = maxi(1, int(cfg.get_value("world", "next_puddle_id", 1)))
	for p in pee_puddles:
		_next_puddle_id = maxi(_next_puddle_id, int(p.id) + 1)
	_load_hub_items(cfg)

	var saved_skin := int(cfg.get_value("cosmetic", "skin", skin))
	skin = saved_skin if saved_skin in skins.values() else skins.CRISPY

	kitcoins = maxi(0, int(cfg.get_value("wallet", "kitcoins", kitcoins)))

	owned_mail_patterns = []
	var saved_patterns = cfg.get_value("store", "owned_mail_patterns", [])
	if saved_patterns is Array:
		for id in saved_patterns:
			if str(id) in MAIL_PATTERNS and not str(id) in owned_mail_patterns:
				owned_mail_patterns.append(str(id))
	var saved_pattern := str(cfg.get_value("store", "mail_pattern", mail_pattern))
	mail_pattern = saved_pattern if owns_mail_pattern(saved_pattern) else "default"

	var saved_mail = cfg.get_value("mail", "letters", [])
	mail = saved_mail if saved_mail is Array else []
	# Paychecks used to be signed "Anonymous"; the owner signs as ??? now.
	for letter in mail:
		if letter is Dictionary and int(letter.get("kind", -1)) == mail_kinds.PAYCHECK \
				and letter.get("from", "") == "Anonymous":
			letter["from"] = OWNER_SENDER
	_next_mail_id = int(cfg.get_value("mail", "next_id", _next_mail_id))
	last_payday_unix = float(cfg.get_value("mail", "last_payday_unix", last_payday_unix))
	mood_seconds = float(cfg.get_value("mail", "mood_seconds", mood_seconds))
	mood_weighted_sum = float(cfg.get_value("mail", "mood_weighted_sum", mood_weighted_sum))

	var last_played := float(cfg.get_value("meta", "last_played_unix", 0.0))
	if last_played > 0.0:
		_apply_offline_decay(Time.get_unix_time_from_system() - last_played)
	return true


## Swaps to another save, e.g. on logging in or out. With a cfg, that is the
## save to use (and it is written to path); without one, path is loaded from
## disk, or a new game starts if there is nothing there. The current room is
## reloaded so it shows the new state.
func switch_save(path: String, cfg: ConfigFile = null) -> void:
	_reset_state()
	save_path = path
	if cfg == null:
		load_game()
	elif not apply_save(cfg):
		_reset_state()
	_start_mail_if_new()
	check_payday()
	save_game()
	_apply_skin_recursive(get_tree().root)
	_update_window_icon()
	if get_tree().current_scene != null:
		get_tree().reload_current_scene()


## Where a logged-in account's save lives on this device.
func account_save_path(account_id: String) -> String:
	return "user://save_%s.cfg" % account_id.validate_filename()


func _startup_save_path() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNT_FILE) != OK:
		return SAVE_PATH
	var account_id := str(cfg.get_value("account", "account_id", ""))
	return SAVE_PATH if account_id.is_empty() else account_save_path(account_id)


## Ages the cat by `seconds` of real time spent with the game closed.
func _apply_offline_decay(seconds: float) -> void:
	if seconds <= MIN_OFFLINE_SECONDS:
		return # a quick restart or a page refresh should not cost anything

	var hours := minf(seconds / 3600.0, MAX_OFFLINE_HOURS)

	# A food bag kept Crispy fed for part (or all) of the absence; he only got
	# hungry after it ran out.
	var left_unix := Time.get_unix_time_from_system() - seconds
	var fed_seconds := clampf(food_bag_until() - left_unix, 0.0, seconds)
	var hungry_hours := minf((seconds - fed_seconds) / 3600.0, MAX_OFFLINE_HOURS)
	if fed_seconds > 0.0:
		hunger = maxf(hunger, FOOD_BAG_MIN_HUNGER)

	var old_hunger: float = hunger
	var old_cleanliness: float = cleanliness
	var old_entertainment: float = entertainment
	var old_affection: float = affection
	var old_energy: float = energy
	var old_mood: float = mood

	hunger = clamp(hunger - OFFLINE_HUNGER_PER_HOUR * hungry_hours, 0.0, 100.0)
	cleanliness = clamp(cleanliness - OFFLINE_CLEANLINESS_PER_HOUR * hours, 0.0, 100.0)
	entertainment = clamp(entertainment - OFFLINE_ENTERTAINMENT_PER_HOUR * hours, 0.0, 100.0)
	affection = clamp(affection - OFFLINE_AFFECTION_PER_HOUR * hours, 0.0, 100.0)
	# The one stat that improves while you are gone: the cat is asleep.
	energy = clamp(energy + OFFLINE_ENERGY_PER_HOUR * hours, 0.0, 100.0)

	# Bladder wraps the same way it does in cat_hub.gd: each time it empties the
	# cat has an accident (a puddle, or a litter mat used up). Capped so that
	# coming back after a long trip is a mess to clean up, not an unwinnable state.
	var drained := OFFLINE_BLADDER_PER_HOUR * hours
	var accidents := 0
	var puddles := 0
	while drained > 0.0 and drained >= bladder and accidents < OFFLINE_MAX_ACCIDENTS:
		drained -= bladder
		if not have_accident().is_empty():
			puddles += 1
		accidents += 1
	bladder = clamp(bladder - drained, 0.0, 100.0)

	update_mood()

	# Time away still counts toward the paycheck's average mood. Uses the real
	# absence rather than the capped one, at roughly the mood the cat drifted
	# through, so a neglected week pulls the bonus down.
	_track_mood((old_mood + mood) / 2.0, seconds)

	offline_summary = {
		"hours_away": hours,
		"was_capped": (seconds / 3600.0) > MAX_OFFLINE_HOURS,
		"accidents": accidents,
		"puddles": puddles,
		"hunger_lost": old_hunger - hunger,
		"cleanliness_lost": old_cleanliness - cleanliness,
		"entertainment_lost": old_entertainment - entertainment,
		"affection_lost": old_affection - affection,
		"energy_gained": energy - old_energy,
		"mood_change": mood - old_mood,
	}


## Wipes the save and restores the starting stats. Wire this to a "new game"
## button if you ever add one.
func reset_save() -> void:
	_reset_state()
	var dir := DirAccess.open("user://")
	if dir != null:
		dir.remove(save_path)
	_start_mail_if_new()


func _reset_state() -> void:
	hunger = 30
	energy = 80
	cleanliness = 95
	entertainment = 50
	affection = 40
	bladder = 100
	update_mood()
	poop_in_litterbox = 0
	playroom_difficulty = 0.15
	pee_puddles = []
	_next_puddle_id = 1
	hub_items = []
	_next_hub_item_id = 1
	_ensure_doors()
	cat_washing = false
	offline_summary = {}
	kitcoins = 0
	mail = []
	_next_mail_id = 1
	last_payday_unix = 0.0
	mood_seconds = 0.0
	mood_weighted_sum = 0.0
	skin = skins.CRISPY
	owned_mail_patterns = []
	mail_pattern = "default"


## ---------------------------------------------------------------------------
## Mail / paychecks
## ---------------------------------------------------------------------------

## Adds a letter to the inbox and returns it. Anything that delivers mail
## (paychecks, other players' letters) should come through here. pattern is the
## letter's design (a MAIL_PATTERNS id). always_deliver letters are brought by
## Crispy whatever his mood.
func receive_mail(kind: mail_kinds, from: String, subject: String, body: String,
		kitcoins_attached: int = 0, pattern: String = "default",
		always_deliver: bool = false) -> Dictionary:
	var letter := {
		"id": _next_mail_id,
		"kind": kind,
		"from": from,
		"to": MAIL_RECIPIENT,
		"subject": subject,
		"body": body,
		"pattern": pattern if pattern in MAIL_PATTERNS else "default",
		"kitcoins": maxi(0, kitcoins_attached),
		"sent_unix": Time.get_unix_time_from_system(),
		"read": false,
		"delivered": false, # set once the inbox has been visited after it arrived
		"always_deliver": always_deliver,
	}
	_next_mail_id += 1
	mail.append(letter)

	while mail.size() > MAX_MAIL:
		# Never let money vanish just because the inbox overflowed.
		open_mail(mail.pop_front())

	mail_received.emit(letter)
	return letter


## Marks a letter read and deposits any Kitcoins attached to it the first time
## it is opened. Returns how many Kitcoins were deposited just now.
func open_mail(letter: Dictionary) -> int:
	if letter.get("read", false):
		return 0
	letter["read"] = true
	var amount := int(letter.get("kitcoins", 0))
	kitcoins += amount
	return amount


## Whether Crispy is happy enough to bring new mail to you himself.
func crispy_delivers_mail() -> bool:
	return mood >= MAIL_DELIVERY_MIN_MOOD


## Whether Crispy should bring the player their mail right now: there is new
## mail, and he is in a good mood or one of the letters must always be delivered
## (the very first letter, which explains the game).
func crispy_has_mail_to_deliver() -> bool:
	var waiting := mail.filter(func(l): return not l.get("delivered", l.get("read", false)))
	if waiting.is_empty():
		return false
	return crispy_delivers_mail() or waiting.any(func(l): return l.get("always_deliver", false))


## A letter's design, for showing it. Letters from before designs existed, or
## with one this version does not know, use the default.
func letter_pattern(letter: Dictionary) -> String:
	var pattern := str(letter.get("pattern", "default"))
	return pattern if pattern in MAIL_PATTERNS else "default"


func unread_mail_count() -> int:
	return mail.filter(func(l): return not l.get("read", false)).size()


## Mail that arrived since the inbox was last visited. The hub sends the player
## to the inbox while this is non-zero. Letters from saves made before the flag
## existed count as delivered once read.
func undelivered_mail_count() -> int:
	return mail.filter(func(l): return not l.get("delivered", l.get("read", false))).size()


## Removes a letter for good, e.g. once it has been reported. Never used on
## letters with Kitcoins still attached.
func delete_mail(letter: Dictionary) -> void:
	mail.erase(letter)


## Called on entering the inbox, so backing out with letters still unread does
## not bounce the player straight back in.
func mark_mail_delivered() -> void:
	for letter in mail:
		letter["delivered"] = true


## The inbox's reading order: unread paychecks first, then other unread mail,
## then everything already read. Newest first within each group.
func sorted_mail() -> Array:
	var sorted := mail.duplicate()
	sorted.sort_custom(func(a, b):
		var ra := _mail_rank(a)
		var rb := _mail_rank(b)
		if ra != rb:
			return ra < rb
		return float(a.get("sent_unix", 0.0)) > float(b.get("sent_unix", 0.0)))
	return sorted


func _mail_rank(letter: Dictionary) -> int:
	if letter.get("read", false):
		return 2
	return 0 if int(letter.get("kind", mail_kinds.LETTER)) == mail_kinds.PAYCHECK else 1


## Sends this week's paycheck if a Friday has started since the last one.
## Missing several Fridays still pays out once, so time away is not farmed.
func check_payday() -> void:
	var payday := _current_payday_start()
	if last_payday_unix >= payday:
		return

	var average_mood := clampf(
		mood_weighted_sum / mood_seconds if mood_seconds > 0.0 else float(mood),
		0.0, 100.0)
	var bonus := roundi(PAYCHECK_MAX_BONUS * average_mood / 100.0)
	var total := PAYCHECK_BASE_PAY + bonus

	receive_mail(mail_kinds.PAYCHECK, PAYCHECK_SENDER, "Your weekly pay",
		("Thank you for taking care of Crispy this week.\n\n"
		+ "Base pay: %d Kitcoins\n" % PAYCHECK_BASE_PAY
		+ "Mood bonus: %d Kitcoins (Crispy's average mood: %d)\n\n" % [bonus, roundi(average_mood)]
		+ "Total: %d Kitcoins\n\n" % total
		+ "Please keep taking care of Crispy."),
		total)

	last_payday_unix = payday
	mood_seconds = 0.0
	mood_weighted_sum = 0.0
	save_game()


## First run of the mail system for this save: start the pay period now, so the
## first paycheck arrives on the coming Friday, and leave a note explaining it.
func _start_mail_if_new() -> void:
	if last_payday_unix > 0.0:
		return
	last_payday_unix = _current_payday_start()
	receive_mail(mail_kinds.LETTER, OWNER_SENDER, "Crispy",
		("You came. Thank you.\n\n"
		+ "Please take care of Crispy. Keep him fed, clean and happy.\n\n"
		+ "I will send your pay here every Friday. The happier he is, "
		+ "the more you will get."),
		0, "default", true)


## Unix time (UTC) of the most recent local midnight that started a payday,
## today included if today is payday.
func _current_payday_start() -> float:
	var bias := float(Time.get_time_zone_from_system().get("bias", 0)) * 60.0
	var local_now := Time.get_unix_time_from_system() + bias
	var local_midnight := floorf(local_now / 86400.0) * 86400.0
	var weekday: int = Time.get_datetime_dict_from_unix_time(int(local_now)).weekday
	var days_since := posmod(weekday - PAYDAY_WEEKDAY, 7)
	return local_midnight - days_since * 86400.0 - bias


func _track_mood(value: float, seconds: float) -> void:
	mood_weighted_sum += value * seconds
	mood_seconds += seconds
