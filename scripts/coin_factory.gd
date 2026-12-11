class_name CoinFactory
extends RefCounted

const RADIUS := 1.0
const HALF_THICKNESS := 0.052
const RIM_INNER := 0.87
const BEVEL_WIDTH := 0.028
const FACE_RECESS := 0.0055
const SEGMENTS := 144
const REED_COUNT := 180

const SILVER_SHADER := preload("res://shaders/silver_coin.gdshader")


static func build_silver_coin(target_mesh: MeshInstance3D) -> Array[ShaderMaterial]:
	var mesh := ArrayMesh.new()

	var heads_mat := _create_silver_material(true, false)
	var tails_mat := _create_silver_material(false, false)
	var edge_mat := _create_silver_material(true, true)

	_add_face_surface(mesh, true, heads_mat)
	_add_face_surface(mesh, false, tails_mat)
	_add_milled_edge_surface(mesh, edge_mat)

	target_mesh.mesh = mesh
	return [heads_mat, tails_mat, edge_mat]


static func _create_silver_material(heads: bool, edge: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SILVER_SHADER
	mat.set_shader_parameter("is_heads", heads)
	mat.set_shader_parameter("is_edge", edge)
	mat.set_shader_parameter("key_yaw", 0.7)
	return mat


static func _add_face_surface(mesh: ArrayMesh, is_heads: bool, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var sign_y := 1.0 if is_heads else -1.0
	var y_outer := sign_y * HALF_THICKNESS
	var y_inner := sign_y * (HALF_THICKNESS - FACE_RECESS)
	var y_mid := sign_y * (HALF_THICKNESS - FACE_RECESS * 0.45)

	var ring_radii := [
		0.0,
		RIM_INNER - 0.025,
		RIM_INNER - 0.010,
		RIM_INNER,
		RADIUS - BEVEL_WIDTH,
		RADIUS - BEVEL_WIDTH * 0.45,
		RADIUS
	]
	var ring_y := [
		y_inner,
		y_inner,
		y_mid,
		y_outer,
		y_outer,
		sign_y * (HALF_THICKNESS - BEVEL_WIDTH * 0.22),
		sign_y * (HALF_THICKNESS - BEVEL_WIDTH * 0.62)
	]

	for r_idx in range(ring_radii.size() - 1):
		var r0: float = ring_radii[r_idx]
		var r1: float = ring_radii[r_idx + 1]
		var y0: float = ring_y[r_idx]
		var y1: float = ring_y[r_idx + 1]

		for i in range(SEGMENTS):
			var a0 := (float(i) / SEGMENTS) * TAU
			var a1 := (float(i + 1) / SEGMENTS) * TAU

			var p00 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var p10 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var p01 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var p11 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)

			var uv00 := _planar_uv(p00, is_heads)
			var uv10 := _planar_uv(p10, is_heads)
			var uv01 := _planar_uv(p01, is_heads)
			var uv11 := _planar_uv(p11, is_heads)

			if r0 == 0.0:
				if is_heads:
					_emit_tri(st, p00, p11, p01, uv00, uv11, uv01)
				else:
					_emit_tri(st, p00, p01, p11, uv00, uv01, uv11)
			else:
				if is_heads:
					_emit_tri(st, p00, p10, p11, uv00, uv10, uv11)
					_emit_tri(st, p00, p11, p01, uv00, uv11, uv01)
				else:
					_emit_tri(st, p00, p11, p10, uv00, uv11, uv10)
					_emit_tri(st, p00, p01, p11, uv00, uv01, uv11)

	st.generate_normals()
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


static func _add_milled_edge_surface(mesh: ArrayMesh, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var y_top := HALF_THICKNESS - BEVEL_WIDTH * 0.62
	var y_bot := -y_top
	var total_steps := REED_COUNT * 2

	for i in range(total_steps):
		var a0 := (float(i) / total_steps) * TAU
		var a1 := (float(i + 1) / total_steps) * TAU

		var r0 := RADIUS + (0.0024 if (i % 2 == 0) else -0.0020)
		var r1 := RADIUS + (0.0024 if ((i + 1) % 2 == 0) else -0.0020)

		var p_top0 := Vector3(cos(a0) * r0, y_top, sin(a0) * r0)
		var p_top1 := Vector3(cos(a1) * r1, y_top, sin(a1) * r1)
		var p_bot0 := Vector3(cos(a0) * r0, y_bot, sin(a0) * r0)
		var p_bot1 := Vector3(cos(a1) * r1, y_bot, sin(a1) * r1)

		var u0 := float(i) / total_steps * 12.0
		var u1 := float(i + 1) / total_steps * 12.0

		_emit_tri(st, p_top0, p_bot0, p_bot1, Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0))
		_emit_tri(st, p_top0, p_bot1, p_top1, Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0))

	st.generate_normals()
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
	uv0: Vector2, uv1: Vector2, uv2: Vector2
) -> void:
	st.set_uv(uv0)
	st.add_vertex(p0)
	st.set_uv(uv1)
	st.add_vertex(p1)
	st.set_uv(uv2)
	st.add_vertex(p2)
