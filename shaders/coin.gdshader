shader_type spatial;

render_mode unshaded, cull_back;



uniform bool is_heads = true;

uniform bool is_edge = false;

uniform float key_yaw = 0.7;



// Tunable studio lighting palette matched to the reference video

uniform vec3 studio_cobalt : source_color = vec3(0.14, 0.44, 1.0);

uniform vec3 studio_warm : source_color = vec3(1.0, 0.78, 0.50);

uniform float cobalt_strength : hint_range(0.0, 2.5) = 1.15;

uniform float warm_strength : hint_range(0.0, 2.0) = 0.55;

uniform float knurl_density : hint_range(16.0, 44.0) = 28.0;

uniform float knurl_strength : hint_range(0.0, 1.2) = 0.76;

uniform float contrast_gamma : hint_range(1.0, 2.4) = 1.85;



// Refined Swyftx-style swift silhouette (23-vertex polygon)

const vec2 SWIFT_VERTS[23] = {

	vec2(-0.17,  0.58),

	vec2(-0.04,  0.46),

	vec2( 0.07,  0.31),

	vec2( 0.16,  0.15),

	vec2( 0.21,  0.02),

	vec2( 0.26, -0.04),

	vec2( 0.29, -0.09),

	vec2( 0.23, -0.14),

	vec2( 0.16, -0.19),

	vec2( 0.08, -0.31),

	vec2(-0.03, -0.43),

	vec2(-0.15, -0.52),

	vec2(-0.25, -0.57),

	vec2(-0.16, -0.45),

	vec2(-0.08, -0.32),

	vec2(-0.03, -0.19),

	vec2(-0.22, -0.18),

	vec2(-0.12, -0.12),

	vec2(-0.33, -0.07),

	vec2(-0.06, -0.04),

	vec2( 0.00,  0.09),

	vec2(-0.03,  0.25),

	vec2(-0.10,  0.42)

};



varying vec3 v_local_pos;

varying vec3 v_local_normal;

varying vec3 v_world_pos;

varying mat3 v_normal_mat;



float sd_segment(vec2 p, vec2 a, vec2 b) {

	vec2 pa = p - a;

	vec2 ba = b - a;

	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);

	return length(pa - ba * h);

}



float sd_swift_bird(vec2 p) {

	float d = dot(p - SWIFT_VERTS[0], p - SWIFT_VERTS[0]);

	float s = 1.0;

	for (int i = 0, j = 22; i < 23; j = i, i++) {

		vec2 e = SWIFT_VERTS[j] - SWIFT_VERTS[i];

		vec2 w = p - SWIFT_VERTS[i];

		vec2 b = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-6), 0.0, 1.0);

		d = min(d, dot(b, b));

		bvec3 c = bvec3(p.y >= SWIFT_VERTS[i].y, p.y < SWIFT_VERTS[j].y, e.x * w.y > e.y * w.x);

		if (all(c) || all(not(c))) {

			s *= -1.0;

		}

	}

	return s * sqrt(d) - 0.012;

}



float sd_reverse_emblem(vec2 p) {

	vec2 ap = abs(p);

	float d_arm = sd_segment(ap, vec2(0.085, 0.095), vec2(0.37, 0.38)) - 0.036;

	float d_arch = abs(length(vec2(p.x, ap.y - 0.225)) - 0.135) - 0.036;

	d_arch = max(d_arch, ap.y - 0.175);

	return min(d_arm, d_arch);

}



float eval_emblem_sdf(vec2 ep, bool heads) {

	return heads ? sd_swift_bird(ep) : sd_reverse_emblem(ep);

}



vec3 aces_tonemap(vec3 x) {

	return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);

}



// NaN-safe linear conversion (floor at 0.0001 prevents pow(0.0, gamma) = NaN on OpenGL/Vulkan)

vec3 safe_to_linear(vec3 c) {

	return pow(clamp(c, vec3(0.0001), vec3(1.0)), vec3(contrast_gamma));

}



