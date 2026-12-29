#!/bin/bash
set -e
mkdir -p assets/models tools

cat > project.godot <<'FILEEND0'
; Engine configuration file.
config_version=5

[application]
config/name="Rustfall"
run/main_scene="res://main.tscn"
config/features=PackedStringArray("4.4", "GL Compatibility")
boot_splash/bg_color=Color(0.05, 0.06, 0.07, 1)

[display]
window/size/viewport_width=1280
window/size/viewport_height=720
window/stretch/mode="disabled"

[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
anti_aliasing/quality/msaa_3d=0
environment/defaults/default_clear_color=Color(0.05,0.06,0.07,1)
FILEEND0

cat > main.tscn <<'FILEEND1'
[gd_scene load_steps=2 format=3 uid="uid://bq1x2y3z4w5v6"]

[ext_resource type="Script" path="res://game.gd" id="1_game"]

[node name="Game" type="Node3D"]
script = ExtResource("1_game")
FILEEND1

cat > export_presets.cfg <<'FILEEND2'
[preset.0]

name="Web"
platform="Web"
runnable=true
advanced_options=false
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter=""
exclude_filter="build/*, dump.gd, devshots.gd"
export_path="build/index.html"
patches=PackedStringArray()
encryption_include_filters=""
encryption_exclude_filters=""
seed=0
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.0.options]

custom_template/debug=""
custom_template/release=""
variant/extensions_support=false
variant/thread_support=false
vram_texture_compression/for_desktop=false
vram_texture_compression/for_mobile=false
html/export_icon=true
html/custom_html_shell=""
html/head_include=""
html/canvas_resize_policy=2
html/focus_canvas_on_start=true
html/experimental_virtual_keyboard=false
progressive_web_app/enabled=false
FILEEND2

cat > game.gd <<'FILEEND3'
extends Node3D

var terrain: Terrain
var player: Player
var hud: HUD
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var rng := RandomNumberGenerator.new()
var time_of_day := 0.16
var day := 1
const DAY_LENGTH := 520.0

var recipes := [
	{"id": "hatchet", "name": "HATCHET", "cost": {"wood": 30, "stone": 15}},
	{"id": "pickaxe", "name": "PICKAXE", "cost": {"wood": 25, "stone": 20}},
	{"id": "spear", "name": "SPEAR", "cost": {"wood": 20, "stone": 5, "fiber": 2}},
	{"id": "torch", "name": "TORCH", "cost": {"wood": 5, "fiber": 2}},
	{"id": "campfire", "name": "CAMPFIRE", "cost": {"wood": 40, "stone": 20}},
	{"id": "bandage", "name": "BANDAGE", "cost": {"fiber": 12}}
]

func _ready() -> void:
	rng.seed = 20261230
	_setup_env()
	terrain = Terrain.new()
	terrain.name = "Terrain"
	add_child(terrain)
	if not "--nowater" in OS.get_cmdline_user_args():
		_setup_water()
	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.terrain = terrain
	player.died.connect(_on_died)
	_place_player()
	_scatter()
	_spawn_enemies()
	_spawn_props()
	hud = HUD.new()
	hud.game = self
	hud.player = player
	add_child(hud)
	player.toast.connect(hud.say)
	print("TERRAIN CHILD AABB ", terrain.get_child(0).get_aabb() if terrain.get_child_count() > 0 else "none")
	if "--shots" in OS.get_cmdline_user_args():
		var d = load("res://devshots.gd").new()
		add_child(d)

func _setup_env() -> void:
	world_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.30, 0.47, 0.72)
	sky_mat.sky_horizon_color = Color(0.72, 0.76, 0.78)
	sky_mat.ground_bottom_color = Color(0.18, 0.20, 0.20)
	sky_mat.ground_horizon_color = Color(0.62, 0.66, 0.66)
	sky_mat.sun_angle_max = 24.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 5.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.68, 0.72)
	env.fog_density = 0.004
	env.fog_sky_affect = 0.25
	world_env.environment = env
	add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 34.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = 0.06
	sun.light_energy = 1.2
	add_child(sun)

func _setup_water() -> void:
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(700, 700)
	water.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.10, 0.26, 0.31, 0.86)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.08
	mat.metallic = 0.35
	mat.metallic_specular = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	water.material_override = mat
	water.position.y = 0.0
	water.name = "Water"
	add_child(water)

func _place_player() -> void:
	var best := Vector3(0, 6, 0)
	for i in range(400):
		var a := rng.randf() * TAU
		var r := rng.randf_range(2.0, 46.0)
		var x := cos(a) * r
		var z := sin(a) * r
		var h := terrain.height_at(x, z)
		if h > 1.8 and h < 9.0:
			best = Vector3(x, h + 1.4, z)
			break
	player.global_position = best

func _no_shadow(n: Node) -> void:
	if n is GeometryInstance3D:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadow(c)

func _make_resource(cfg: Dictionary, pos: Vector3) -> ResourceNode:
	var n := ResourceNode.new()
	n.configure(cfg)
	n.position = pos
	add_child(n)
	n.gathered.connect(_on_gathered)
	_no_shadow(n)
	return n

