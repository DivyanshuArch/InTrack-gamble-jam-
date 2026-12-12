shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_texture : source_color, filter_nearest;

uniform vec4 body_color : source_color = vec4(1.0, 0.35, 0.25, 1.0);
uniform float recolor_strength : hint_range(0.0, 1.0) = 0.0;
uniform float hue_shift : hint_range(-0.5, 0.5) = 0.0;
uniform float saturation_mult : hint_range(0.0, 2.0) = 1.0;
uniform float min_saturation : hint_range(0.0, 0.8) = 0.32;
uniform float metallic : hint_range(0.0, 1.0) = 0.15;
uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

vec3 rgb_to_hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv_to_rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void fragment() {
	vec3 base = texture(albedo_texture, UV).rgb;
	vec3 hsv = rgb_to_hsv(base);

	float paint_mask = smoothstep(min_saturation - 0.06, min_saturation + 0.06, hsv.y);

	vec3 shifted_hsv = vec3(fract(hsv.x + hue_shift), clamp(hsv.y * saturation_mult, 0.0, 1.0), hsv.z);
	vec3 shifted_rgb = hsv_to_rgb(shifted_hsv);

	vec3 target_hsv = rgb_to_hsv(body_color.rgb);
	vec3 tinted_rgb = hsv_to_rgb(vec3(target_hsv.x, clamp(target_hsv.y * saturation_mult, 0.0, 1.0), hsv.z));

	vec3 painted = mix(shifted_rgb, tinted_rgb, recolor_strength);
	vec3 final_col = mix(base, painted, paint_mask);

	ALBEDO = final_col;
	METALLIC = mix(0.05, metallic, paint_mask);
	ROUGHNESS = mix(0.7, roughness, paint_mask);
	EMISSION = vec3(1.0, 0.85, 0.65) * flash_amount * 1.4;
}
