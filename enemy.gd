extends CharacterBody3D
class_name Enemy

signal died(enemy)
signal struck(damage)

var player: Node3D
var hp := 60.0
var max_hp := 60.0
var gravity := 24.0
var home := Vector3.ZERO
var model: Node3D
var anim: AnimationPlayer
var dead := false
var attack_cd := 0.0
var state := "wander"
var wander_target := Vector3.ZERO
var wander_t := 0.0
var hp_fill: MeshInstance3D
var hp_w := 1.0

func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	var scene: PackedScene = load("res://assets/models/Barbarian.glb")
	model = scene.instantiate()
	model.scale = Vector3.ONE * 0.85
	add_child(model)
	anim = model.get_node_or_null("AnimationPlayer")
	if anim:
		anim.play("Idle")
	home = global_position
	wander_target = home
	_make_health_bar()

func _make_health_bar() -> void:
	var back := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 0.12)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.05, 0.05, 0.05, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	back.mesh = q
	back.position.y = 2.3
	add_child(back)
	hp_fill = MeshInstance3D.new()
	var q2 := QuadMesh.new()
	q2.size = Vector2(1.06, 0.08)
	var m2 := StandardMaterial3D.new()
	m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m2.albedo_color = Color(0.75, 0.13, 0.1)
	m2.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q2.material = m2
	hp_fill.mesh = q2
	hp_fill.position.y = 2.3
	hp_fill.position.z = 0.01
	add_child(hp_fill)

func _physics_process(delta: float) -> void:
	if dead:
		return
	if not is_on_floor():
		velocity.y -= gravity * delta
	attack_cd = maxf(0.0, attack_cd - delta)
	var to_player := Vector3.ZERO
	var dist := 999.0
	if player and player.alive:
		to_player = player.global_position - global_position
		to_player.y = 0.0
		dist = to_player.length()
	var move := Vector3.ZERO
	if dist < 17.0:
		state = "chase"
		if dist > 2.1:
			move = to_player.normalized()
		elif attack_cd <= 0.0:
			_attack()
	else:
		state = "wander"
		wander_t -= delta
		if wander_t <= 0.0:
			wander_t = randf_range(3.0, 6.0)
			var ang := randf() * TAU
			wander_target = home + Vector3(cos(ang), 0, sin(ang)) * randf_range(4.0, 14.0)
		var d := wander_target - global_position
		d.y = 0.0
		if d.length() > 1.0:
			move = d.normalized()
	var speed := 4.6 if state == "chase" else 1.7
	velocity.x = move.x * speed
	velocity.z = move.z * speed
	move_and_slide()
	if move.length() > 0.1:
		var target_yaw := atan2(move.x, move.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, delta * 8.0)
		_play("Running_A")
	else:
		_play("Idle")
	if hp_fill:
		hp_fill.visible = hp < max_hp and not dead

func _play(name: String) -> void:
	if anim == null:
		return
	if anim.current_animation == name:
		return
	anim.play(name, 0.15)

func _attack() -> void:
	attack_cd = 1.6
	if anim:
		anim.play("1H_Melee_Attack_Slice_Diagonal", 0.08)
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = 0.35
	t.timeout.connect(func():
		if dead or player == null or not player.alive:
			return
		if global_position.distance_to(player.global_position) < 2.8:
			struck.emit(9.0)
		t.queue_free())
	add_child(t)
	t.start()

func take_damage(dmg: float, from_pos: Vector3) -> void:
	if dead:
		return
	hp -= dmg
	var dir := global_position - from_pos
	dir.y = 0.0
	if dir.length() > 0.01:
		velocity += dir.normalized() * 3.0
	if hp_fill:
		hp_fill.scale.x = clampf(hp / max_hp, 0.0, 1.0)
	if hp <= 0.0:
		_die()
	else:
		if anim:
			anim.play("Hit_A", 0.05)

func _die() -> void:
	dead = true
	state = "dead"
	velocity = Vector3.ZERO
	set_deferred("collision_layer", 0)
	if anim:
		anim.play("Death_A", 0.1)
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = 2.4
	t.timeout.connect(func():
		died.emit(self)
		queue_free())
	add_child(t)
	t.start()