func _scatter() -> void:
	var tree_cfg := {"kind": "tree", "item": "wood", "hp": 60.0, "respawn": 90.0, "radius": 0.55, "height": 3.2, "color": Color(0.45, 0.32, 0.18)}
	var tree_models := ["tree_single_A", "tree_single_B", "trees_A_medium", "trees_A_large"]
	for i in range(95):
		var p := _rand_point(6.0, 150.0, 1.6)
		if p == Vector3.INF:
			continue
		var cfg := tree_cfg.duplicate()
		cfg.model = "res://assets/models/%s.glb" % tree_models[i % tree_models.size()]
		cfg.scale = rng.randf_range(5.0, 7.5)
		cfg.height = 3.0 * cfg.scale / 3.0
		_make_resource(cfg, p)
	var rock_cfg := {"kind": "rock", "item": "stone", "hp": 75.0, "respawn": 95.0, "radius": 0.7, "height": 1.4, "color": Color(0.5, 0.5, 0.48)}
	var rock_models := ["rock_single_A", "rock_single_C", "rock_single_E"]
	for i in range(45):
		var p := _rand_point(4.0, 145.0, 0.6)
		if p == Vector3.INF:
			continue
		var cfg := rock_cfg.duplicate()
		cfg.model = "res://assets/models/%s.glb" % rock_models[i % rock_models.size()]
		cfg.scale = rng.randf_range(2.6, 4.6)
		_make_resource(cfg, p)
	var bush_cfg := {"kind": "bush", "item": "fiber", "hp": 30.0, "respawn": 60.0, "radius": 0.6, "height": 1.2, "color": Color(0.3, 0.45, 0.2)}
	for i in range(50):
		var p := _rand_point(3.0, 130.0, 1.2)
		if p == Vector3.INF:
			continue
		var cfg := bush_cfg.duplicate()
		cfg.model = "res://assets/models/trees_A_small.glb"
		cfg.scale = rng.randf_range(1.4, 2.2)
		_make_resource(cfg, p)
	var crate_cfg := {"kind": "crate", "item": "scrap", "hp": 40.0, "respawn": 120.0, "radius": 0.5, "height": 0.9, "color": Color(0.55, 0.45, 0.3)}
	for i in range(22):
		var p := _rand_point(8.0, 120.0, 1.4)
		if p == Vector3.INF:
			continue
		var cfg := crate_cfg.duplicate()
		cfg.model = "res://assets/models/crate_open.glb" if i % 2 == 0 else "res://assets/models/crates_stacked.glb"
		cfg.scale = rng.randf_range(3.4, 4.6)
		_make_resource(cfg, p)

func _rand_point(min_r: float, max_r: float, min_h: float) -> Vector3:
	for i in range(40):
		var a := rng.randf() * TAU
		var r := rng.randf_range(min_r, max_r)
		var x := cos(a) * r
		var z := sin(a) * r
		var h := terrain.height_at(x, z)
		if h < min_h or h > 24.0:
			continue
		if player and Vector2(x - player.global_position.x, z - player.global_position.z).length() < 13.0:
			continue
		return Vector3(x, h - 0.1, z)
	return Vector3.INF

func _spawn_enemies() -> void:
	for i in range(4):
		var p := _rand_point(26.0, 80.0, 2.0)
		if p == Vector3.INF:
			continue
		var e := Enemy.new()
		e.player = player
		add_child(e)
		e.global_position = p + Vector3(0, 0.4, 0)
		e.struck.connect(func(dmg): player.hurt(dmg))
		e.died.connect(_on_enemy_died)

func _spawn_props() -> void:
	for i in range(7):
		var p := _rand_point(10.0, 60.0, 1.0)
		if p == Vector3.INF:
			continue
		var b := RigidBody3D.new()
		b.mass = 18.0
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.34
		cyl.height = 0.8
		cs.shape = cyl
		b.add_child(cs)
		var mps: PackedScene = load("res://assets/models/barrel.glb")
		var m: Node3D = mps.instantiate()
		m.scale = Vector3.ONE * 3.2
		b.add_child(m)
		b.position = p + Vector3(0, 1.2, 0)
		add_child(b)
		_no_shadow(b)

func _on_gathered(node, item: String, amount: int) -> void:
	player.give(item, amount)

func _on_enemy_died(e) -> void:
	player.give("scrap", rng.randi_range(2, 5))
	player.give("cloth", rng.randi_range(1, 3))

func _on_died() -> void:
	pass

func respawn_player() -> void:
	_place_player()
	player.respawn(player.global_position)

func can_craft(r: Dictionary) -> bool:
	for k in r.cost.keys():
		if int(player.inventory.get(k, 0)) < int(r.cost[k]):
			return false
	return true

func cost_text(r: Dictionary) -> String:
	var parts := []
	for k in r.cost.keys():
		parts.append("%d %s" % [int(r.cost[k]), k])
	return "  ".join(parts)

func craft(id: String) -> void:
	for r in recipes:
		if r.id != id:
			continue
		if not can_craft(r):
			hud.say("Not enough materials")
			return
		for k in r.cost.keys():
			player.take(k, int(r.cost[k]))
		match id:
			"campfire":
				var f := Campfire.new()
				var fwd := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
				var pos := player.global_position + fwd * 1.8
				pos.y = terrain.height_at(pos.x, pos.z)
				add_child(f)
				f.global_position = pos
				hud.say("Campfire placed")
			"bandage":
				player.heal(40.0)
				hud.say("Bandaged  +40 health")
			_:
				player.set_equip(id)
				hud.say("Crafted %s" % r.name)
		hud.refresh_craft()
		return

