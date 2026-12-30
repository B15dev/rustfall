extends CharacterBody3D
class_name Player

signal stats_changed
signal died
signal inventory_changed
signal toast(text)

const SPEED_WALK := 3.4
const SPEED_RUN := 6.3
const GRAVITY := 24.0
const JUMP := 7.6

var terrain: Terrain
var hud: Node
var alive := true

var health := 100.0
var hunger := 100.0
var thirst := 100.0

var inventory := {"wood": 0, "stone": 0, "fiber": 0, "berries": 0, "scrap": 0, "cloth": 0, "cooked": 0}
var equip := "fist"

var yaw := 0.0
var pitch := -0.30
var move_input := Vector2.ZERO
var look_delta := Vector2.ZERO
var action_held := false
var jump_requested := false

var pivot: Node3D
var arm: SpringArm3D
var camera: Camera3D
var model: Node3D
var anim: AnimationPlayer
var torch_light: OmniLight3D
var swing_cd := 0.0
var busy := 0.0
var hurt_flash := 0.0
var target_node: Node = null

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	model = load("res://assets/models/Knight.glb").instantiate()
	model.scale = Vector3.ONE * 0.85
	add_child(model)
	anim = model.get_node_or_null("AnimationPlayer")
	if anim:
		anim.play("Idle")
	pivot = Node3D.new()
	pivot.position = Vector3(0, 2.0, 0)
	add_child(pivot)
	arm = SpringArm3D.new()
	arm.spring_length = 8.0
	arm.margin = 0.3
	arm.collision_mask = 0
	arm.position.y = 0.35
	pivot.add_child(arm)
	camera = Camera3D.new()
	camera.fov = 74.0
	camera.far = 320.0
	arm.add_child(camera)
	torch_light = OmniLight3D.new()
	torch_light.light_color = Color(1.0, 0.72, 0.42)
	torch_light.omni_range = 10.0
	torch_light.light_energy = 2.2
	torch_light.position = Vector3(0.3, 1.2, -0.2)
	torch_light.visible = false
	add_child(torch_light)
	for n in model.find_children("*", "MeshInstance3D", true, false):
		if n.name.begins_with("1H_Sword") or n.name.begins_with("2H_Sword") or n.name.contains("Shield"):
			n.visible = false

func _physics_process(delta: float) -> void:
	if not alive:
		return
	swing_cd = maxf(0.0, swing_cd - delta)
	busy = maxf(0.0, busy - delta)
	pivot.rotation = Vector3(pitch, yaw, 0)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	var forward := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var dir := right * move_input.x + forward * (-move_input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var speed := SPEED_RUN if move_input.length() > 0.86 else SPEED_WALK
	if hunger <= 0.0 or thirst <= 0.0:
		speed *= 0.72
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if jump_requested and is_on_floor():
		velocity.y = JUMP
	jump_requested = false
	move_and_slide()
	if dir.length() > 0.08:
		var target_yaw := atan2(dir.x, dir.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, delta * 10.0)
		if busy <= 0.0:
			_play("Running_A" if move_input.length() > 0.86 else "Walking_A")
	else:
		if busy <= 0.0:
			_play("Idle")
	# survival stats
	hunger = maxf(0.0, hunger - 0.22 * delta)
	thirst = maxf(0.0, thirst - 0.30 * delta)
	if hunger <= 0.0:
		_damage(1.1 * delta, false)
	if thirst <= 0.0:
		_damage(1.8 * delta, false)
	if health < 100.0 and hunger > 60.0 and thirst > 60.0:
		health = minf(100.0, health + 0.55 * delta)
	stats_changed.emit()
	if action_held and swing_cd <= 0.0:
		_swing()
	_aim_target()

func _play(name: String) -> void:
	if anim and anim.current_animation != name:
		anim.play(name, 0.15)

func _swing() -> void:
	swing_cd = 0.5
	busy = 0.42
	if anim:
		if equip == "hatchet":
			anim.play("1H_Melee_Attack_Chop", 0.05)
		elif equip == "pickaxe":
			anim.play("2H_Melee_Attack_Chop", 0.05)
		else:
			anim.play("1H_Melee_Attack_Slice_Diagonal", 0.05)
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = 0.2
	t.timeout.connect(func():
		_apply_hit()
		t.queue_free())
	add_child(t)
	t.start()

func _apply_hit() -> void:
	var space := get_world_3d().direct_space_state
	var from := camera.global_position
	var to := from + (-camera.global_transform.basis.z) * 60.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 4 | 8)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	var col: Object = hit.collider
	var pos: Vector3 = hit.position
	if global_position.distance_to(pos) > 3.4:
		return
	if col is ResourceNode:
		col.hit(_tool_damage(), equip)
	elif col is Enemy:
		col.take_damage(_tool_damage() * 0.9, global_position)

func _tool_damage() -> float:
	match equip:
		"hatchet": return 16.0
		"pickaxe": return 16.0
		"spear": return 26.0
		"torch": return 9.0
		_: return 8.0

func _aim_target() -> void:
	var space := get_world_3d().direct_space_state
	var from := camera.global_position
	var to := from + (-camera.global_transform.basis.z) * 12.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 4 | 8)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	target_node = null
	if not hit.is_empty():
		var col: Object = hit.collider
		if global_position.distance_to(hit.position) <= 3.4:
			if col is ResourceNode and col.alive:
				target_node = col
			elif col is Enemy and not col.dead:
				target_node = col

func _damage(amount: float, flash := true) -> void:
	if not alive:
		return
	health -= amount
	if flash:
		hurt_flash = 1.0
	stats_changed.emit()
	if health <= 0.0:
		_die()

func hurt(amount: float) -> void:
	_damage(amount, true)

func heal(amount: float) -> void:
	health = minf(100.0, health + amount)
	stats_changed.emit()

func eat(amount_hunger: float) -> void:
	hunger = minf(100.0, hunger + amount_hunger)
	stats_changed.emit()

func drink(amount: float) -> void:
	thirst = minf(100.0, thirst + amount)
	stats_changed.emit()

func _die() -> void:
	alive = false
	health = 0.0
	if anim:
		anim.play("Death_A", 0.1)
	velocity = Vector3.ZERO
	action_held = false
	died.emit()

func respawn(pos: Vector3) -> void:
	alive = true
	health = 100.0
	hunger = 100.0
	thirst = 100.0
	global_position = pos
	velocity = Vector3.ZERO
	if anim:
		anim.play("Idle", 0.1)
	stats_changed.emit()

func give(item: String, amount: int) -> void:
	inventory[item] = int(inventory.get(item, 0)) + amount
	inventory_changed.emit()
	toast.emit("+%d %s" % [amount, item])

func take(item: String, amount: int) -> bool:
	if int(inventory.get(item, 0)) < amount:
		return false
	inventory[item] = int(inventory[item]) - amount
	inventory_changed.emit()
	return true

func set_equip(slot: String) -> void:
	equip = slot
	torch_light.visible = slot == "torch"
	var wielding := slot != "fist"
	for n in model.find_children("*", "MeshInstance3D", true, false):
		if n.name == "1H_Sword":
			n.visible = wielding
