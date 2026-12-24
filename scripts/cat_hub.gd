class_name HubCat
extends CharacterBody2D


const SPEED = 30.0
const JUMP_VELOCITY = -400.0

## He is done in the Cat Wash and has stepped out of it.
signal wash_finished

# Cat Wash: he walks over, steps in, gets brushed until he is clean, and leaves.
enum Wash { NONE, WALK_OVER, STEP_IN, BRUSH, LEAVE }
const WASH_WALK_SPEED := 140.0
const FLOOR_Y := 474.0 # his height when standing on the hub's floor
const WASH_ROUND_BRUSH_AT := 50.0 # cleanliness at which brush_0 becomes brush_1

@onready var sprite = $Sprite2D
@onready var wash_tail: Sprite2D = $WashTail
@onready var anim_play = $AnimationPlayer
@onready var sfx_meow1 = $SFX/Meow1
@onready var sfx_meow2 = $SFX/Meow2
@onready var sfx_meow3 = $SFX/Meow3
@onready var sfx_meow_happy = $SFX/MeowHappy
@onready var sfx_purr = $SFX/Purr

# Autonomous behavior timers
var meow_timer = 0.0
var meow_interval = randf_range(3.0, 8.0)
var movement_timer = 0.0
var movement_interval = randf_range(2.0, 5.0)
var hop_timer = 0.0
var hop_interval = randf_range(8.0, 15.0)
var stat_decay_timer = 0.0
var stat_anim_timer = 0.0
var stat_anim_interval = randf_range(4.0, 10.0)

# Movement state
var current_direction = 0 # -1, 0, or 1
var is_autonomous = true

# Misc vars
var being_petted = false # whether the player is petting the cat
var frozen := false # Build Mode is open
var pettable := true # false while there is a puddle in the section; set by hub.gd
var _mouse_over := false

var _wash := Wash.NONE
var _wash_prop: CatWash
var _wash_spot := Vector2.ZERO # center of the Cat Wash; x is along the hallway
var _wash_exit_x := 0.0
var _normal_sprite_scale := Vector2.ONE
## Where he is along the whole hallway while washing; hub.gd turns it into his
## place on screen, since he doesn't follow the player then.
var hall_x := 0.0

func _ready() -> void:
	Input.set_custom_mouse_cursor(null)
	randomize()


func _physics_process(delta: float) -> void:
	if frozen:
		return
	if is_washing():
		_process_wash(delta)
		return

	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta

	# Handle player input
	var player_direction := Input.get_axis("ui_left", "ui_right")
	
	# Handle jump (player input takes priority).
	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		Global.energy = max(0, Global.energy - 5)
		Global.bladder = max(0, Global.bladder - 2)

	# Update autonomous behavior
	if _is_put_off():
		update_timers(delta)
		if anim_play.current_animation != "stinky":
			anim_play.play("stinky")
	elif is_autonomous and is_on_floor():
		update_autonomous_behavior(delta)
		update_timers(delta)
		update_stat_animations(delta)
	
	# Determine direction: player input overrides autonomous behavior
	var direction = player_direction if player_direction else current_direction
	
	if direction:
		velocity.x = direction * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)

	if being_petted:
		pet_cat()
	elif anim_play.current_animation == "hungry" or anim_play.current_animation == "stinky" or anim_play.current_animation == "tired":
		return
	else:
		move_and_slide()