func _process(delta: float) -> void:
	var prev := time_of_day
	time_of_day = fmod(time_of_day + delta / DAY_LENGTH, 1.0)
	if time_of_day < prev:
		day += 1
	var elev := sin(time_of_day * TAU)
	var day := clampf(elev * 1.8 + 0.35, 0.0, 1.0)
	sun.rotation_degrees = Vector3(-elev * 78.0 - 8.0, 42.0, 0.0)
	sun.light_energy = maxf(0.0, elev) * 1.5
	sun.light_color = Color(1.0, 0.95, 0.85).lerp(Color(1.0, 0.62, 0.35), clampf(1.0 - elev * 2.5, 0.0, 1.0))
	world_env.environment.ambient_light_energy = lerpf(0.16, 0.95, day)
	sky_mat.sky_top_color = Color(0.03, 0.04, 0.08).lerp(Color(0.30, 0.47, 0.72), day)
	sky_mat.sky_horizon_color = Color(0.06, 0.07, 0.11).lerp(Color(0.72, 0.76, 0.78), day)
	sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.03).lerp(Color(0.18, 0.20, 0.20), day)
	sky_mat.ground_horizon_color = Color(0.05, 0.06, 0.08).lerp(Color(0.62, 0.66, 0.66), day)
	world_env.environment.fog_light_color = Color(0.04, 0.05, 0.08).lerp(Color(0.62, 0.68, 0.72), day)
FILEEND3

cat > terrain.gd <<'FILEEND4'
extends Node3D
class_name Terrain

const SIZE := 320.0
const RES := 128
const WATER_LEVEL := 0.0

var heights := PackedFloat32Array()
var cell := SIZE / RES
var noise := FastNoiseLite.new()

func _ready() -> void:
	generate()

func generate() -> void:
	noise.seed = 20261230
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.0055
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.5
	var w := RES + 1
	heights.resize(w * w)
	for j in range(w):
		for i in range(w):
			var x := -SIZE * 0.5 + i * cell
			var z := -SIZE * 0.5 + j * cell
			var r := sqrt(x * x + z * z) / (SIZE * 0.5)
			var f := 1.0 - smoothstep(0.52, 0.95, r)
			var v := noise.get_noise_2d(x, z) * 0.5 + 0.5
			v = pow(v, 1.1)
			var base := 3.0 + v * 30.0
			var h := base * f - 15.0 * (1.0 - f)
			heights[j * w + i] = h
	_build_mesh()

func height_at(x: float, z: float) -> float:
	var w := RES + 1
	var fx := (x + SIZE * 0.5) / cell
	var fz := (z + SIZE * 0.5) / cell
	if fx < 0.0 or fz < 0.0 or fx >= RES or fz >= RES:
		return -6.0
	var i := int(floor(fx))
	var j := int(floor(fz))
	var tx := fx - float(i)
	var tz := fz - float(j)
	var h00 := heights[j * w + i]
	var h10 := heights[j * w + i + 1]
	var h01 := heights[(j + 1) * w + i]
	var h11 := heights[(j + 1) * w + i + 1]
	return lerp(lerp(h00, h10, tx), lerp(h01, h11, tx), tz)

func normal_at(x: float, z: float) -> Vector3:
	var d := 1.0
	var hl := height_at(x - d, z)
	var hr := height_at(x + d, z)
	var hd := height_at(x, z - d)
	var hu := height_at(x, z + d)
	return Vector3(hl - hr, 2.0 * d, hd - hu).normalized()

func is_water(x: float, z: float) -> bool:
	return height_at(x, z) < WATER_LEVEL

func _build_mesh() -> void:
	var w := RES + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(RES):
		for i in range(RES):
			var v00 := _vert(i, j)
			var v10 := _vert(i + 1, j)
			var v01 := _vert(i, j + 1)
			var v11 := _vert(i + 1, j + 1)
			_tri(st, v00, v11, v01)
			_tri(st, v00, v10, v11)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	body.collision_layer = 1
	add_child(body)

func _tri(st: SurfaceTool, a: Array, b: Array, c: Array) -> void:
	for v in [a, b, c]:
		st.set_color(v[3])
		st.add_vertex(v[0])

func _vert(i: int, j: int) -> Array:
	var w := RES + 1
	var x := -SIZE * 0.5 + i * cell
	var z := -SIZE * 0.5 + j * cell
	var h := heights[j * w + i]
	var col := _color_for(i, j, h)
	return [Vector3(x, h, z), null, null, col]

func _color_for(i: int, j: int, h: float) -> Color:
	var w := RES + 1
	var ii := clampi(i, 0, w - 2)
	var jj := clampi(j, 0, w - 2)
	var dx := absf(heights[jj * w + ii + 1] - heights[jj * w + ii]) / cell
	var dz := absf(heights[(jj + 1) * w + ii] - heights[jj * w + ii]) / cell
	var slope := maxf(dx, dz)
	var sand := Color(0.76, 0.70, 0.52)
	var grass_a := Color(0.30, 0.44, 0.20)
	var grass_b := Color(0.44, 0.55, 0.26)
	var rock := Color(0.38, 0.37, 0.35)
	var t := clampf((h - 1.0) / 2.5, 0.0, 1.0)
	var c := grass_a.lerp(grass_b, noise.get_noise_2d(h * 90.0, h * 70.0) * 0.5 + 0.5)
	c = sand.lerp(c, t)
	var rock_t := clampf((slope - 1.35) * 1.1 + (h - 19.0) * 0.18, 0.0, 1.0)
	c = c.lerp(rock, rock_t)
	return c
