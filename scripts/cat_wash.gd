## The Cat Wash. Crispy walks into it by himself when his cleanliness hits 0 (see
## the Cat Wash part of cat_hub.gd, which starts and stops it).
class_name CatWash
extends Node2D

@onready var _full: Sprite2D = $SprFull
@onready var _parts: Array[Sprite2D] = [$SprBase, $SprStand, $SprBrush]
@onready var _anim: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	# Crispy is drawn above the hallway sections (z -1); this puts the brushes
	# in front of him while the base and stand stay behind.
	$SprBrush.z_index = 2


func start_washing() -> void:
	_show_parts(true)
	_anim.play("wash")


func stop_washing() -> void:
	_show_parts(false)
	_anim.play("idle")


## The brushes move separately from the rest, so washing uses the split art.
func _show_parts(split: bool) -> void:
	_full.visible = not split
	for part in _parts:
		part.visible = split
