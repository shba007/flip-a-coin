class_name CoinFactory
extends RefCounted

# High-precision bullion proportions matched to the reference video silver coin
const RADIUS := 1.0
const HALF_THICKNESS := 0.078
const RIM_INNER := 0.885
const COLLAR_INNER := 0.842
const BEVEL_WIDTH := 0.044
const FACE_RECESS := 0.015
const SEGMENTS := 128
const REED_COUNT := 120

const DEFAULT_SHADER_PATH := "res://coins/swyftx/coin.gdshader"
const DEFAULT_SHADER := preload("res://coins/swyftx/coin.gdshader")

static var _material_cache: Dictionary = {}


static func build_coin(target_mesh: MeshInstance3D, design: Dictionary = {}) -> Array[ShaderMaterial]:
	var shader_params: Dictionary = design.get("shader_params", {})
	var shader_path: String = str(design.get("shader_path", DEFAULT_SHADER_PATH))
	var cache_key: String = str(design.get("id", "default"))

	var mats: Array[ShaderMaterial]
	if _material_cache.has(cache_key):
		mats = _material_cache[cache_key]
	else:
		var shader: Shader = DEFAULT_SHADER
		if shader_path != DEFAULT_SHADER_PATH:
			var loaded := load(shader_path) as Shader
			if loaded:
				shader = loaded
			else:
				push_warning("Coin shader not found: %s" % shader_path)

		mats = [
			_create_coin_material(shader, true, false, shader_params),
			_create_coin_material(shader, false, false, shader_params),
			_create_coin_material(shader, true, true, shader_params),
		]
		_material_cache[cache_key] = mats

	var heads_mat := mats[0]
	var tails_mat := mats[1]
	var edge_mat := mats[2]

	# Reuse existing procedural ArrayMesh geometry when switching designs to avoid stutter on mobile
	if target_mesh.mesh is ArrayMesh and target_mesh.mesh.get_surface_count() == 3:
		var existing := target_mesh.mesh as ArrayMesh
		existing.surface_set_material(0, heads_mat)
		existing.surface_set_material(1, tails_mat)
		existing.surface_set_material(2, edge_mat)
		return mats

	var mesh := ArrayMesh.new()
	_add_face_surface(mesh, true, heads_mat)
	_add_face_surface(mesh, false, tails_mat)
	_add_milled_edge_surface(mesh, edge_mat)

	target_mesh.mesh = mesh
	return mats


static func _create_coin_material(shader: Shader, heads: bool, edge: bool, shader_params: Dictionary = {}) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("is_heads", heads)
	mat.set_shader_parameter("is_edge", edge)
	mat.set_shader_parameter("key_yaw", 0.7)
	for param_name in shader_params:
		mat.set_shader_parameter(param_name, shader_params[param_name])
	return mat