FILEEND4

cat > player.gd <<'FILEEND5'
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
FILEEND5

cat > enemy.gd <<'FILEEND6'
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
FILEEND6

cat > res_node.gd <<'FILEEND7'
extends StaticBody3D
class_name ResourceNode

signal gathered(node, item, amount)

var kind := "tree"
var hp := 100.0
var max_hp := 100.0
var item := "wood"
var respawn_time := 80.0
var alive := true
var model: Node3D
var chips: CPUParticles3D
var chip_color := Color(0.6, 0.45, 0.25)
var _respawn_timer: Timer

func configure(cfg: Dictionary) -> void:
	kind = cfg.kind
	item = cfg.item
	max_hp = cfg.hp
	hp = max_hp
	respawn_time = cfg.get("respawn", 80.0)
	chip_color = cfg.get("color", Color(0.6, 0.45, 0.25))
	var scene: PackedScene = load(cfg.model)
	model = scene.instantiate()
	var s: float = cfg.get("scale", 1.0)
	model.scale = Vector3.ONE * s
	add_child(model)
	var h: float = cfg.get("height", 2.0)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = cfg.get("radius", 0.5)
	cyl.height = h
	cs.shape = cyl
	cs.position.y = h * 0.5
	add_child(cs)
	collision_layer = 4
	collision_mask = 0
	chips = CPUParticles3D.new()
	chips.emitting = false
	chips.amount = 10
	chips.lifetime = 0.7
	chips.one_shot = true
	chips.explosiveness = 0.9
	chips.direction = Vector3(0, 1, 0)
	chips.spread = 70.0
	chips.initial_velocity_min = 1.5
	chips.initial_velocity_max = 4.0
	chips.gravity = Vector3(0, -9.0, 0)
	chips.scale_amount_min = 0.06
	chips.scale_amount_max = 0.14
	var m := StandardMaterial3D.new()
	m.albedo_color = chip_color
	m.vertex_color_use_as_albedo = true
	var q := BoxMesh.new()
	q.size = Vector3(0.1, 0.1, 0.1)
	q.material = m
	chips.mesh = q
	chips.position.y = h * 0.5
	add_child(chips)
	_respawn_timer = Timer.new()
	_respawn_timer.one_shot = true
	_respawn_timer.timeout.connect(_respawn)
	add_child(_respawn_timer)

func hit(dmg: float, tool: String) -> bool:
	if not alive:
		return false
	var mult := 1.0
	if kind == "tree":
		mult = 3.0 if tool == "hatchet" else (0.3 if tool == "pickaxe" else 0.7)
	elif kind == "rock":
		mult = 3.0 if tool == "pickaxe" else (0.3 if tool == "hatchet" else 0.6)
	elif kind == "bush":
		mult = 2.0 if tool != "pickaxe" else 0.4
	else:
		mult = 1.5
	hp -= dmg * mult
	var amount := 1
	if mult >= 2.5:
		amount = 2
	gathered.emit(self, item, amount)
	_feedback()
	if hp <= 0.0:
		_deplete()
		return true
	return false

func _feedback() -> void:
	chips.restart()
	chips.emitting = true
	var tw := create_tween()
	var base := model.position
	tw.tween_property(model, "position", base + Vector3(randf_range(-0.06, 0.06), 0.04, randf_range(-0.06, 0.06)), 0.05)
	tw.tween_property(model, "position", base, 0.12)

func _deplete() -> void:
	alive = false
	model.visible = false
	set_deferred("collision_layer", 0)
	gathered.emit(self, item, 3)
	_respawn_timer.start(respawn_time)

func _respawn() -> void:
	hp = max_hp
	alive = true
	model.visible = true
	set_deferred("collision_layer", 4)
FILEEND7

cat > hud.gd <<'FILEEND8'
extends CanvasLayer
class_name HUD

var game: Node
var player: Player
var root: Control

var hp_fill: ColorRect
var hunger_fill: ColorRect
var thirst_fill: ColorRect
var res_labels := {}
var toast: Label
var toast_t := 0.0
var prompt: Label
var vignette: ColorRect
var hotbar_panels := []
var hotbar_names := ["fist", "hatchet", "pickaxe", "spear", "torch"]
var hotbar_labels := ["FIST", "AXE", "PICK", "SPEAR", "TORCH"]

var action_rect := Rect2()
var jump_rect := Rect2()
var craft_rect := Rect2()
var slot_rects := []
var craft_panel: Panel
var craft_rows := []
var death_panel: Panel
var help_label: Label
var help_t := 12.0

var joy_id := -1
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO
var joy_base: ColorRect
var joy_knob: ColorRect
var look_id := -1
var look_last := Vector2.ZERO
var touch_mode := false
var held_action := false
var joy_radius := 92.0
var action_panel: Panel
var jump_panel: Panel
var craft_btn: Panel
var day_label: Label
var title_label: Label
var title_t := 0.0
var font_items: Array = []
var bar_w := 208.0
var ui_u := 1.0

func _ready() -> void:
	layer = 2
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build()
	_layout()
	get_viewport().size_changed.connect(_layout)

