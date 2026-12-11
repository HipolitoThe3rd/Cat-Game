### turns yellow once when used
### automatically removed after two uses
class_name LitterMat
extends Node2D

const USED_TINT := Color(1.0, 0.9, 0.35) # stains the white pad yellow
const FADE_TIME := 0.6

@onready var litter_mat: Node2D = $"."
@onready var sprite_2d: Sprite2D = $Sprite2D

var _fade: Tween


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	refresh()
	Global.accident_happened.connect(_on_accident_happened)


## Shows the mat while Global says there is one, yellow once it has been used.
func refresh() -> void:
	visible = Global.litter_mats > 0
	sprite_2d.modulate = USED_TINT if Global.litter_mat_uses > 0 else Color.WHITE
	modulate.a = 1.0


func _on_accident_happened(puddle: Dictionary) -> void:
	if not puddle.is_empty():
		return # there was no mat, so it is a puddle instead
	if Global.litter_mat_uses > 0:
		refresh() # first use: turns yellow
		return
	# Second use: the soiled mat goes, and a spare (if any) takes its place.
	if _fade != null:
		_fade.kill()
	sprite_2d.modulate = USED_TINT
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 0.0, FADE_TIME)
	_fade.tween_callback(refresh)
