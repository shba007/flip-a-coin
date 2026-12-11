shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, cull_disabled, shadows_disabled;

uniform vec4 star_color : source_color = vec4(0.95, 0.98, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 6.0) = 0.0;
uniform float sharpness : hint_range(4.0, 48.0) = 28.0;
uniform float rotation_angle : hint_range(-6.283, 6.283) = 0.52;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0) * length(MODEL_MATRIX[0].xyz),
		vec4(normalize(cross(INV_VIEW_MATRIX[2].xyz, normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)))), 0.0) * length(MODEL_MATRIX[1].xyz),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0) * length(MODEL_MATRIX[2].xyz),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float c = cos(rotation_angle);
	float s = sin(rotation_angle);
	uv = mat2(vec2(c, -s), vec2(s, c)) * uv;

	float dist = length(uv);
	// Long, razor-sharp 4-point needle rays matching the video glint
	float ray_x = exp(-abs(uv.y) * sharpness) * exp(-abs(uv.x) * 1.75);
	float ray_y = exp(-abs(uv.x) * sharpness) * exp(-abs(uv.y) * 1.75);
	float core = exp(-dist * 9.0) * 1.1;

	float star = clamp(ray_x + ray_y + core, 0.0, 1.6);
	float edge_fade = smoothstep(1.0, 0.25, dist);

	ALBEDO = star_color.rgb * star * intensity * edge_fade;
	ALPHA = clamp(star * intensity * edge_fade, 0.0, 1.0);
}