func _sb(color: Color, radius := 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	return sb

func _panel(parent: Node, color: Color, radius := 8) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", _sb(color, radius))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p

func _label(parent: Node, text: String, size: int, color := Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	font_items.append([l, size])
	return l

func _build() -> void:
	vignette = ColorRect.new()
	vignette.color = Color(0.6, 0.05, 0.05, 0.0)
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vignette)

	var stats := _panel(root, Color(0.05, 0.06, 0.07, 0.55), 10)
	stats.name = "Stats"
	_label(stats, "HEALTH", 11, Color(0.85, 0.85, 0.85)).name = "HPLabel"
	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0.15, 0.15, 0.16, 0.9)
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bg.name = "HPBg"
	stats.add_child(hp_bg)
	hp_fill = ColorRect.new()
	hp_fill.color = Color(0.78, 0.16, 0.14)
	hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_fill.name = "HPFill"
	stats.add_child(hp_fill)
	var hunger_bg := ColorRect.new()
	hunger_bg.color = Color(0.15, 0.15, 0.16, 0.9)
	hunger_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hunger_bg.name = "HungerBg"
	stats.add_child(hunger_bg)
	hunger_fill = ColorRect.new()
	hunger_fill.color = Color(0.83, 0.55, 0.16)
	hunger_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hunger_fill.name = "HungerFill"
	stats.add_child(hunger_fill)
	var thirst_bg := ColorRect.new()
	thirst_bg.color = Color(0.15, 0.15, 0.16, 0.9)
	thirst_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thirst_bg.name = "ThirstBg"
	stats.add_child(thirst_bg)
	thirst_fill = ColorRect.new()
	thirst_fill.color = Color(0.24, 0.55, 0.80)
	thirst_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thirst_fill.name = "ThirstFill"
	stats.add_child(thirst_fill)

	var res := _panel(root, Color(0.05, 0.06, 0.07, 0.5), 10)
	res.name = "Resources"
	for i in range(6):
		var l := _label(res, "", 13, Color(0.92, 0.90, 0.86))
		l.name = "R%d" % i
		res_labels[i] = l

	prompt = _label(root, "", 15, Color(0.95, 0.93, 0.88))
	prompt.name = "Prompt"

	toast = _label(root, "", 17, Color(1, 0.92, 0.72))
	toast.name = "Toast"

	joy_base = ColorRect.new()
	joy_base.color = Color(1, 1, 1, 0.09)
	joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_base.name = "JoyBase"
	root.add_child(joy_base)
	joy_knob = ColorRect.new()
	joy_knob.color = Color(1, 1, 1, 0.22)
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_knob.name = "JoyKnob"
	root.add_child(joy_knob)

	for i in range(5):
		var p := _panel(root, Color(0.08, 0.09, 0.10, 0.62), 8)
		p.name = "Slot%d" % i
		var l := _label(p, hotbar_labels[i], 11, Color(0.85, 0.85, 0.85))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		hotbar_panels.append(p)
		hotbar_labels[i] = l

	help_label = _label(root, "", 12, Color(0.75, 0.75, 0.72))
	help_label.name = "Help"

	action_panel = _panel(root, Color(0.85, 0.82, 0.72, 0.20), 58)
	action_panel.name = "ActionBtn"
	var al := _label(action_panel, "HIT", 22, Color(1, 0.97, 0.9))
	al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	al.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	al.set_anchors_preset(Control.PRESET_FULL_RECT)
	jump_panel = _panel(root, Color(0.85, 0.82, 0.72, 0.16), 39)
	jump_panel.name = "JumpBtn"
	var jl := _label(jump_panel, "JUMP", 13, Color(1, 0.97, 0.9))
	jl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	jl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	jl.set_anchors_preset(Control.PRESET_FULL_RECT)
	craft_btn = _panel(root, Color(0.85, 0.82, 0.72, 0.16), 10)
	craft_btn.name = "CraftBtn"
	var cl := _label(craft_btn, "CRAFT", 15, Color(1, 0.97, 0.9))
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cl.set_anchors_preset(Control.PRESET_FULL_RECT)
	day_label = _label(root, "DAY 1", 14, Color(0.95, 0.93, 0.88))
	day_label.name = "DayLabel"
	day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label = _label(root, "RUSTFALL", 40, Color(0.97, 0.95, 0.9))
	title_label.name = "TitleLabel"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_t = 4.5
	_build_craft()
	_build_death()

func _build_craft() -> void:
	craft_panel = _panel(root, Color(0.06, 0.07, 0.08, 0.94), 14)
	craft_panel.name = "CraftPanel"
	craft_panel.visible = false
	_label(craft_panel, "CRAFTING", 22, Color(0.95, 0.93, 0.88)).name = "Title"
	var close := _label(craft_panel, "CLOSE", 14, Color(0.85, 0.7, 0.4))
	close.name = "Close"
	close.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _build_death() -> void:
	death_panel = _panel(root, Color(0.03, 0.03, 0.03, 0.82), 0)
	death_panel.name = "DeathPanel"
	death_panel.visible = false
	var t := _label(death_panel, "YOU DIED", 46, Color(0.85, 0.2, 0.16))
	t.name = "Title"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var s := _label(death_panel, "Tap to respawn on the shore", 16, Color(0.9, 0.9, 0.88))
	s.name = "Sub"
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func ui_scale() -> float:
	var vs := get_viewport().get_visible_rect().size
	return clampf(minf(vs.x, vs.y) / 430.0, 1.0, 3.0)

