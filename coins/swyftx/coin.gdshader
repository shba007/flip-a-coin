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

uniform int emblem_id = 0;

uniform vec3 metal_tint : source_color = vec3(1.0, 1.0, 1.0);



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



float sd_box(vec2 p, vec2 b) {
	vec2 d = abs(p) - b;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float sd_triangle_filled(vec2 p, vec2 a, vec2 b, vec2 c) {
	vec2 e0 = b - a, e1 = c - b, e2 = a - c;
	vec2 v0 = p - a, v1 = p - b, v2 = p - c;
	vec2 pq0 = v0 - e0 * clamp(dot(v0, e0) / max(dot(e0, e0), 1e-6), 0.0, 1.0);
	vec2 pq1 = v1 - e1 * clamp(dot(v1, e1) / max(dot(e1, e1), 1e-6), 0.0, 1.0);
	vec2 pq2 = v2 - e2 * clamp(dot(v2, e2) / max(dot(e2, e2), 1e-6), 0.0, 1.0);
	float s = sign(e0.x * e2.y - e0.y * e2.x);
	vec2 d = min(min(
		vec2(dot(pq0, pq0), s * (v0.x * e0.y - v0.y * e0.x)),
		vec2(dot(pq1, pq1), s * (v1.x * e1.y - v1.y * e1.x))),
		vec2(dot(pq2, pq2), s * (v2.x * e2.y - v2.y * e2.x)));
	return -sqrt(d.x) * sign(d.y);
}

// 1. Bitcoin (₿)
float sd_bitcoin(vec2 p) {
	float a = 0.22;
	float ca = cos(a), sa = sin(a);
	vec2 q = vec2(p.x * ca - p.y * sa, p.x * sa + p.y * ca);

	// Dual top/bottom vertical serifs
	float d_t1 = sd_segment(q, vec2(-0.075, 0.28), vec2(-0.075, 0.44)) - 0.030;
	float d_t2 = sd_segment(q, vec2(0.075, 0.28), vec2(0.075, 0.44)) - 0.030;
	float d_b1 = sd_segment(q, vec2(-0.075, -0.44), vec2(-0.075, -0.28)) - 0.030;
	float d_b2 = sd_segment(q, vec2(0.075, -0.44), vec2(0.075, -0.28)) - 0.030;
	float d_ticks = min(min(d_t1, d_t2), min(d_b1, d_b2));

	// Left spine & top/bottom horizontal bars
	float d_spine = sd_box(q - vec2(-0.17, 0.0), vec2(0.046, 0.30));
	float d_top_bar = sd_box(q - vec2(-0.05, 0.255), vec2(0.145, 0.044));
	float d_mid_bar = sd_box(q - vec2(-0.04, 0.01), vec2(0.16, 0.040));
	float d_bot_bar = sd_box(q - vec2(-0.04, -0.255), vec2(0.165, 0.044));

	// Upper & lower rounded B bowls
	float d_u_out = length(q - vec2(0.07, 0.132)) - 0.167;
	float d_u_in = length(q - vec2(0.05, 0.132)) - 0.088;
	float d_u_bowl = max(max(d_u_out, -d_u_in), -(q.x - 0.01));

	float d_l_out = length(q - vec2(0.09, -0.123)) - 0.176;
	float d_l_in = length(q - vec2(0.06, -0.123)) - 0.092;
	float d_l_bowl = max(max(d_l_out, -d_l_in), -(q.x - 0.01));

	float d_body = min(min(d_spine, min(d_top_bar, min(d_mid_bar, d_bot_bar))), min(d_u_bowl, d_l_bowl));
	return min(d_body, d_ticks);
}

// 2. Ethereum (ETH)
float sd_ethereum(vec2 p) {
	vec2 ap = vec2(abs(p.x), p.y);
	// Upper crystal half (with crisp center facet seam)
	float d_up = sd_triangle_filled(ap, vec2(0.012, 0.49), vec2(0.28, -0.02), vec2(0.012, -0.16));
	// Lower floating chevron facet
	float d_lo = sd_triangle_filled(ap, vec2(0.012, -0.22), vec2(0.275, -0.09), vec2(0.012, -0.48));
	return min(d_up, d_lo);
}

// 3. Solana (SOL)
float sd_solana(vec2 p) {
	float d = 10.0;
	for (int i = -1; i <= 1; i++) {
		float fi = float(i);
		float y_c = -fi * 0.215;
		float slant = (i == 0) ? -0.34 : 0.34;
		float sx = p.x - (p.y - y_c) * slant;
		float bar = sd_box(vec2(sx, p.y - y_c), vec2(0.32, 0.060)) - 0.012;
		d = min(d, bar);
	}
	return d;
}

// 4. XRP (crossed chevron "X")
float sd_xrp(vec2 p) {
	vec2 ap = vec2(abs(p.x), abs(p.y));
	// Upper and lower curved arms meeting near the center with a clean gap
	float d_arm = sd_segment(ap, vec2(0.08, 0.09), vec2(0.35, 0.36)) - 0.038;
	float d_cup = abs(length(vec2(p.x, ap.y - 0.21)) - 0.14) - 0.038;
	d_cup = max(d_cup, ap.y - 0.16);
	float d_bar_cap = length(ap - vec2(0.35, 0.36)) - 0.038;
	return min(min(d_arm, d_cup), d_bar_cap);
}

// 5. Tether (USDT)
float sd_tether(vec2 p) {
	float d_bar = sd_box(p - vec2(0.0, 0.24), vec2(0.30, 0.056)) - 0.012;
	float d_stem = sd_box(p - vec2(0.0, -0.07), vec2(0.064, 0.31)) - 0.012;
	// Horizontal elliptical halo ring around the stem
	vec2 ep = vec2(p.x / 0.36, (p.y - 0.01) / 0.095);
	float d_ring = abs(length(ep) - 1.0) * 0.095 - 0.026;
	return min(min(d_bar, d_stem), d_ring);
}

// 6. Cardano (ADA)
float sd_cardano(vec2 p) {
	float d = 10.0;
	for (int i = 0; i < 6; i++) {
		float a0 = float(i) * 1.04719755;
		float a1 = a0 + 0.52359878;
		vec2 d0 = vec2(cos(a0), sin(a0));
		vec2 d1 = vec2(cos(a1), sin(a1));
		d = min(d, length(p - d0 * 0.145) - 0.050);
		d = min(d, length(p - d1 * 0.278) - 0.042);
		d = min(d, length(p - d0 * 0.388) - 0.032);
		d = min(d, length(p - d1 * 0.468) - 0.022);
	}
	return d;
}

// 7. Tron (TRX)
float sd_tron(vec2 p) {
	vec2 a = vec2(-0.34, 0.32);
	vec2 b = vec2(0.41, 0.12);
	vec2 c = vec2(-0.08, -0.39);
	vec2 hub = vec2(0.04, 0.02);
	vec2 notch = vec2(0.24, 0.27);
	float d_outer = sd_triangle_filled(p, a, c, b);
	// Carve crisp faceted interior lines
	float d_l1 = sd_segment(p, a, hub) - 0.022;
	float d_l2 = sd_segment(p, b, hub) - 0.022;
	float d_l3 = sd_segment(p, c, hub) - 0.022;
	float d_l4 = sd_segment(p, notch, hub) - 0.020;
	float d_cuts = min(min(d_l1, d_l2), min(d_l3, d_l4));
	return max(d_outer, -d_cuts);
}

// Tails 1: Bitcoin circuit / node network
float sd_bitcoin_tails(vec2 p) {
	vec2 ap = abs(p);
	float r = length(p);
	float d_ring = abs(r - 0.19) - 0.026;
	float d_core = r - 0.075;
	// 4 cardinal circuit traces + node pads
	float d_card = sd_segment(ap, vec2(0.19, 0.0), vec2(0.41, 0.0)) - 0.022;
	float d_card_v = sd_segment(ap, vec2(0.0, 0.19), vec2(0.0, 0.41)) - 0.022;
	float d_pad1 = length(ap - vec2(0.44, 0.0)) - 0.048;
	float d_pad2 = length(ap - vec2(0.0, 0.44)) - 0.048;
	// 4 diagonal stepped traces + node pads
	float d_diag = sd_segment(ap, vec2(0.135, 0.135), vec2(0.30, 0.30)) - 0.020;
	float d_pad3 = length(ap - vec2(0.33, 0.33)) - 0.042;
	return min(
		min(min(d_ring, d_core), min(d_card, d_card_v)),
		min(min(d_pad1, d_pad2), min(d_diag, d_pad3))
	);
}

// Tails 2: Ethereum wireframe diamond + inner hexagon ring
float sd_ethereum_tails(vec2 p) {
	vec2 ap = vec2(abs(p.x), p.y);
	float d_e1 = sd_segment(ap, vec2(0.0, 0.48), vec2(0.30, 0.0)) - 0.026;
	float d_e2 = sd_segment(ap, vec2(0.30, 0.0), vec2(0.0, -0.48)) - 0.026;
	float d_mid = sd_segment(ap, vec2(0.0, 0.0), vec2(0.28, 0.0)) - 0.018;
	float d_hex_outer = abs(max(abs(p.x) * 0.8660254 + abs(p.y) * 0.5, abs(p.y)) - 0.145) - 0.020;
	return min(min(d_e1, d_e2), min(d_mid, d_hex_outer));
}

// Tails 3: Solana inverted hollow outlined bars
float sd_solana_tails(vec2 p) {
	float d = 10.0;
	for (int i = -1; i <= 1; i++) {
		float fi = float(i);
		float y_c = -fi * 0.215;
		float slant = (i == 0) ? -0.34 : 0.34;
		float sx = p.x - (p.y - y_c) * slant;
		float outer = sd_box(vec2(sx, p.y - y_c), vec2(0.33, 0.064)) - 0.010;
		float inner = sd_box(vec2(sx, p.y - y_c), vec2(0.275, 0.024));
		d = min(d, max(outer, -inner));
	}
	return d;
}

// Tails 4: XRP concentric ripple wave rings + center drop
float sd_xrp_tails(vec2 p) {
	float r = length(p);
	float d_dot = r - 0.065;
	float d_r1 = abs(r - 0.185) - 0.024;
	float d_r2 = abs(r - 0.315) - 0.022;
	float d_r3 = abs(r - 0.445) - 0.020;
	return min(min(d_dot, d_r1), min(d_r2, d_r3));
}

// Tails 5: Tether flat-top hexagon shield outline + inner diamond core
float sd_tether_tails(vec2 p) {
	vec2 ap = abs(p);
	float hex_d = max(ap.x * 0.8660254 + ap.y * 0.5, ap.y);
	float d_shield = abs(hex_d - 0.38) - 0.032;
	float d_inner_hex = abs(hex_d - 0.26) - 0.016;
	float d_diam = (ap.x + ap.y) * 0.70710678 - 0.125;
	return min(min(d_shield, d_inner_hex), d_diam);
}

// Tails 6: Cardano orbital constellation rings + 6 fine spokes
float sd_cardano_tails(vec2 p) {
	float r = length(p);
	float d_core = r - 0.055;
	float d_r1 = abs(r - 0.19) - 0.018;
	float d_r2 = abs(r - 0.34) - 0.018;
	float d_r3 = abs(r - 0.47) - 0.016;
	float d_spokes = 10.0;
	for (int i = 0; i < 3; i++) {
		float a = float(i) * 1.04719755;
		vec2 dir = vec2(cos(a), sin(a));
		d_spokes = min(d_spokes, sd_segment(p, -dir * 0.47, dir * 0.47) - 0.012);
	}
	return min(min(d_core, d_spokes), min(min(d_r1, d_r2), d_r3));
}

// Tails 7: Tron hollow triangle frame + inverted core triangle
float sd_tron_tails(vec2 p) {
	vec2 a = vec2(-0.34, 0.32);
	vec2 b = vec2(0.41, 0.12);
	vec2 c = vec2(-0.08, -0.39);
	float d_outer_frame = min(
		min(sd_segment(p, a, b), sd_segment(p, b, c)),
		sd_segment(p, c, a)
	) - 0.028;
	// Inverted inner wireframe triangle
	vec2 i1 = vec2(-0.06, 0.19);
	vec2 i2 = vec2(0.18, -0.02);
	vec2 i3 = vec2(-0.10, -0.14);
	float d_inner_frame = min(
		min(sd_segment(p, i1, i2), sd_segment(p, i2, i3)),
		sd_segment(p, i3, i1)
	) - 0.020;
	return min(d_outer_frame, d_inner_frame);
}

float eval_emblem_sdf(vec2 ep, bool heads) {
	if (emblem_id == 1) return heads ? sd_bitcoin(ep) : sd_bitcoin_tails(ep);
	if (emblem_id == 2) return heads ? sd_ethereum(ep) : sd_ethereum_tails(ep);
	if (emblem_id == 3) return heads ? sd_solana(ep) : sd_solana_tails(ep);
	if (emblem_id == 4) return heads ? sd_xrp(ep) : sd_xrp_tails(ep);
	if (emblem_id == 5) return heads ? sd_tether(ep) : sd_tether_tails(ep);
	if (emblem_id == 6) return heads ? sd_cardano(ep) : sd_cardano_tails(ep);
	if (emblem_id == 7) return heads ? sd_tron(ep) : sd_tron_tails(ep);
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

		float ang_fw = fwidth(ang * 120.0);

		float reed_aa = 1.0 - smoothstep(1.2, 3.2, ang_fw);

		float reed_wave = cos(ang * 120.0) * reed_aa;

		float reed_slope = -sin(ang * 120.0) * 0.50 * reed_aa;



		vec3 n_local = normalize(vec3(

			cos(ang) - sin(ang) * reed_slope,

			v_local_normal.y * 0.85,

			sin(ang) + cos(ang) * reed_slope

		));

		vec3 n_w = normalize(v_normal_mat * n_local);

		vec3 n_v = normalize(vec3(dot(n_w, cam_right), dot(n_w, cam_up), dot(n_w, cam_fwd)));

		float groove_ao = mix(0.62, 1.06, reed_wave * 0.5 + 0.5);



		ALBEDO = shade_video_silver(n_v, v_v, 0.90, 0.0, groove_ao, 0.0, 0.0, 0.45) * metal_tint;

	} else {

		float u = is_heads ? v_local_pos.x : -v_local_pos.x;

		float v = v_local_pos.z;

		float r = length(vec2(u, v));

		float r_aa = max(fwidth(r), 0.0015) * 1.25;



		// Screen-space anti-aliased stepped rim, inner collar & recessed groove

		float rim_outer = smoothstep(0.878 - r_aa, 0.896 + r_aa, r);

		float inner_collar = (1.0 - smoothstep(0.010 - r_aa, 0.018 + r_aa, abs(r - 0.848))) * 0.92;

		float rim_groove = 1.0 - smoothstep(0.006, 0.017, abs(r - 0.869));



		// Emblem SDF & smooth gradient (early-out outside r < 0.58 and skip gradient when off the bevel)

		vec2 ep = vec2(u, -v);

		float d0 = (r < 0.58) ? eval_emblem_sdf(ep, is_heads) : (r - 0.52);

		float d_aa = max(fwidth(d0), 0.0015) * 1.25;

		float emblem_mask = 1.0 - smoothstep(-d_aa, d_aa, d0);



		// Crisp 3D beveled edge + glossy dome across the emblem

		float bevel_band = (1.0 - smoothstep(0.0, 0.034, -d0)) * emblem_mask;

		vec2 g_dir = vec2(0.0);

		if (bevel_band > 0.001) {

			float eps = 0.004;

			float gx = (eval_emblem_sdf(ep + vec2(eps, 0.0), is_heads) - d0) / eps;

			float gy = (eval_emblem_sdf(ep + vec2(0.0, eps), is_heads) - d0) / eps;

			g_dir = normalize(vec2(gx, gy) + vec2(1e-6));

		}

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



		vec3 col = shade_video_silver(n_v, v_v, polish, field_mask, cavity_ao, emblem_mask, bevel_pop, 0.0) * metal_tint;



		// Opaque outer-edge feather (smooths the 1.5px silhouette against dark backgrounds without using ALPHA)

		float edge_feather = 1.0 - smoothstep(1.0 - max(fwidth(r), 0.002) * 1.8, 1.0, r);

		ALBEDO = mix(vec3(0.003, 0.006, 0.014), col, edge_feather);

	}

}
