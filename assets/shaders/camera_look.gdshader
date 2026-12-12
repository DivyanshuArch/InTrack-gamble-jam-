shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform float brightness : hint_range(0.5, 1.5) = 1.0;
uniform float contrast : hint_range(0.5, 1.8) = 1.0;
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float warmth : hint_range(-0.3, 0.3) = 0.0;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.0;
uniform float vignette_softness : hint_range(0.1, 0.9) = 0.45;
uniform float grain_amount : hint_range(0.0, 0.15) = 0.0;
uniform float chromatic_aberration : hint_range(0.0, 0.01) = 0.0;
uniform float posterize_levels : hint_range(0.0, 32.0) = 0.0;

float rand(vec2 co) {
	return fract(sin(dot(co, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 from_center = uv - vec2(0.5);

	vec3 col;
	if (chromatic_aberration > 0.0001) {
		vec2 ca_off = from_center * chromatic_aberration;
		float r = texture(screen_tex, uv + ca_off).r;
		float g = texture(screen_tex, uv).g;
		float b = texture(screen_tex, uv - ca_off).b;
		col = vec3(r, g, b);
	} else {
		col = texture(screen_tex, uv).rgb;
	}

	col *= brightness;
	col = (col - 0.5) * contrast + 0.5;

	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, saturation);

	col.r += warmth * 0.25;
	col.b -= warmth * 0.25;

	col = mix(col, col * tint_color.rgb, tint_strength);

	if (posterize_levels >= 2.0) {
		col = floor(clamp(col, 0.0, 1.0) * posterize_levels + 0.5) / posterize_levels;
	}

	if (vignette_strength > 0.001) {
		float d = length(from_center * vec2(1.0, 1.15));
		float v = smoothstep(0.75 - vignette_softness, 0.78, d);
		col *= 1.0 - v * vignette_strength;
	}

	if (grain_amount > 0.001) {
		col += (rand(uv + fract(TIME)) - 0.5) * grain_amount;
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