func _layout() -> void:
	if root == null:
		return
	var vs := get_viewport().get_visible_rect().size
	var w := vs.x
	var h := vs.y
	var u := ui_scale()
	ui_u = u
	for it in font_items:
		it[0].add_theme_font_size_override("font_size", int(round(float(it[1]) * u)))
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	var stats := root.get_node("Stats")
	stats.position = Vector2(16, 14) * u
	stats.size = Vector2(228, 78) * u
	stats.get_node("HPLabel").position = Vector2(10, 6) * u
	bar_w = 208.0 * u
	for pair in [["HPBg", 24], ["HungerBg", 40], ["ThirstBg", 56]]:
		var n: ColorRect = stats.get_node(pair[0])
		n.position = Vector2(10, pair[1]) * u
		n.size = Vector2(bar_w, 9 * u)
	hp_fill.position = Vector2(10, 24) * u
	hp_fill.size = Vector2(bar_w, 9 * u)
	hunger_fill.position = Vector2(10, 40) * u
	hunger_fill.size = Vector2(bar_w, 9 * u)
	thirst_fill.position = Vector2(10, 56) * u
	thirst_fill.size = Vector2(bar_w, 9 * u)
	var res := root.get_node("Resources")
	res.size = Vector2(170, 132) * u
	res.position = Vector2(w - res.size.x - 16 * u, 86 * u)
	for i in range(6):
		res_labels[i].position = Vector2(12, 8 + i * 20) * u
	prompt.position = Vector2(w * 0.5 - 150 * u, h - 178 * u)
	prompt.size = Vector2(300 * u, 22 * u)
	toast.position = Vector2(w * 0.5 - 160 * u, h - 218 * u)
	toast.size = Vector2(320 * u, 26 * u)
	help_label.position = Vector2(16 * u, h - 26 * u)
	help_label.size = Vector2(w - 32 * u, 18 * u)
	var slot_w := 64.0 * u
	var gap := 6.0 * u
	var total := slot_w * 5 + gap * 4
	slot_rects.clear()
	for i in range(5):
		var x := w * 0.5 - total * 0.5 + i * (slot_w + gap)
		var y := h - slot_w - 26 * u
		hotbar_panels[i].position = Vector2(x, y)
		hotbar_panels[i].size = Vector2(slot_w, slot_w)
		slot_rects.append(Rect2(x, y, slot_w, slot_w))
	action_rect = Rect2(w - 168 * u, h - 168 * u, 124 * u, 124 * u)
	jump_rect = Rect2(w - 190 * u, h - 282 * u, 84 * u, 84 * u)
	craft_rect = Rect2(w - 166 * u, 22 * u, 128 * u, 50 * u)
	action_panel.position = action_rect.position
	action_panel.size = action_rect.size
	jump_panel.position = jump_rect.position
	jump_panel.size = jump_rect.size
	craft_btn.position = craft_rect.position
	craft_btn.size = craft_rect.size
	day_label.position = Vector2(16 * u + 150 * u, 6 * u)
	day_label.size = Vector2(90 * u, 20 * u)
	day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title_label.position = Vector2(0, h * 0.3)
	title_label.size = Vector2(w, 60 * u)
	craft_panel.size = Vector2(minf(560 * u, w - 40 * u), minf(470 * u, h - 80 * u))
	craft_panel.position = Vector2((w - craft_panel.size.x) * 0.5, (h - craft_panel.size.y) * 0.5)
	craft_panel.get_node("Title").position = Vector2(24, 16) * u
	craft_panel.get_node("Close").position = Vector2(craft_panel.size.x - 110 * u, 22 * u)
	craft_panel.get_node("Close").size = Vector2(90 * u, 22 * u)
	death_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	death_panel.size = vs
	death_panel.position = Vector2.ZERO
	death_panel.get_node("Title").position = Vector2(0, h * 0.38)
	death_panel.get_node("Title").size = Vector2(w, 70 * u)
	death_panel.get_node("Sub").position = Vector2(0, h * 0.38 + 78 * u)
	death_panel.get_node("Sub").size = Vector2(w, 30 * u)
	joy_radius = 96.0 * u
	joy_base.position = Vector2(24 * u, h - 250 * u)
	joy_base.size = Vector2(150, 150) * u
	joy_knob.size = Vector2(48, 48) * u
	_layout_craft_rows()

func _layout_craft_rows() -> void:
	if game == null:
		return
	var recipes: Array = game.recipes
	var u := ui_u
	var y := 58.0 * u
	for i in range(mini(recipes.size(), craft_rows.size())):
		var row: Control = craft_rows[i]
		row.position = Vector2(20 * u, y)
		row.size = Vector2(craft_panel.size.x - 40 * u, 38 * u)
		row.add_theme_font_size_override("font_size", int(round(15.0 * u)))
		y += 44.0 * u

func refresh_craft() -> void:
	for c in craft_panel.get_children():
		if c is Button:
			c.queue_free()
	craft_rows.clear()
	if game == null:
		return
	var recipes: Array = game.recipes
	for i in range(recipes.size()):
		var r: Dictionary = recipes[i]
		var b := Button.new()
		b.text = "  %s" % r.name
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 14)
		var can: bool = game.can_craft(r)
		b.disabled = not can
		var cost: String = game.cost_text(r)
		b.text = "  %s    %s" % [r.name, cost]
		b.pressed.connect(game.craft.bind(r.id))
		craft_panel.add_child(b)
		craft_rows.append(b)
	_layout_craft_rows()

