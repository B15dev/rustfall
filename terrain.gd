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
