extends Node3D

var terrain: Terrain
var player: Player
var hud: HUD
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var rng := RandomNumberGenerator.new()
var time_of_day := 0.16
var day := 1
var phase := "day"
var phase_t := 0.0
var night_index := 0
var wave_queue: Array = []
var beacon: Node3D = null
var run_over := false
var _hitstop_on := false
var _foliage_groups := {}
var use_mm := true
var diag := false
var _frames := 0
var day_length := 105.0
var night_length := 78.0
const NIGHTS := 3
const WAVES := [{"count": 3, "gap": 3.2, "hp": 1.0}, {"count": 5, "gap": 2.6, "hp": 1.25}, {"count": 8, "gap": 2.0, "hp": 1.6}]

var recipes := [
	{"id": "hatchet", "name": "HATCHET", "cost": {"wood": 30, "stone": 15}},
	{"id": "pickaxe", "name": "PICKAXE", "cost": {"wood": 25, "stone": 20}},
	{"id": "spear", "name": "SPEAR", "cost": {"wood": 20, "stone": 5, "fiber": 2}},
	{"id": "torch", "name": "TORCH", "cost": {"wood": 5, "fiber": 2}},
	{"id": "campfire", "name": "CAMPFIRE", "cost": {"wood": 40, "stone": 20}},
	{"id": "bandage", "name": "BANDAGE", "cost": {"fiber": 12}}
]

func _ready() -> void:
	if OS.has_feature("web"):
		var q := str(JavaScriptBridge.eval("window.location.search", true))
		diag = q.contains("diag=1")
		if diag and q.contains("nomm=1"):
			use_mm = false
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
	moon = DirectionalLight3D.new()
	moon.shadow_enabled = false
	moon.light_color = Color(0.55, 0.68, 0.95)
	moon.light_energy = 0.0
	moon.rotation_degrees = Vector3(-52.0, -140.0, 0.0)
	add_child(moon)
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
		_register_foliage(cfg, p)
	var rock_cfg := {"kind": "rock", "item": "stone", "hp": 75.0, "respawn": 95.0, "radius": 0.7, "height": 1.4, "color": Color(0.5, 0.5, 0.48)}
	var rock_models := ["rock_single_A", "rock_single_C", "rock_single_E"]
	for i in range(45):
		var p := _rand_point(4.0, 145.0, 0.6)
		if p == Vector3.INF:
			continue
		var cfg := rock_cfg.duplicate()
		cfg.model = "res://assets/models/%s.glb" % rock_models[i % rock_models.size()]
		cfg.scale = rng.randf_range(2.6, 4.6)
		_register_foliage(cfg, p)
	var bush_cfg := {"kind": "bush", "item": "fiber", "hp": 30.0, "respawn": 60.0, "radius": 0.6, "height": 1.2, "color": Color(0.3, 0.45, 0.2)}
	for i in range(50):
		var p := _rand_point(3.0, 130.0, 1.2)
		if p == Vector3.INF:
			continue
		var cfg := bush_cfg.duplicate()
		cfg.model = "res://assets/models/trees_A_small.glb"
		cfg.scale = rng.randf_range(1.4, 2.2)
		_register_foliage(cfg, p)
	var crate_cfg := {"kind": "crate", "item": "scrap", "hp": 40.0, "respawn": 120.0, "radius": 0.5, "height": 0.9, "color": Color(0.55, 0.45, 0.3)}
	for i in range(22):
		var p := _rand_point(8.0, 120.0, 1.4)
		if p == Vector3.INF:
			continue
		var cfg := crate_cfg.duplicate()
		cfg.model = "res://assets/models/crate_open.glb" if i % 2 == 0 else "res://assets/models/crates_stacked.glb"
		cfg.scale = rng.randf_range(3.4, 4.6)
		_register_foliage(cfg, p)

	_build_foliage()