func show_craft(open: bool) -> void:
	craft_panel.visible = open
	if open:
		refresh_craft()

func _process(delta: float) -> void:
	if player == null:
		return
	var vs := get_viewport().get_visible_rect().size
	hp_fill.size.x = bar_w * clampf(player.health / 100.0, 0, 1)
	hunger_fill.size.x = bar_w * clampf(player.hunger / 100.0, 0, 1)
	thirst_fill.size.x = bar_w * clampf(player.thirst / 100.0, 0, 1)
	var keys := ["wood", "stone", "fiber", "berries", "scrap", "cloth"]
	for i in range(6):
		res_labels[i].text = "%-8s %d" % [keys[i].to_upper(), int(player.inventory.get(keys[i], 0))]
	for i in range(5):
		var on: bool = player.equip == hotbar_names[i]
		hotbar_panels[i].add_theme_stylebox_override("panel", _sb(Color(0.55, 0.42, 0.16, 0.85) if on else Color(0.08, 0.09, 0.10, 0.62), 8))
	if player.target_node != null:
		var n = player.target_node
		if n is ResourceNode:
			prompt.text = "HOLD HIT TO GATHER  %s" % n.kind.to_upper()
		else:
			prompt.text = "RAIDER  -  ATTACK"
	else:
		prompt.text = ""
	if toast_t > 0.0:
		toast_t -= delta
		toast.modulate.a = clampf(toast_t, 0.0, 1.0)
	else:
		toast.text = ""
	vignette.color.a = clampf(player.hurt_flash, 0.0, 1.0) * 0.5
	player.hurt_flash = maxf(0.0, player.hurt_flash - delta * 2.5)
	help_t -= delta
	help_label.text = "" if help_t <= 0.0 else "Drag left side to move  -  drag right side to look  -  hold HIT to gather  -  keys WASD/E/C on desktop"
	death_panel.visible = not player.alive
	if title_t > 0.0:
		title_t -= delta
		title_label.modulate.a = clampf(title_t / 1.2, 0.0, 1.0)
		title_label.visible = title_t > 0.0
	else:
		title_label.visible = false
	day_label.text = "DAY %d" % int(game.day)
	# joystick visual
	if joy_id >= 0:
		joy_base.visible = true
		joy_knob.visible = true
		joy_base.position = joy_origin - Vector2(joy_radius, joy_radius)
		joy_base.size = Vector2(joy_radius * 2, joy_radius * 2)
		joy_knob.position = joy_origin + joy_vec * joy_radius - Vector2(24, 24)
		joy_knob.size = Vector2(48, 48)
	else:
		joy_base.visible = false
		joy_knob.visible = false

func say(text: String) -> void:
	toast.text = text
	toast_t = 1.6
	toast.modulate.a = 1.0

func _input(event: InputEvent) -> void:
	if player == null:
		return
	if event is InputEventScreenTouch:
		touch_mode = true
		_pointer(event.index, event.position, event.pressed)
		return
	if event is InputEventScreenDrag:
		touch_mode = true
		_drag(event.index, event.position)
		return
	if touch_mode:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pointer(0, event.position, event.pressed)
	elif event is InputEventMouseMotion and look_id == 0:
		_drag(0, event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event.keycode)

func _key(k: int) -> void:
	match k:
		KEY_SPACE: player.jump_requested = true
		KEY_1: player.set_equip("fist")
		KEY_2: player.set_equip("hatchet")
		KEY_3: player.set_equip("pickaxe")
		KEY_4: player.set_equip("spear")
		KEY_5: player.set_equip("torch")
		KEY_C: show_craft(not craft_panel.visible)
		KEY_ESCAPE: show_craft(false)

func _pointer(id: int, pos: Vector2, pressed: bool) -> void:
	if not pressed:
		if id == joy_id:
			joy_id = -1
			joy_vec = Vector2.ZERO
			player.move_input = Vector2.ZERO
		if id == look_id:
			look_id = -1
		if _action_pointer == id:
			_action_pointer = -1
			held_action = false
			player.action_held = false
		return
	if death_panel.visible:
		game.respawn_player()
		return
	if craft_panel.visible:
		var cp := craft_panel.get_global_rect()
		var close_rect := Rect2(cp.position + Vector2(cp.size.x - 110, 10), Vector2(100, 36))
		if close_rect.has_point(pos) or not cp.grow(0).has_point(pos):
			show_craft(false)
		return
	if action_rect.has_point(pos):
		_action_pointer = id
		held_action = true
		player.action_held = true
		return
	if jump_rect.has_point(pos):
		player.jump_requested = true
		return
	if craft_rect.has_point(pos):
		show_craft(true)
		return
	for i in range(5):
		if slot_rects[i].has_point(pos):
			player.set_equip(hotbar_names[i])
			return
	if pos.x < get_viewport().get_visible_rect().size.x * 0.5:
		joy_id = id
		joy_origin = pos
		joy_vec = Vector2.ZERO
		player.move_input = Vector2.ZERO
	else:
		look_id = id
		look_last = pos

var _action_pointer := -1

func _drag(id: int, pos: Vector2) -> void:
	if id == joy_id:
		var d := pos - joy_origin
		if d.length() > joy_radius:
			d = d.normalized() * joy_radius
		joy_vec = d / joy_radius
		player.move_input = joy_vec
	elif id == look_id:
		var delta := pos - look_last
		look_last = pos
		player.yaw -= delta.x * 0.0055
		player.pitch = clampf(player.pitch - delta.y * 0.0045, -1.05, 0.55)
