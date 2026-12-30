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
const ATK_WINDUP := 0.11
const ATK_ACTIVE := 0.10
const ATK_RECOVERY := 0.20
const ATK_BUFFER := 0.16
const STA_COST := 18.0
const STA_REGEN := 22.0
const STA_DELAY := 0.6
const TRAUMA_DECAY := 1.7
const SHAKE_MAX := 0.35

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
var atk_phase := "none"
var atk_t := 0.0
var buffered := 0.0
var diag := false
var trauma := 0.0
var stamina := 100.0
var sta_hold := 0.0
var busy := 0.0
var hurt_flash := 0.0
var target_node: Node = null

func _ready() -> void:
	if OS.has_feature("web"):
		diag = str(JavaScriptBridge.eval("window.location.search", true)).contains("diag=1")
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
	trauma = maxf(0.0, trauma - TRAUMA_DECAY * delta)
	var sh := trauma * trauma
	if sh > 0.0004:
		var tt := float(Time.get_ticks_msec()) * 0.001
		camera.h_offset = sh * SHAKE_MAX * sin(tt * 37.0)
		camera.v_offset = sh * SHAKE_MAX * cos(tt * 43.0)
		camera.rotation.z = sh * 0.05 * sin(tt * 29.0)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		camera.rotation.z = 0.0
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	var forward := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var dir := right * move_input.x + forward * (-move_input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var speed := SPEED_RUN if move_input.length() > 0.86 else SPEED_WALK
	if stamina <= 0.5:
		speed *= 0.86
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
	sta_hold = maxf(0.0, sta_hold - delta)
	if sta_hold <= 0.0:
		stamina = minf(100.0, stamina + STA_REGEN * delta)
	if health < 100.0 and hunger > 60.0 and thirst > 60.0:
		health = minf(100.0, health + 0.55 * delta)
	stats_changed.emit()
	_tick_attack(delta)
	_aim_target()

func _play(name: String) -> void:
	if anim and anim.current_animation != name:
		anim.speed_scale = 1.0
		anim.play(name, 0.15)

func _tick_attack(delta: float) -> void:
	buffered = maxf(0.0, buffered - delta)
	match atk_phase:
		"none":
			if action_held or buffered > 0.0:
				_start_attack()
		"windup":
			atk_t -= delta
			if atk_t <= 0.0:
				atk_phase = "active"
				atk_t = ATK_ACTIVE
				_apply_hit()
				if diag:
					print("ATK-DIAG hit fired in active window")
		"active":
			atk_t -= delta
			if atk_t <= 0.0:
				atk_phase = "recovery"
				atk_t = ATK_RECOVERY
		"recovery":
			atk_t -= delta
			if atk_t <= 0.0:
				atk_phase = "none"
				busy = 0.0
	if action_held and atk_phase == "recovery":
		buffered = ATK_BUFFER

func _start_attack() -> void:
	if stamina < STA_COST:
		if diag:
			print("FX-DIAG stamina refused %.0f" % stamina)
		toast.emit("Too tired  -  let it come back")
		atk_phase = "recovery"
		atk_t = 0.25
		return
	stamina -= STA_COST
	sta_hold = STA_DELAY
	atk_phase = "windup"
	atk_t = ATK_WINDUP
	buffered = 0.0
	busy = ATK_WINDUP + ATK_ACTIVE + ATK_RECOVERY
	swing_cd = busy
	if anim:
		var clip := "1H_Melee_Attack_Slice_Diagonal"
		if equip == "hatchet":
			clip = "1H_Melee_Attack_Chop"
		elif equip == "pickaxe":
			clip = "2H_Melee_Attack_Chop"
		anim.play(clip, 0.05)
		var a := anim.get_animation(clip)
		if a != null and a.length > 0.01:
			anim.speed_scale = a.length / busy
	if diag:
		print("ATK-DIAG windup=%.2f active=%.2f recovery=%.2f total=%.2f" % [ATK_WINDUP, ATK_ACTIVE, ATK_RECOVERY, busy])

func add_trauma(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)
	if diag and amount >= 0.2:
		print("FX-DIAG trauma=%.2f" % trauma)

func _hitstop(dur: float) -> void:
	if diag:
		print("FX-DIAG hitstop %.3f" % dur)
	var g := get_parent()
	if g != null and g.has_method("hitstop"):
		g.hitstop(dur)

func _apply_hit() -> void:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 1.15, 0.0)
	var dir := -camera.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 4.2, 4 | 8)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	var col: Object = null
	var pos := Vector3.ZERO
	if not hit.is_empty():
		col = hit.collider
		pos = hit.position
	if col == null:
		var shape := SphereShape3D.new()
		shape.radius = 0.85
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = shape
		sq.transform = Transform3D(Basis(), from + dir * 1.5)
		sq.collision_mask = 4 | 8
		sq.exclude = [get_rid()]
		var res := space.intersect_shape(sq, 8)
		var best := 999.0
		for r in res:
			var c: Object = r.collider
			if c is ResourceNode or c is Enemy:
				var d := global_position.distance_to(c.global_position)
				if d < best and d <= 3.2:
					best = d
					col = c
					pos = c.global_position
	if col == null:
		add_trauma(0.06)
		if diag:
			print("FX-DIAG whiff nothing in reach")
		return
	if global_position.distance_to(pos) > 3.4:
		add_trauma(0.06)
		if diag:
			print("FX-DIAG whiff too far %.1f" % global_position.distance_to(pos))
		return
	if col is ResourceNode:
		col.hit(_tool_damage(), equip)
		add_trauma(0.12)
		_hitstop(0.045)
	elif col is Enemy:
		col.take_damage(_tool_damage() * 0.9, global_position)
		add_trauma(0.25)
		_hitstop(0.065)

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
	add_trauma(0.35)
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
	stamina = 100.0
	sta_hold = 0.0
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