func _register_foliage(cfg: Dictionary, p: Vector3) -> void:
	if not use_mm:
		cfg.visual = true
		_make_resource(cfg, p)
		return
	cfg.visual = false
	var n := _make_resource(cfg, p)
	var path: String = cfg.model
	if not _foliage_groups.has(path):
		_foliage_groups[path] = []
	_foliage_groups[path].append({"n": n, "pos": p, "scale": float(cfg.scale)})

func _build_foliage() -> void:
	if not use_mm:
		if diag:
			print("PERF-DIAG foliage mode=single")
		return
	var CELL := 90.0
	for path in _foliage_groups.keys():
		var cells := {}
		for it in _foliage_groups[path]:
			var pos: Vector3 = it.pos
			var key := "%d_%d" % [int(floor(pos.x / CELL)), int(floor(pos.z / CELL))]
			if not cells.has(key):
				cells[key] = []
			cells[key].append(it)
		var inst: Node = (load(path) as PackedScene).instantiate()
		var mesh_inst: MeshInstance3D = null
		for m in inst.find_children("*", "MeshInstance3D", true, false):
			mesh_inst = m
			break
		if mesh_inst == null or mesh_inst.mesh == null:
			for it in _foliage_groups[path]:
				var n2: ResourceNode = it.n
				var m2: Node3D = (load(path) as PackedScene).instantiate()
				m2.scale = Vector3.ONE * float(it.scale)
				n2.add_child(m2)
				n2.model = m2
			inst.free()
			continue
		for key in cells.keys():
			var items: Array = cells[key]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh_inst.mesh
			mm.instance_count = items.size()
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			for i in range(items.size()):
				var it: Dictionary = items[i]
				var x := Transform3D(Basis().scaled(Vector3.ONE * float(it.scale)), it.pos)
				mm.set_instance_transform(i, x)
				(it.n as ResourceNode).set_foliage(mmi, i, x)
		inst.free()
	if diag:
		print("PERF-DIAG foliage groups=%d cells=%d" % [_foliage_groups.size(), get_child_count()])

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