vec3 shade_video_silver(

	vec3 n_v,

	vec3 v_v,

	float polish,

	float field_mask,

	float cavity_ao,

	float emblem_mask,

	float bevel_pop,

	float edge_boost

) {

	float n_dot_v = clamp(dot(n_v, v_v), 0.0, 1.0);

	vec3 refl = reflect(-v_v, n_v);



	// Rotate studio softboxes subtly with key_yaw

	float cy = cos(key_yaw - 0.7);

	float sy = sin(key_yaw - 0.7);

	vec3 r_rot = vec3(refl.x * cy - refl.z * sy, refl.y, refl.x * sy + refl.z * cy);



	// 1. Deep sapphire-obsidian studio base

	vec3 env = vec3(0.045, 0.075, 0.185);



	// 2. Off-axis cool-platinum studio softbox (sweeping diagonal silver sheen)

	vec3 key_l = normalize(vec3(0.42, 0.68, 0.60));

	float sb_key = smoothstep(0.24, 0.94, dot(r_rot, key_l));

	env += vec3(0.80, 0.86, 0.98) * sb_key * mix(0.85, 1.15, polish);



	// 3. Liquid-chrome dark reflection band sweeping diagonally across the face

	float dark_band = smoothstep(0.06, 0.44, abs(r_rot.x * 0.65 - r_rot.y * 0.55 + 0.12));

	env *= mix(vec3(0.36, 0.42, 0.54), vec3(1.0), dark_band);



	// 4. Signature Swyftx electric cobalt-blue studio bounce (left / lower-left wrap)

	vec3 cobalt_l = normalize(vec3(-0.74, -0.46, 0.49));

	float sb_cobalt = smoothstep(0.04, 0.86, dot(r_rot, cobalt_l));

	env += studio_cobalt * sb_cobalt * (1.02 * cobalt_strength);



	// 5. Subtle warm champagne-gold grazing studio accent (right rim)

	vec3 warm_l = normalize(vec3(0.82, 0.25, 0.51));

	float sb_warm = smoothstep(0.42, 0.96, dot(r_rot, warm_l));

	env += studio_warm * sb_warm * (0.48 * warm_strength);



	// 6. Crisp Blinn-Phong studio specular highlights

	float rough = mix(0.18, 0.05, polish);

	float spec_pow = mix(190.0, 28.0, rough);



	vec3 h_key = normalize(key_l + v_v);

	float spec_key = pow(max(0.0, dot(n_v, h_key)), spec_pow) * mix(1.35, 0.72, rough);



	vec3 h_cobalt = normalize(cobalt_l + v_v);

	float spec_cobalt = pow(max(0.0, dot(n_v, h_cobalt)), 26.0) * (0.78 * cobalt_strength);



	vec3 h_warm = normalize(warm_l + v_v);

	float spec_warm = pow(max(0.0, dot(n_v, h_warm)), 44.0) * (0.45 * warm_strength);



	// 7. Crisp electric blue-silver Fresnel rim glow

	float fresnel = pow(max(1.0 - n_dot_v, 0.0001), 2.5);

	vec3 fres_col = mix(studio_cobalt * 1.20, vec3(0.92, 0.97, 1.06), fresnel * 0.55) * fresnel * (0.80 + edge_boost * 0.45);



	// 8. Diamond-knurl micro-sparkle peaks

	float sparkle = pow(max(0.0, dot(n_v, h_key)), 88.0) * field_mask * 1.15;



	// Deep glossy metallic sapphire-silver tint on bird interior so its bright chrome bevel pops

	vec3 emblem_tint = mix(vec3(1.0), vec3(0.80, 0.89, 1.12), emblem_mask);

	float metal_gain = (0.62 + 0.28 * polish + edge_boost * 0.14) * cavity_ao;



	vec3 srgb_col = env * metal_gain * emblem_tint

		+ vec3(0.95, 0.98, 1.05) * (spec_key + sparkle)

		+ studio_cobalt * spec_cobalt

		+ studio_warm * spec_warm

		+ fres_col

		+ vec3(0.86, 0.94, 1.08) * bevel_pop;



	return safe_to_linear(aces_tonemap(srgb_col));

}



void vertex() {

	v_local_pos = VERTEX;

	v_local_normal = NORMAL;

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	v_normal_mat = mat3(MODEL_MATRIX);

}



