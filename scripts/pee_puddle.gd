### can be found in hub room when Crispy's bladder reaches 0
### must be cleaned by hand unless there is a litter mat
### if cleaned by hand, cursor turns to the "wipe" cursor when cursor is hovering over it
### while clicked, the sprite changes shade to indicate it is clicked (possibly gray)
### and it slowly loses visibility. when visibility is 0, the object will call queue_free()
class_name PeePuddle
extends Node2D

const WIPE_TIME := 1.5 # seconds of holding the button down to wipe it all up
const WIPING_TINT := Color(0.7, 0.7, 0.7)
# The cloth cursor is much bigger than a puddle, so strokes naturally run past
# it. These widen the puddle (px on every side) so that doesn't interrupt them.
const HOVER_MARGIN := 10.0 # to start hovering
const KEEP_HOVER_MARGIN := 30.0 # to stop again, so the cursor can't flicker at the rim
const WIPE_REACH := 70.0 # how far a stroke still wipes while the button is held
# A swish plays when a stroke starts or turns by more than about 70 degrees.
const STROKE_STEP := 8.0 # px of movement needed to read a direction
const STROKE_TURN_DOT := 0.35
const STROKE_STILL_TIME := 0.15 # seconds without moving that end a stroke

## The hub swaps the cursor to the wipe cursor while one of these is hovered.
## It stays hovered while it is being wiped, even if the pointer strays off it.
signal hover_changed(puddle: PeePuddle, is_hovered: bool)
## The button was pressed on the puddle, or let go again.
signal wiping_changed

# only one sprite will be active, chosen at random
# all non-selected sprites will have queue_free() called on them
# also flip the sprite randomly both horizontally
@onready var sprite_a: Sprite2D = $SpriteA
@onready var sprite_b: Sprite2D = $SpriteB
@onready var sprite_c: Sprite2D = $SpriteC
@onready var sprite_d: Sprite2D = $SpriteD
@onready var hit_shape: CollisionShape2D = $Area2D/CollisionShape2D
@onready var splatter: AudioStreamPlayer = $SFX/Splatter
@onready var swish_wipe: AudioStreamPlayer = $SFX/SwishWipe

## The puddle's entry in Global.pee_puddles. Set before adding it to the tree,
## so it keeps the same look and spot every time the hub is loaded.
var data := {}
## Turned off by the hub while a popup covers the hallway.
var wipeable := true
var hovered := false
var wiping := false # from pressing the button on the puddle until letting go
var wiped_up := false # gone, only its last sound is still playing
var sprite: Sprite2D
var _was_pressed := false
var _stroke_from := Vector2.ZERO
var _stroke_dir := Vector2.ZERO # at the last swish; zero while the cloth is still
var _still_time := 0.0


func setup(puddle: Dictionary) -> PeePuddle:
	data = puddle
	return self


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var sprites: Array[Sprite2D] = [sprite_a, sprite_b, sprite_c, sprite_d]
	var chosen := int(data.get("variant", randi() % sprites.size())) % sprites.size()
	for i in sprites.size():
		if i == chosen:
			sprite = sprites[i]
		else:
			sprites[i].queue_free()
	sprite.visible = true
	swish_wipe.max_polyphony = 3 # quick strokes overlap instead of cutting off
	sprite.flip_h = bool(data.get("flip", randf() < 0.5))
	position = Vector2(float(data.get("x", position.x)), float(data.get("y", position.y)))

	# A puddle on the same spot as one already on the floor is just extra mess:
	# it goes away by itself so puddles can't pile up endlessly.
	for other in get_parent().get_children():
		if other != self and other is PeePuddle and not other.wiped_up \
				and not other.is_queued_for_deletion() \
				and Global.puddles_overlap(other.spot(), spot()):
			Global.wipe_pee_puddle(int(data.get("id", -1)))
			set_process(false)
			queue_free()
			return


## Where it is, for telling puddles apart. One placed by hand in the editor has
## no data, so its position counts.
func spot() -> Dictionary:
	return data if data.has("x") else {"x": position.x, "y": position.y}


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	var pointer := get_global_mouse_position()
	var pressed := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var clicked := pressed and not _was_pressed
	_was_pressed = pressed

	var was_wiping := wiping
	var over := wipeable and is_point_over(pointer, KEEP_HOVER_MARGIN if hovered else HOVER_MARGIN)
	if not pressed or not wipeable:
		wiping = false
	elif over and not wiping:
		wiping = true
		_stroke_from = pointer
		_stroke_dir = Vector2.ZERO
		_still_time = 0.0
	if clicked and wiping:
		splatter.play()
	_set_hovered(over or wiping)
	if wiping != was_wiping:
		wiping_changed.emit()

	var in_reach := wiping and is_point_over(pointer, WIPE_REACH)
	sprite.self_modulate = WIPING_TINT if in_reach else Color.WHITE
	if wiping:
		_update_stroke(pointer, in_reach, delta)
	if not in_reach:
		return
	modulate.a -= delta / WIPE_TIME
	if modulate.a <= 0.0:
		_finish()


func _set_hovered(value: bool) -> void:
	if value != hovered:
		hovered = value
		hover_changed.emit(self, value)


## Swishes when the cloth starts moving or changes direction.
func _update_stroke(pointer: Vector2, in_reach: bool, delta: float) -> void:
	var moved := pointer - _stroke_from
	if moved.length() < STROKE_STEP:
		_still_time += delta
		if _still_time >= STROKE_STILL_TIME:
			_stroke_dir = Vector2.ZERO
			_stroke_from = pointer
		return
	_still_time = 0.0
	_stroke_from = pointer
	var dir := moved.normalized()
	if _stroke_dir == Vector2.ZERO or dir.dot(_stroke_dir) < STROKE_TURN_DOT:
		_stroke_dir = dir
		if in_reach:
			swish_wipe.play()


## All wiped up. The node waits for its sounds to end before it goes.
func _finish() -> void:
	wiped_up = true
	wiping = false
	set_process(false)
	visible = false
	Global.wipe_pee_puddle(int(data.get("id", -1)))
	_set_hovered(false)
	for sound in [splatter, swish_wipe]:
		if sound.playing:
			await sound.finished
	queue_free()


## margin widens the puddle by that many pixels on every side.
func is_point_over(point: Vector2, margin := 0.0) -> bool:
	var rect: RectangleShape2D = hit_shape.shape
	var half := rect.size * 0.5 * hit_shape.global_scale.abs()
	var offset := (point - hit_shape.global_position).abs()
	return offset.x <= half.x + margin and offset.y <= half.y + margin
