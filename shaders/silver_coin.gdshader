shader_type spatial;
render_mode unshaded, cull_back;

uniform bool is_heads = true;
uniform bool is_edge = false;
uniform float key_yaw = 0.7;

varying vec3 v_local_pos;
varying vec3 v_local_normal;
varying vec3 v_world_pos;
varying mat3 v_normal_mat;

float smooth_band(float val, float target, float half_w, float aa) {
	float d = abs(val - target);
	return 1.0 - smoothstep(half_w - aa, half_w + aa, d);
}

vec2 eval_coin_face(float nx, float ny, bool heads) {
	float r = length(vec2(nx, ny));
	float theta = atan(ny, nx);

	float rim = smoothstep(0.85, 0.87, r);
	float ring1 = 1.0 - smoothstep(0.008, 0.016, abs(r - 0.81));
	float ring2 = 1.0 - smoothstep(0.006, 0.013, abs(r - 0.67));
	float ring3 = 1.0 - smoothstep(0.005, 0.011, abs(r - 0.54));
	float rings = max(max(rim, ring1), max(ring2, ring3));

	float tick = 0.0;
	if (r > 0.69 && r < 0.785) {
		float tm = smoothstep(0.955, 0.985, abs(sin(theta * 30.0)));
		float rf = smoothstep(0.69, 0.70, r) * (1.0 - smoothstep(0.775, 0.785, r));
		tick = tm * rf;
	}

	float emblem = 0.0;
	if (heads) {
		if (ny > -0.22 && ny < 0.25 && abs(nx) < 0.28) {
			float vd = abs(abs(nx) * 1.42 - (ny + 0.17));
			float vm = 1.0 - smoothstep(0.038, 0.052, vd);
			float yf = smoothstep(-0.22, -0.19, ny) * (1.0 - smoothstep(0.22, 0.25, ny));
			emblem = max(emblem, vm * yf);
		}
		float diam = 1.0 - smoothstep(0.055, 0.072, abs(nx) + abs(ny + 0.14));
		emblem = max(emblem, diam);
	} else {
		if (r < 0.30) {
			float aw = 0.028 * (1.0 - r * 2.1);
			float sm = 1.0 - smoothstep(aw, aw + 0.012, min(abs(nx), abs(ny)));
			emblem = max(emblem, sm * (1.0 - smoothstep(0.26, 0.30, r)));
		}
		float cr = 1.0 - smoothstep(0.008, 0.016, abs(r - 0.16));
		emblem = max(emblem, cr);
	}

	float raised = clamp(max(rings, max(tick * 0.85, emblem)), 0.0, 1.0);
	float brush = sin(r * 320.0) * 0.0009;
	float h = raised * 0.025 + brush;
	return vec2(h, raised);
}

vec3 shade_silver(vec3 n_w, vec3 view_dir, float base_tone, float rough, vec3 key_dir) {
	vec3 refl = reflect(view_dir, n_w);
	float sky_y = clamp(refl.y * 0.5 + 0.5, 0.0, 1.0);
	float studio = mix(0.14, 0.58, pow(sky_y, 1.3));

	float n_dot_l = max(0.0, dot(n_w, key_dir));
	vec3 half_v = normalize(key_dir - view_dir);
	float spec_pow = mix(140.0, 22.0, rough);
	float spec_gain = mix(1.5, 0.35, rough);
	float spec = pow(max(0.0, dot(n_w, half_v)), spec_pow) * spec_gain;

	vec3 rim_dir = normalize(vec3(0.6, 0.5, -0.6));
	vec3 rim_half = normalize(rim_dir - view_dir);
	float rim_spec = pow(max(0.0, dot(n_w, rim_half)), 48.0) * 0.9;

	float fres = pow(1.0 - max(0.0, dot(n_w, -view_dir)), 3.0) * 0.32;
	float lum = clamp(base_tone * (0.18 + 0.55 * n_dot_l + 0.42 * studio) + spec + rim_spec + fres, 0.0, 1.0);

	return clamp(vec3(lum * 0.95, lum * 0.98, lum * 1.04), 0.0, 1.0);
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
	vec3 key_dir = normalize(vec3(cos(key_yaw) * 0.7, 0.7, sin(key_yaw) * 0.7));

	if (is_edge) {
		float ang = atan(v_local_pos.z, v_local_pos.x);
		float reed = cos(ang * 180.0) * 0.42;
		vec3 n_local = normalize(vec3(cos(ang) - sin(ang) * reed, v_local_normal.y, sin(ang) + cos(ang) * reed));
		vec3 n_w = normalize(v_normal_mat * n_local);
		ALBEDO = shade_silver(n_w, view_dir, 0.68, 0.20, key_dir);
	} else {
		float u = is_heads ? v_local_pos.x : -v_local_pos.x;
		float v = v_local_pos.z;

		vec2 c0 = eval_coin_face(u, v, is_heads);
		float eps = 0.004;
		float hx = eval_coin_face(u + eps, v, is_heads).x;
		float hy = eval_coin_face(u, v + eps, is_heads).x;
		float dx = (hx - c0.x) / eps;
		float dy = (hy - c0.x) / eps;

		vec3 n_local = normalize(normalize(v_local_normal) + vec3(is_heads ? -dx : dx, 0.0, -dy));
		vec3 n_w = normalize(v_normal_mat * n_local);

		float tone = mix(0.44, 0.74, c0.y);
		float rough = mix(0.27, 0.11, c0.y);
		ALBEDO = shade_silver(n_w, view_dir, tone, rough, key_dir);
	}
}
