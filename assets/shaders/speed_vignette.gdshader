shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered * vec2(1.0, 1.15));
	float vig = smoothstep(0.42, 0.82, dist);

	float angle = atan(centered.y, centered.x);
	float rays = pow(abs(sin(angle * 22.0 + time_sec * 18.0)), 14.0);
	float ray_mask = smoothstep(0.36, 0.72, dist) * rays;

	float dark_alpha = vig * intensity * 0.48;
	float line_alpha = ray_mask * intensity * 0.22;

	vec3 col = mix(vec3(0.02, 0.01, 0.04), vec3(1.0, 0.92, 0.78), clamp(line_alpha * 3.0, 0.0, 1.0));
	COLOR = vec4(col, clamp(dark_alpha + line_alpha, 0.0, 0.65));
}