void fragment() {

	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;

	vec3 view_dir = normalize(v_world_pos - cam_pos);

	vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);

	vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);

	vec3 cam_fwd = normalize(INV_VIEW_MATRIX[2].xyz);

	vec3 v_v = normalize(vec3(dot(-view_dir, cam_right), dot(-view_dir, cam_up), dot(-view_dir, cam_fwd)));



	if (is_edge) {

		float ang = atan(v_local_pos.z, v_local_pos.x);

		float ang_fw = fwidth(ang * 160.0);

		float reed_aa = 1.0 - smoothstep(1.2, 3.2, ang_fw);

		float reed_wave = cos(ang * 160.0) * reed_aa;

		float reed_slope = -sin(ang * 160.0) * 0.50 * reed_aa;



		vec3 n_local = normalize(vec3(

			cos(ang) - sin(ang) * reed_slope,

			v_local_normal.y * 0.85,

			sin(ang) + cos(ang) * reed_slope

		));

		vec3 n_w = normalize(v_normal_mat * n_local);

		vec3 n_v = normalize(vec3(dot(n_w, cam_right), dot(n_w, cam_up), dot(n_w, cam_fwd)));

		float groove_ao = mix(0.62, 1.06, reed_wave * 0.5 + 0.5);



		ALBEDO = shade_video_silver(n_v, v_v, 0.90, 0.0, groove_ao, 0.0, 0.0, 0.45);

	} else {

		float u = is_heads ? v_local_pos.x : -v_local_pos.x;

		float v = v_local_pos.z;

		float r = length(vec2(u, v));

		float r_aa = max(fwidth(r), 0.0015) * 1.25;



		// Screen-space anti-aliased stepped rim, inner collar & recessed groove

		float rim_outer = smoothstep(0.878 - r_aa, 0.896 + r_aa, r);

		float inner_collar = (1.0 - smoothstep(0.010 - r_aa, 0.018 + r_aa, abs(r - 0.848))) * 0.92;

		float rim_groove = 1.0 - smoothstep(0.006, 0.017, abs(r - 0.869));



		// Emblem SDF & smooth gradient

		vec2 ep = vec2(u, -v);

		float d0 = eval_emblem_sdf(ep, is_heads);

		float d_aa = max(fwidth(d0), 0.0015) * 1.25;

		float emblem_mask = 1.0 - smoothstep(-d_aa, d_aa, d0);



		float eps = 0.004;

		float gx = (eval_emblem_sdf(ep + vec2(eps, 0.0), is_heads) - eval_emblem_sdf(ep - vec2(eps, 0.0), is_heads)) / (2.0 * eps);

		float gy = (eval_emblem_sdf(ep + vec2(0.0, eps), is_heads) - eval_emblem_sdf(ep - vec2(0.0, eps), is_heads)) / (2.0 * eps);

		vec2 g_dir = normalize(vec2(gx, gy) + vec2(1e-6));



		// Crisp 3D beveled edge + glossy dome across the emblem

		float bevel_band = (1.0 - smoothstep(0.0, 0.034, -d0)) * emblem_mask;

		vec2 emblem_slope = g_dir * bevel_band * 0.72 + vec2(u, -v) * emblem_mask * 0.22;

		float emblem_crease_ao = 1.0 - (1.0 - smoothstep(0.0, 0.022, abs(d0))) * 0.42 * (1.0 - emblem_mask);



		// Field mask strictly outside emblem and inside inner collar

		float in_field = 1.0 - smoothstep(0.824 - r_aa, 0.838 + r_aa, r);

		float outside_emblem = smoothstep(-0.002, 0.014, d0);

		float field_mask = in_field * outside_emblem;



		// Analytical band-limited 45-degree diamond knurling with micro-valley AO

		float freq = knurl_density * 6.2831853;

		vec2 rot_uv = vec2(u + v, u - v) * 0.70710678;

		float knurl_fw = max(fwidth(rot_uv.x * knurl_density), fwidth(rot_uv.y * knurl_density));

		float knurl_aa = 1.0 - smoothstep(0.32, 0.78, knurl_fw);



		float su = sin(rot_uv.x * freq);

		float cu = cos(rot_uv.x * freq);

		float sv = sin(rot_uv.y * freq);

		float cv = cos(rot_uv.y * freq);

		float dhd_u = -su * (0.50 + 0.25 * cv);

		float dhd_v = -sv * (0.50 + 0.25 * cu);

		vec2 knurl_slope = vec2(dhd_u + dhd_v, dhd_u - dhd_v) * (0.70710678 * knurl_strength * field_mask * knurl_aa);



		float diamond_h = 0.5 * (cu + cv) + 0.25 * (cu * cv);

		float knurl_ao = 1.0 - field_mask * knurl_aa * (1.0 - smoothstep(-0.75, 0.85, diamond_h)) * 0.46;



		// Subtle face curvature so studio reflections sweep smoothly across the coin face

		float face_curve = 0.14 * (1.0 - rim_outer);

		float nx_off = -knurl_slope.x + emblem_slope.x + u * face_curve;

		float nz_off = -knurl_slope.y - emblem_slope.y + v * face_curve;



		vec3 n_local = normalize(

			normalize(v_local_normal) + vec3(is_heads ? nx_off : -nx_off, 0.0, nz_off)

		);

		vec3 n_w = normalize(v_normal_mat * n_local);

		vec3 n_v = normalize(vec3(dot(n_w, cam_right), dot(n_w, cam_up), dot(n_w, cam_fwd)));



		float polish = clamp(max(max(rim_outer, inner_collar), emblem_mask), 0.0, 1.0);

		float cavity_ao = (1.0 - rim_groove * 0.62) * knurl_ao * emblem_crease_ao;

		float bevel_pop = bevel_band * 0.42;



		vec3 col = shade_video_silver(n_v, v_v, polish, field_mask, cavity_ao, emblem_mask, bevel_pop, 0.0);



		// Opaque outer-edge feather (smooths the 1.5px silhouette against dark backgrounds without using ALPHA)

		float edge_feather = 1.0 - smoothstep(1.0 - max(fwidth(r), 0.002) * 1.8, 1.0, r);

		ALBEDO = mix(vec3(0.003, 0.006, 0.014), col, edge_feather);

	}

}

