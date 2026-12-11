shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 center_color : source_color = vec3(0.085, 0.098, 0.125);
uniform float spot_radius : hint_range(0.5, 12.0) = 3.6;
uniform float coin_height : hint_range(0.0, 6.0) = 0.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float dist = length(local_pos.xz);

	// Smooth radial spotlight falloff into pure black (#000000)
	float spot = exp(-pow(dist / (spot_radius * 0.55), 2.0));

	// Soft contact shadow directly under the coin (tight when on table, fades/widens as it rises)
	float shadow_radius = mix(1.06, 1.85, clamp(coin_height / 2.5, 0.0, 1.0));
	float shadow_strength = mix(0.72, 0.12, clamp(coin_height / 2.0, 0.0, 1.0));
	float contact_shadow = 1.0 - shadow_strength * (1.0 - smoothstep(0.35, shadow_radius, dist));

	ALBEDO = center_color * spot * contact_shadow;
}
