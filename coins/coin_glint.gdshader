shader_type spatial;

render_mode unshaded, blend_add, depth_test_disabled, cull_disabled, shadows_disabled;



uniform vec4 star_color : source_color = vec4(0.95, 0.98, 1.0, 1.0);

uniform vec4 halo_color : source_color = vec4(0.18, 0.48, 1.0, 1.0);

uniform float intensity : hint_range(0.0, 6.0) = 0.0;

uniform float sharpness : hint_range(4.0, 48.0) = 36.0;

uniform float rotation_angle : hint_range(-6.283, 6.283) = 0.52;

uniform float pulse_speed : hint_range(0.0, 8.0) = 1.6;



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

	float shimmer = 0.93 + 0.07 * sin(TIME * pulse_speed * 6.28318);



	// Crisp razor-thin 4-point primary specular needles

	float ray_x = exp(-abs(uv.y) * sharpness) * exp(-abs(uv.x) * 2.2);

	float ray_y = exp(-abs(uv.x) * sharpness) * exp(-abs(uv.y) * 2.2);



	// Subtle secondary 45-degree micro-rays

	vec2 diag = mat2(vec2(0.7071, -0.7071), vec2(0.7071, 0.7071)) * uv;

	float diag_rays = (

		exp(-abs(diag.y) * (sharpness * 1.05)) * exp(-abs(diag.x) * 5.0) +

		exp(-abs(diag.x) * (sharpness * 1.05)) * exp(-abs(diag.y) * 5.0)

	) * 0.28;



	// Tight pinpoint specular core (avoids washing out the bevel into a white blob)

	float core = exp(-dist * 14.5) * 1.15;

	float blue_halo = exp(-dist * 4.5) * 0.38;



	float white_star = clamp(ray_x + ray_y + diag_rays + core, 0.0, 1.6);

	float edge_fade = smoothstep(1.0, 0.25, dist);



	vec3 col = (star_color.rgb * white_star + halo_color.rgb * blue_halo) * intensity * shimmer * edge_fade;

	ALBEDO = col;

	ALPHA = clamp((white_star + blue_halo) * intensity * edge_fade, 0.0, 1.0);

}

