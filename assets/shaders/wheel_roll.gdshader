shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_texture : source_color, filter_nearest;
uniform float spin_angle = 0.0;
uniform float blur_amount : hint_range(0.0, 1.0) = 0.0;
uniform float tread_count = 14.0;
uniform float spoke_count = 5.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec3 base = texture(albedo_texture, UV).rgb;
	float r = length(local_pos.yz);
	float angle = atan(local_pos.y, local_pos.z) + spin_angle;

	float luma = dot(base, vec3(0.299, 0.587, 0.114));
	float is_tire = 1.0 - smoothstep(0.28, 0.42, luma);

	float tread_wave = sin(angle * tread_count) * 0.5 + 0.5;
	float tread_shade = mix(0.76, 1.08, smoothstep(0.35, 0.65, tread_wave));
	tread_shade = mix(tread_shade, 0.96, blur_amount * 0.65);

	float spoke_wave = abs(sin(angle * spoke_count * 0.5));
	float spoke_shade = mix(0.84, 1.12, smoothstep(0.25, 0.75, spoke_wave));
	spoke_shade = mix(spoke_shade, 1.02, blur_amount * 0.7);

	float radial_mask = smoothstep(0.03, 0.06, r);
	float detail = mix(spoke_shade, tread_shade, is_tire);
	vec3 final_col = base * mix(1.0, detail, radial_mask);

	ALBEDO = final_col;
	ROUGHNESS = mix(0.45, 0.85, is_tire);
	METALLIC = mix(0.2, 0.02, is_tire);
}
