### turns yellow once when used
### automatically removed after two uses
### spawned by hub_decor.gd for every litter mat placed in the hallway
class_name LitterMat
extends Node2D

const USED_TINT := Color(1.0, 0.9, 0.35) # stains the white pad yellow
const FADE_TIME := 0.6

@onready var sprite_2d: Sprite2D = $Sprite2D

## Which of Global.hub_items this is. Set before adding it to the tree.
var item_id := 0


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if int(Global.hub_item(item_id).get("uses", 0)) > 0:
		sprite_2d.modulate = USED_TINT
	Global.accident_happened.connect(_on_accident_happened)


func _on_accident_happened(_puddle: Dictionary, mat_id: int) -> void:
	if mat_id != item_id:
		return # another mat caught it, or it is a puddle
	sprite_2d.modulate = USED_TINT
	if Global.hub_item(item_id).is_empty():
		# Used up: the soiled mat goes away for good.
		var fade := create_tween()
		fade.tween_property(self, "modulate:a", 0.0, FADE_TIME)
		fade.tween_callback(queue_free)
