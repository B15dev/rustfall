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
