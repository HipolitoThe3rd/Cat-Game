### can be found in hub room when Crispy's bladder reaches 0
### must be cleaned by hand unless there is a litter mat
### if cleaned by hand, cursor turns to the "wipe" cursor when cursor is hovering over it
### while clicked, the sprite changes shade to indicate it is clicked (possibly gray)
### and it slowly loses visibility. when visibility is 0, the object will call queue_free()
class_name PeePuddle
extends Node2D

const WIPE_TIME := 1.5 # seconds of holding the button down to wipe it all up
const WIPING_TINT := Color(0.7, 0.7, 0.7)

## The hub swaps the cursor to the wipe cursor while one of these is hovered.
signal hover_changed(puddle: PeePuddle, is_hovered: bool)

# only one sprite will be active, chosen at random
# all non-selected sprites will have queue_free() called on them
# also flip the sprite randomly both horizontally
@onready var sprite_a: Sprite2D = $SpriteA
@onready var sprite_b: Sprite2D = $SpriteB
@onready var sprite_c: Sprite2D = $SpriteC
@onready var sprite_d: Sprite2D = $SpriteD
@onready var hit_shape: CollisionShape2D = $Area2D/CollisionShape2D

## The puddle's entry in Global.pee_puddles. Set before adding it to the tree,
## so it keeps the same look and spot every time the hub is loaded.
var data := {}
## Turned off by the hub while a popup covers the hallway.
var wipeable := true
var hovered := false
var sprite: Sprite2D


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
	sprite.flip_h = bool(data.get("flip", randf() < 0.5))
	position = Vector2(float(data.get("x", position.x)), float(data.get("y", position.y)))

	# A puddle on the same spot as one already on the floor is just extra mess:
	# it goes away by itself so puddles can't pile up endlessly.
	for other in get_parent().get_children():
		if other != self and other is PeePuddle and not other.is_queued_for_deletion() \
				and Global.puddles_overlap(other.data, data):
			Global.wipe_pee_puddle(int(data.get("id", -1)))
			set_process(false)
			queue_free()
			return


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	var over := wipeable and is_point_over(get_global_mouse_position())
	if over != hovered:
		hovered = over
		hover_changed.emit(self, over)

	var wiping := over and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	sprite.self_modulate = WIPING_TINT if wiping else Color.WHITE
	if not wiping:
		return
	modulate.a -= delta / WIPE_TIME
	if modulate.a <= 0.0:
		Global.wipe_pee_puddle(int(data.get("id", -1)))
		hovered = false
		hover_changed.emit(self, false)
		queue_free()


func is_point_over(point: Vector2) -> bool:
	var rect: RectangleShape2D = hit_shape.shape
	var local := hit_shape.global_transform.affine_inverse() * point
	return absf(local.x) <= rect.size.x * 0.5 and absf(local.y) <= rect.size.y * 0.5