func hitstop(dur: float) -> void:
	if _hitstop_on:
		return
	_hitstop_on = true
	Engine.time_scale = 0.05
	if diag:
		print("FX-DIAG hitstop begin %.3f scale=%.2f" % [dur, Engine.time_scale])
	await get_tree().create_timer(dur, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstop_on = false
	if diag:
		print("FX-DIAG hitstop end scale=%.2f" % Engine.time_scale)

func _self_test_fx() -> void:
	await get_tree().create_timer(2.5, true, false, true).timeout
	hitstop(0.06)

func _on_enemy_died(e) -> void:
	player.add_trauma(0.5)
	player.give("scrap", rng.randi_range(2, 5))
	player.give("cloth", rng.randi_range(1, 3))

func _on_died() -> void:
	_end_run(false)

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

var _dc_frames := 0

func _process(delta: float) -> void:
	_dc_frames += 1
	if diag and _dc_frames % 20 == 0:
		print("PERF-DIAG draws=%d objs=%d prims=%d" % [
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	if run_over:
		return
	phase_t += delta
	if phase == "day":
		time_of_day = lerpf(0.19, 0.52, clampf(phase_t / day_length, 0.0, 1.0))
		if phase_t >= day_length:
			_start_night()
	else:
		time_of_day = lerpf(0.58, 0.97, clampf(phase_t / night_length, 0.0, 1.0))
		_tick_waves(delta)
		if phase_t >= night_length:
			_end_night()
	if beacon != null and player != null:
		var d := Vector2(player.global_position.x - beacon.global_position.x, player.global_position.z - beacon.global_position.z).length()
		if d < 5.0:
			_end_run(true)
	_apply_sky()

func _start_night() -> void:
	phase = "night"
	phase_t = 0.0
	var w: Dictionary = WAVES[min(night_index, WAVES.size() - 1)]
	hud.say("NIGHTFALL  -  they come from the dark")
	for i in range(int(w.count)):
		wave_queue.append({"t": 1.5 + float(i) * float(w.gap), "hp": float(w.hp)})

func _end_night() -> void:
	night_index += 1
	phase = "day"
	phase_t = 0.0
	if night_index >= NIGHTS:
		_spawn_beacon()
		hud.say("DAWN  -  something lit up at the centre")
	else:
		hud.say("DAWN  -  night %d survived" % night_index)

func _tick_waves(delta: float) -> void:
	var alive := 0
	for c in get_children():
		if c is Enemy and not c.dead:
			alive += 1
	for i in range(wave_queue.size() - 1, -1, -1):
		wave_queue[i].t -= delta
		if wave_queue[i].t <= 0.0:
			if alive < 9:
				_spawn_raider(float(wave_queue[i].hp))
				alive += 1
			wave_queue.remove_at(i)

func _point_around_player(min_r: float, max_r: float, min_h: float) -> Vector3:
	var pp := player.global_position
	for i in range(40):
		var a := rng.randf() * TAU
		var r := rng.randf_range(min_r, max_r)
		var x := pp.x + cos(a) * r
		var z := pp.z + sin(a) * r
		var h := terrain.height_at(x, z)
		if h < min_h or h > 24.0:
			continue
		return Vector3(x, h - 0.1, z)
	return Vector3.INF

func _spawn_raider(hp_mul: float) -> void:
	var p := _point_around_player(9.0, 14.0, 1.2)
	if p == Vector3.INF:
		return
	var e := Enemy.new()
	e.player = player
	add_child(e)
	e.global_position = p + Vector3(0, 0.4, 0)
	e.max_hp = e.max_hp * hp_mul
	e.hp = e.max_hp
	e.struck.connect(func(dmg): player.hurt(dmg))
	e.died.connect(_on_enemy_died)
	e.diag = diag
	if diag:
		print("FX-DIAG raider spawned d=%.1f" % e.global_position.distance_to(player.global_position))

func _spawn_beacon() -> void:
	beacon = Node3D.new()
	beacon.name = "Beacon"
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.9
	cm.height = 9.0
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.88, 1.0, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.position.y = 4.5
	beacon.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = Color(0.62, 0.88, 1.0)
	light.light_energy = 4.0
	light.omni_range = 26.0
	light.position.y = 3.0
	beacon.add_child(light)
	var gy := terrain.height_at(0.0, 0.0)
	beacon.global_position = Vector3(0.0, gy, 0.0)
	add_child(beacon)

func _end_run(won: bool) -> void:
	run_over = true
	if won:
		hud.say("YOU MADE IT OFF THE ISLAND")
	else:
		hud.say("THE ISLAND KEEPS YOU  -  nights survived: %d" % night_index)

func _apply_sky() -> void:
	var elev := sin(time_of_day * TAU)
	var dayf := clampf(elev * 1.8 + 0.35, 0.0, 1.0)
	sun.rotation_degrees = Vector3(-elev * 78.0 - 8.0, 42.0, 0.0)
	sun.light_energy = maxf(0.0, elev) * 1.5
	sun.light_color = Color(1.0, 0.95, 0.85).lerp(Color(1.0, 0.62, 0.35), clampf(1.0 - elev * 2.5, 0.0, 1.0))
	world_env.environment.ambient_light_energy = lerpf(0.42, 0.95, dayf)
	moon.light_energy = maxf(0.0, -elev) * 0.95
	sky_mat.sky_top_color = Color(0.10, 0.13, 0.22).lerp(Color(0.30, 0.47, 0.72), dayf)
	sky_mat.sky_horizon_color = Color(0.15, 0.18, 0.27).lerp(Color(0.72, 0.76, 0.78), dayf)
	sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.03).lerp(Color(0.18, 0.20, 0.20), dayf)
	sky_mat.ground_horizon_color = Color(0.05, 0.06, 0.08).lerp(Color(0.62, 0.66, 0.66), dayf)
	world_env.environment.fog_light_color = Color(0.04, 0.05, 0.08).lerp(Color(0.62, 0.68, 0.72), dayf)