func update_autonomous_behavior(delta: float) -> void:
	# Decide to change direction
	movement_timer -= delta
	if movement_timer <= 0:
		current_direction = randi() % 3 - 1  # -1, 0, or 1
		print("cat's current direction: ", current_direction)
		if current_direction == 0 and being_petted == false:
			anim_play.play("RESET")
		else:
			#print("cat started walking")
			if anim_play.current_animation != "walk" and being_petted == false:
				anim_play.play("walk")
			if current_direction == 1: # if moving right
				sprite.flip_h = current_direction # flip sprite
			elif current_direction == -1: # if moving left
				sprite.flip_h = 0 # don't flip sprite
			
			
		movement_interval = randf_range(1.5, 4.0) if current_direction != 0 else randf_range(2.0, 5.0)
		movement_timer = movement_interval
		
		# Cats with low bladder move more urgently
		if Global.bladder < 30:
			movement_timer *= 0.5
	
	# Occasionally hop
	hop_timer -= delta
	if hop_timer <= 0:
		# Higher energy and lower bladder = more fidgety hops
		var hop_chance = 0.3 if Global.energy > 60 and Global.bladder < 60 else 0.1
		if randf() < hop_chance and is_on_floor():
			velocity.y = JUMP_VELOCITY * 0.7  # Smaller hop than player jump
			Global.energy = max(0, Global.energy - 3)
			Global.bladder = max(0, Global.bladder - 1)
		
		hop_interval = randf_range(6.0, 12.0)
		hop_timer = hop_interval
	
	# Play meow sounds
	meow_timer -= delta
	if meow_timer <= 0:
		play_meow()
		meow_interval = randf_range(2.5, 7.0)
		meow_timer = meow_interval


func update_timers(delta: float) -> void:
	stat_decay_timer -= delta
	if stat_decay_timer <= 0:
		# Stats decay gradually
		Global.hunger = max(0, Global.hunger - 0.3)  # Cat gets hungrier
		if _wash != Wash.BRUSH:
			Global.cleanliness = max(0, Global.cleanliness - 0.2)  # Cat gets dirtier
		Global.energy = max(0, Global.energy - 0.1)  # Slow energy loss
		Global.entertainment = max(0, Global.entertainment - 0.15)  # Boredom increases
		Global.bladder = max(0, Global.bladder - 0.2)  # Bladder slowly drains over time

		if Global.bladder <= 0:
			var hub := get_parent()
			Global.have_accident(hub.cat_floor_spot() if hub.has_method("cat_floor_spot") else {})
		
		stat_decay_timer = 1.0


func update_stat_animations(delta: float) -> void:
	stat_anim_timer -= delta
	if stat_anim_timer <= 0:
		stat_anim_interval = randf_range(4.0, 10.0)
		stat_anim_timer = stat_anim_interval

		if being_petted:
			return

		var candidates: Array[String] = []
		if Global.hunger < 25:
			candidates.append("hungry")
		if Global.cleanliness < 25 or Global.bladder < 25:
			candidates.append("stinky")
		if Global.affection < 25 or Global.entertainment < 25 or Global.energy < 25:
			candidates.append("tired")

		if candidates.size() > 0:
			var chosen_anim = candidates[randi() % candidates.size()]
			anim_play.play(chosen_anim)


func play_meow() -> void:
	if Global.mood >= 80:
		sfx_meow_happy.play()
	else:
		var meow_sounds = [sfx_meow1, sfx_meow2, sfx_meow3]
		var random_meow = meow_sounds[randi() % meow_sounds.size()]
		random_meow.play()


# Helper functions for external interactions

func pet_cat() -> void:
	Global.affection = min(100, Global.affection + 0.1)


func play_with_cat() -> void:
	Global.entertainment = 100
	Global.energy = max(0, Global.energy - 20)
	Global.affection = min(100, Global.affection + 5)


func bathe_cat() -> void:
	Global.cleanliness = 100
	Global.affection = max(0, Global.affection - 10)  # Cats don't like baths!
	Global.energy = max(0, Global.energy - 15)


## Stops him (and his needs) in place while Build Mode is open.
func set_frozen(value: bool) -> void:
	frozen = value
	modulate.a = 0.35 if frozen else 1.0 # so items behind him can be seen
	if frozen:
		_stop_petting()
		anim_play.pause()
	else:
		anim_play.play()


## Petting is off until every puddle in the section has been wiped up.
func set_pettable(value: bool) -> void:
	if value == pettable:
		return
	pettable = value
	if not pettable:
		_stop_petting()
	elif _mouse_over:
		_start_petting()


## The pointer is over him but there is a puddle around: he just looks stinky.
func _is_put_off() -> bool:
	return _mouse_over and not pettable and is_on_floor()


func _start_petting() -> void:
	if frozen or is_washing() or not pettable:
		return
	being_petted = true
	sfx_purr.play()
	anim_play.play("pet")


