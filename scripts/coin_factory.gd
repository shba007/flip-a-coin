class_name CoinFactory
extends RefCounted

const RADIUS := 1.0
const HALF_THICKNESS := 0.052
const RIM_INNER := 0.87
const BEVEL_WIDTH := 0.028
const FACE_RECESS := 0.0055
const SEGMENTS := 144
const REED_COUNT := 180
const TEX_SIZE := 768


static func build_silver_coin(target_mesh: MeshInstance3D) -> void:
	var mesh := ArrayMesh.new()

	var heads_mat := _create_face_material(true)
	var tails_mat := _create_face_material(false)
	var edge_mat := _create_edge_material()

	_add_face_surface(mesh, true, heads_mat)
	_add_face_surface(mesh, false, tails_mat)
	_add_milled_edge_surface(mesh, edge_mat)

	target_mesh.mesh = mesh


static func _add_face_surface(mesh: ArrayMesh, is_heads: bool, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var sign_y := 1.0 if is_heads else -1.0
	var y_outer := sign_y * HALF_THICKNESS
	var y_inner := sign_y * (HALF_THICKNESS - FACE_RECESS)
	var y_mid := sign_y * (HALF_THICKNESS - FACE_RECESS * 0.45)

	# Smoothly stepped face profile: center -> recessed field -> inner chamfer -> raised rim -> rounded outer bevel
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
	st.generate_tangents()
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


static func _add_milled_edge_surface(mesh: ArrayMesh, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var y_top := HALF_THICKNESS - BEVEL_WIDTH * 0.62
	var y_bot := -y_top
	# Fine, tight coin reeding (subtle micro-grooves, not bottle-cap teeth)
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
	st.generate_tangents()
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


static func _create_edge_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.68, 0.72, 0.78, 1.0)
	mat.metallic = 0.90
	mat.metallic_specular = 0.85
	mat.roughness = 0.22
	return mat


static func _smooth_band(val: float, target: float, half_w: float, aa: float) -> float:
	var d := absf(val - target)
	return 1.0 - smoothstep(half_w - aa, half_w + aa, d)


static func _create_face_material(is_heads: bool) -> StandardMaterial3D:
	var height_img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_L8)
	var rough_img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_L8)
	var albedo_img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)

	var half := TEX_SIZE * 0.5
	var aa := 2.4 / half

	for y in range(TEX_SIZE):
		for x in range(TEX_SIZE):
			var nx := (float(x) - half) / half
			var ny := (float(y) - half) / half
			var r := sqrt(nx * nx + ny * ny)
			var theta := atan2(ny, nx)

			var h := 0.45
			var rough := 0.27

			# Subtle radial satin-silver brushing
			var brush := sin(r * 240.0) * 0.010 + sin(theta * 64.0 + r * 20.0) * 0.005
			h += brush
			rough += brush * 0.5

			# Anti-aliased concentric machined rings (matching video)
			var ring1 := _smooth_band(r, 0.81, 0.013, aa)
			var ring2 := _smooth_band(r, 0.67, 0.010, aa)
			var ring3 := _smooth_band(r, 0.54, 0.008, aa)
			var rings := maxf(ring1, maxf(ring2, ring3))

			# 60 crisp radial dial ticks in the outer track (0.69..0.78)
			var tick := 0.0
			if r > 0.69 and r < 0.785:
				var tick_mask := smoothstep(0.955, 0.985, absf(sin(theta * 30.0)))
				var r_fade := smoothstep(0.69, 0.70, r) * (1.0 - smoothstep(0.775, 0.785, r))
				tick = tick_mask * r_fade

			# Embossed Center Emblem (smoothly anti-aliased)
			var emblem := 0.0
			if is_heads:
				# Sleek geometric V-crest + top diamond accent
				if ny > -0.22 and ny < 0.25 and absf(nx) < 0.28:
					var v_dist := absf(absf(nx) * 1.42 - (ny + 0.17))
					var v_mask := 1.0 - smoothstep(0.038, 0.052, v_dist)
					var y_fade := smoothstep(-0.22, -0.19, ny) * (1.0 - smoothstep(0.22, 0.25, ny))
					emblem = maxf(emblem, v_mask * y_fade)
				var diam := 1.0 - smoothstep(0.055, 0.072, absf(nx) + absf(ny + 0.14))
				emblem = maxf(emblem, diam)
			else:
				# Tails: Minimalist 4-point compass star + center ring
				if r < 0.30:
					var arm_w := 0.028 * (1.0 - r * 2.1)
					var star_m := 1.0 - smoothstep(arm_w, arm_w + 0.012, minf(absf(nx), absf(ny)))
					emblem = maxf(emblem, star_m * (1.0 - smoothstep(0.26, 0.30, r)))
				emblem = maxf(emblem, _smooth_band(r, 0.16, 0.014, aa))

			var raised := clampf(maxf(rings, maxf(tick * 0.85, emblem)), 0.0, 1.0)
			h = clampf(h + raised * 0.38, 0.0, 1.0)
			rough = clampf(lerpf(rough, 0.11, raised), 0.09, 0.36)

			height_img.set_pixel(x, y, Color(h, h, h, 1.0))
			rough_img.set_pixel(x, y, Color(rough, rough, rough, 1.0))

			# Satin gunmetal-silver in recessed field, bright machined silver on raised engravings
			var tone := lerpf(0.44, 0.74, raised)
			albedo_img.set_pixel(x, y, Color(tone * 0.95, tone * 0.98, tone * 1.03, 1.0))

	var normal_img := height_img.duplicate()
	normal_img.bump_map_to_normal_map(2.8)

	var albedo_tex := ImageTexture.create_from_image(albedo_img)
	var normal_tex := ImageTexture.create_from_image(normal_img)
	var rough_tex := ImageTexture.create_from_image(rough_img)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = albedo_tex
	mat.normal_enabled = true
	mat.normal_texture = normal_tex
	mat.normal_scale = 1.05
	mat.roughness_texture = rough_tex
	mat.roughness = 1.0
	mat.metallic = 0.88
	mat.metallic_specular = 0.85
	return mat