FILEEND8

cat > campfire.gd <<'FILEEND9'
extends StaticBody3D
class_name Campfire

var light: OmniLight3D
var fire: CPUParticles3D

func _ready() -> void:
	collision_layer = 16
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.7
	cyl.height = 1.2
	cs.shape = cyl
	cs.position.y = 0.6
	add_child(cs)
	var wps: PackedScene = load("res://assets/models/trunk_large_A.glb")
	var wood: Node3D = wps.instantiate()
	wood.scale = Vector3.ONE * 0.5
	add_child(wood)
	var sps: PackedScene = load("res://assets/models/rubble_large.glb")
	var stone: Node3D = sps.instantiate()
	stone.scale = Vector3.ONE * 0.55
	stone.position.y = -0.1
	add_child(stone)
	fire = CPUParticles3D.new()
	fire.amount = 28
	fire.lifetime = 0.85
	fire.position.y = 0.25
	fire.direction = Vector3(0, 1, 0)
	fire.spread = 18.0
	fire.initial_velocity_min = 0.6
	fire.initial_velocity_max = 1.6
	fire.gravity = Vector3(0, 1.2, 0)
	fire.scale_amount_min = 0.18
	fire.scale_amount_max = 0.42
	fire.color = Color(1.0, 0.55, 0.15)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.35, 0.35)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(1.0, 0.6, 0.2)
	mesh.material = m
	fire.mesh = mesh
	add_child(fire)
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.63, 0.3)
	light.omni_range = 13.0
	light.light_energy = 3.2
	light.position.y = 0.8
	add_child(light)

func interact(player) -> void:
	if int(player.inventory.get("berries", 0)) >= 5:
		player.take("berries", 5)
		player.eat(45.0)
		player.toast.emit("Cooked berries  +45 food")
	else:
		player.toast.emit("Need 5 berries to cook")
FILEEND9

cat > tools/gltf2glb.py <<'PYEND'
import json, os, struct, sys, base64

def convert(gltf_path, out_path):
    d = os.path.dirname(gltf_path)
    with open(gltf_path) as f:
        j = json.load(f)
    bin_chunk = b''
    for i, b in enumerate(j.get('buffers', [])):
        uri = b.get('uri', '')
        if uri and not uri.startswith('data:'):
            with open(os.path.join(d, uri), 'rb') as fh:
                data = fh.read()
            if i == 0:
                bin_chunk = data
                del b['uri']
                b['byteLength'] = len(data)
    for img in j.get('images', []):
        uri = img.get('uri', '')
        if uri and not uri.startswith('data:'):
            p = os.path.join(d, uri)
            ext = os.path.splitext(p)[1].lower()
            mime = {'.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg'}.get(ext, 'image/png')
            with open(p, 'rb') as fh:
                img['uri'] = 'data:%s;base64,%s' % (mime, base64.b64encode(fh.read()).decode())
    js = json.dumps(j, separators=(',', ':')).encode()
    js += b' ' * ((4 - len(js) % 4) % 4)
    chunks = struct.pack('<I', len(js)) + b'JSON' + js
    if bin_chunk:
        pad = b'\x00' * ((4 - len(bin_chunk) % 4) % 4)
        chunks += struct.pack('<I', len(bin_chunk) + len(pad)) + b'BIN\x00' + bin_chunk + pad
    total = 12 + len(chunks)
    with open(out_path, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, total) + chunks)

if __name__ == '__main__':
    convert(sys.argv[1], sys.argv[2])
PYEND

CH=https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/main/addons/kaykit_character_pack_adventures/Characters/gltf
curl -sL -o assets/models/Knight.glb "$CH/Knight.glb"
curl -sL -o assets/models/Barbarian.glb "$CH/Barbarian.glb"
cd /tmp
curl -sL -o hex.zip https://codeload.github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0/zip/refs/heads/main
unzip -q -o hex.zip -d hex
HEX=$(ls -d /tmp/hex/*/addons/*/Assets/gltf)
OUT="$GITHUB_WORKSPACE/assets/models"
for n in tree_single_A tree_single_B trees_A_medium trees_A_large trees_A_small tree_single_A_cut rock_single_A rock_single_C rock_single_E; do python3 "$GITHUB_WORKSPACE/tools/gltf2glb.py" "$HEX/decoration/nature/$n.gltf" "$OUT/$n.glb"; done
for n in crate_open barrel resource_lumber resource_stone tent pallet; do python3 "$GITHUB_WORKSPACE/tools/gltf2glb.py" "$HEX/decoration/props/$n.gltf" "$OUT/$n.glb"; done
cd /tmp
curl -sL -o dung.zip https://codeload.github.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0/zip/refs/heads/main
unzip -q -o dung.zip -d dung
DUN=$(ls -d /tmp/dung/*/addons/*/Assets/gltf)
cp "$DUN/crates_stacked.gltf.glb" "$OUT/crates_stacked.glb"
cp "$DUN/trunk_large_A.gltf.glb" "$OUT/trunk_large_A.glb"
cp "$DUN/rubble_large.gltf.glb" "$OUT/rubble_large.glb"
ls -la "$OUT"
cd "$GITHUB_WORKSPACE"
ls -la
