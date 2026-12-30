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
var mm: MultiMeshInstance3D = null
var mm_index := -1
var mm_xform := Transform3D()

func configure(cfg: Dictionary) -> void:
	kind = cfg.kind
	item = cfg.item
	max_hp = cfg.hp
	hp = max_hp
	respawn_time = cfg.get("respawn", 80.0)
	chip_color = cfg.get("color", Color(0.6, 0.45, 0.25))
	var s: float = cfg.get("scale", 1.0)
	if cfg.get("visual", true):
		var scene: PackedScene = load(cfg.model)
		model = scene.instantiate()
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

func set_foliage(m: MultiMeshInstance3D, idx: int, x: Transform3D) -> void:
	mm = m
	mm_index = idx
	mm_xform = x

func _show_visual() -> void:
	if model != null:
		model.visible = true
	if mm != null:
		mm.multimesh.set_instance_transform(mm_index, mm_xform)

func _hide_visual() -> void:
	if model != null:
		model.visible = false
	if mm != null:
		mm.multimesh.set_instance_transform(mm_index, Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)), mm_xform.origin))

func _feedback() -> void:
	chips.restart()
	chips.emitting = true
	if model == null:
		return
	var tw := create_tween()
	var base := model.position
	tw.tween_property(model, "position", base + Vector3(randf_range(-0.06, 0.06), 0.04, randf_range(-0.06, 0.06)), 0.05)
	tw.tween_property(model, "position", base, 0.12)

func _deplete() -> void:
	alive = false
	_hide_visual()
	set_deferred("collision_layer", 0)
	gathered.emit(self, item, 3)
	_respawn_timer.start(respawn_time)

func _respawn() -> void:
	hp = max_hp
	alive = true
	_show_visual()
	set_deferred("collision_layer", 4)