static func _add_face_surface(mesh: ArrayMesh, is_heads: bool, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var sign_y := 1.0 if is_heads else -1.0
	var y_outer := sign_y * HALF_THICKNESS
	var y_collar := sign_y * (HALF_THICKNESS - FACE_RECESS * 0.28)
	var y_inner := sign_y * (HALF_THICKNESS - FACE_RECESS)
	var y_groove := sign_y * (HALF_THICKNESS - FACE_RECESS * 0.82)

	# Build inner stepped bullion rings + true circular quarter-arc outer bevel (6 steps)
	var ring_radii: Array[float] = [
		0.0,
		COLLAR_INNER - 0.014,
		COLLAR_INNER,
		COLLAR_INNER + 0.016,
		RIM_INNER - 0.014,
		RIM_INNER,
		RIM_INNER + 0.014,
		RADIUS - BEVEL_WIDTH
	]
	var ring_y: Array[float] = [
		y_inner,
		y_inner,
		y_groove,
		y_collar,
		y_groove,
		y_outer - sign_y * 0.002,
		y_outer,
		y_outer
	]

	# True smooth circular fillet along the outer bevel so the side round has zero kinks
	var bevel_steps := 6
	var bevel_center_r := RADIUS - BEVEL_WIDTH
	var bevel_center_y := HALF_THICKNESS - BEVEL_WIDTH
	for b in range(1, bevel_steps + 1):
		var t := (float(b) / float(bevel_steps)) * (PI * 0.46)
		ring_radii.append(bevel_center_r + sin(t) * BEVEL_WIDTH)
		ring_y.append(sign_y * (bevel_center_y + cos(t) * BEVEL_WIDTH))

	# Precompute smooth analytical radial profile normals
	var ring_nr: Array[float] = []
	var ring_ny: Array[float] = []
	var ring_count := ring_radii.size()
	for idx in range(ring_count):
		if idx >= ring_count - bevel_steps:
			# Exact circular fillet normal on the outer rounded bevel
			var b := idx - (ring_count - bevel_steps - 1)
			var t := (float(b) / float(bevel_steps)) * (PI * 0.46)
			ring_nr.append(sin(t))
			ring_ny.append(cos(t) * sign_y)
		elif idx <= 1:
			ring_nr.append(0.0)
			ring_ny.append(sign_y)
		else:
			var dr: float = ring_radii[idx + 1] - ring_radii[idx - 1]
			var dy: float = (ring_y[idx + 1] - ring_y[idx - 1]) * sign_y
			var n2 := Vector2(-dy, dr).normalized()
			ring_nr.append(n2.x)
			ring_ny.append(n2.y * sign_y)

	for r_idx in range(ring_count - 1):
		var r0: float = ring_radii[r_idx]
		var r1: float = ring_radii[r_idx + 1]
		var y0: float = ring_y[r_idx]
		var y1: float = ring_y[r_idx + 1]
		var nr0: float = ring_nr[r_idx]
		var ny0: float = ring_ny[r_idx]
		var nr1: float = ring_nr[r_idx + 1]
		var ny1: float = ring_ny[r_idx + 1]

		for i in range(SEGMENTS):
			var a0 := (float(i) / SEGMENTS) * TAU
			var a1 := (float(i + 1) / SEGMENTS) * TAU
			var c0 := cos(a0)
			var s0 := sin(a0)
			var c1 := cos(a1)
			var s1 := sin(a1)

			var p00 := Vector3(c0 * r0, y0, s0 * r0)
			var p10 := Vector3(c1 * r0, y0, s1 * r0)
			var p01 := Vector3(c0 * r1, y1, s0 * r1)
			var p11 := Vector3(c1 * r1, y1, s1 * r1)

			var n00 := Vector3(c0 * nr0, ny0, s0 * nr0).normalized()
			var n10 := Vector3(c1 * nr0, ny0, s1 * nr0).normalized()
			var n01 := Vector3(c0 * nr1, ny1, s0 * nr1).normalized()
			var n11 := Vector3(c1 * nr1, ny1, s1 * nr1).normalized()

			var uv00 := _planar_uv(p00, is_heads)
			var uv10 := _planar_uv(p10, is_heads)
			var uv01 := _planar_uv(p01, is_heads)
			var uv11 := _planar_uv(p11, is_heads)

			if r0 == 0.0:
				if is_heads:
					_emit_tri(st, p00, p01, p11, n00, n01, n11, uv00, uv01, uv11)
				else:
					_emit_tri(st, p00, p11, p01, n00, n11, n01, uv00, uv11, uv01)
			else:
				if is_heads:
					_emit_tri(st, p00, p11, p10, n00, n11, n10, uv00, uv11, uv10)
					_emit_tri(st, p00, p01, p11, n00, n01, n11, uv00, uv01, uv11)
				else:
					_emit_tri(st, p00, p10, p11, n00, n10, n11, uv00, uv10, uv11)
					_emit_tri(st, p00, p11, p01, n00, n11, n01, uv00, uv11, uv01)

	st.index()
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


static func _add_milled_edge_surface(mesh: ArrayMesh, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var bevel_end_t := PI * 0.46
	var y_top := (HALF_THICKNESS - BEVEL_WIDTH) + cos(bevel_end_t) * BEVEL_WIDTH
	var y_bot := -y_top
	var edge_outer_r := (RADIUS - BEVEL_WIDTH) + sin(bevel_end_t) * BEVEL_WIDTH
	var total_steps := REED_COUNT * 2

	for i in range(total_steps):
		var a0 := (float(i) / total_steps) * TAU
		var a1 := (float(i + 1) / total_steps) * TAU
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)

		# Recessed cleanly inside the circular fillet so reeding never notches the head-on silhouette
		var r0 := edge_outer_r - (0.0012 if (i % 2 == 0) else 0.0056)
		var r1 := edge_outer_r - (0.0012 if ((i + 1) % 2 == 0) else 0.0056)

		var p_top0 := Vector3(c0 * r0, y_top, s0 * r0)
		var p_top1 := Vector3(c1 * r1, y_top, s1 * r1)
		var p_bot0 := Vector3(c0 * r0, y_bot, s0 * r0)
		var p_bot1 := Vector3(c1 * r1, y_bot, s1 * r1)

		var n0 := Vector3(c0, 0.0, s0)
		var n1 := Vector3(c1, 0.0, s1)

		var u0 := float(i) / total_steps * 16.0
		var u1 := float(i + 1) / total_steps * 16.0

		_emit_tri(st, p_top0, p_bot0, p_bot1, n0, n0, n1, Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0))
		_emit_tri(st, p_top0, p_bot1, p_top1, n0, n1, n1, Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0))

	st.index()
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


static func _planar_uv(pos: Vector3, is_heads: bool) -> Vector2:
	var u := (pos.x / RADIUS) * 0.5 + 0.5
	var v := (pos.z / RADIUS) * 0.5 + 0.5
	if not is_heads:
		u = 1.0 - u
	return Vector2(u, v)


static func _emit_tri(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3,
	n0: Vector3, n1: Vector3, n2: Vector3,
	uv0: Vector2, uv1: Vector2, uv2: Vector2
) -> void:
	st.set_normal(n0)
	st.set_uv(uv0)
	st.add_vertex(p0)
	st.set_normal(n1)
	st.set_uv(uv1)
	st.add_vertex(p1)
	st.set_normal(n2)
	st.set_uv(uv2)
	st.add_vertex(p2)