func _stop_petting() -> void:
	if being_petted:
		being_petted = false
		sfx_purr.stop()
		anim_play.play("RESET")


## ---------------------------------------------------------------------------
## Cat Wash
## ---------------------------------------------------------------------------

func is_washing() -> bool:
	return _wash != Wash.NONE


## Sends him from hall_x to the Cat Wash at spot, and to exit_x afterwards. With
## resume he is already in it, e.g. after the player was in another room.
func start_washing(prop: CatWash, from_x: float, spot: Vector2, exit_x: float, resume: bool) -> void:
	_stop_petting()
	_wash_prop = prop
	_wash_spot = spot
	_wash_exit_x = exit_x
	_normal_sprite_scale = sprite.scale
	velocity = Vector2.ZERO
	$S2DStink.visible = false
	hall_x = from_x
	if resume:
		hall_x = spot.x
		position.y = spot.y
		_match_wash_art()
		_start_brushing()
	else:
		_wash = Wash.WALK_OVER
		_walk_towards(spot.x)


func _process_wash(delta: float) -> void:
	update_timers(delta)
	match _wash:
		Wash.WALK_OVER:
			position.y = move_toward(position.y, FLOOR_Y, WASH_WALK_SPEED * 3.0 * delta)
			hall_x = move_toward(hall_x, _wash_spot.x, WASH_WALK_SPEED * delta)
			if hall_x == _wash_spot.x:
				_wash = Wash.STEP_IN
				_match_wash_art()
				anim_play.play("walk_into_cat_wash") # then _start_brushing()
		Wash.STEP_IN:
			position.y = move_toward(position.y, _wash_spot.y, WASH_WALK_SPEED * delta)
		Wash.BRUSH:
			position.y = _wash_spot.y
			Global.cleanliness = minf(100.0, Global.cleanliness + Global.CAT_WASH_PER_SECOND * delta)
			_update_brush_anim()
			if Global.cleanliness >= 100.0:
				_leave_wash()
		Wash.LEAVE:
			position.y = move_toward(position.y, FLOOR_Y, WASH_WALK_SPEED * delta)
			hall_x = move_toward(hall_x, _wash_exit_x, WASH_WALK_SPEED * delta)
			if hall_x == _wash_exit_x:
				position.y = FLOOR_Y
				_wash = Wash.NONE
				current_direction = 0
				anim_play.play("RESET")
				wash_finished.emit()


func _walk_towards(x: float) -> void:
	sprite.flip_h = x > hall_x # drawn facing left
	anim_play.play("walk")


## His Cat Wash sprites are drawn to line up with the Cat Wash itself, so they
## are shown at its scale.
func _match_wash_art() -> void:
	sprite.flip_h = false
	sprite.scale = _wash_prop.scale / scale
	wash_tail.scale = sprite.scale


func _start_brushing() -> void:
	_wash = Wash.BRUSH
	_wash_prop.start_washing()
	_update_brush_anim()


## Prickly brushes until he is half clean, soft ones after that.
func _update_brush_anim() -> void:
	var wanted := "brush_0" if Global.cleanliness < WASH_ROUND_BRUSH_AT else "brush_1"
	if anim_play.assigned_animation != wanted:
		anim_play.play(wanted)
	wash_tail.visible = wanted == "brush_1" # brush_1's sprite is only his body


func _leave_wash() -> void:
	_wash = Wash.LEAVE
	_wash_prop.stop_washing()
	wash_tail.visible = false
	sprite.scale = _normal_sprite_scale
	sfx_meow_happy.play()
	_walk_towards(_wash_exit_x)


## SIGNALS
func _on_mouse_entered() -> void:
	_mouse_over = true
	_start_petting()


func _on_mouse_exited() -> void:
	_mouse_over = false
	_stop_petting()


func _on_animation_player_animation_finished(anim_name: StringName) -> void:
	match anim_name:
		"hungry":
			anim_play.play("RESET")
		"stinky":
			anim_play.play("stinky" if _is_put_off() else "RESET")
		"tired":
			anim_play.play("RESET")
		"walk_into_cat_wash":
			if _wash == Wash.STEP_IN:
				_start_brushing()
		_:
			pass
