shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D feed : filter_linear;
uniform vec2 focus_uv = vec2(0.5);
uniform float focus_lock = 0.0;
uniform float aim = 0.0;
uniform float capture_phase = 1.0;
uniform float write_activity = 0.0;
uniform float exposure_index = 0.0;
uniform float continuous = 0.0;
uniform float media_panel = 0.0;

float lines(vec2 point, vec2 half_size, vec2 extension, float width) {
	vec2 p = abs(point) - half_size;
	float h = (1.0 - smoothstep(width, width * 1.6, abs(p.y))) * step(-extension.x, p.x) * step(p.x, 0.0);
	float v = (1.0 - smoothstep(width, width * 1.6, abs(p.x))) * step(-extension.y, p.y) * step(p.y, 0.0);
	return max(h, v);
}

void fragment() {
	vec3 live_view = texture(feed, UV).rgb;
	live_view = pow(max(live_view, vec3(0.0)), vec3(0.88));
	vec2 p = UV - focus_uv;
	float guides = lines(p, vec2(0.095, 0.14), vec2(0.030, 0.045), 0.003) * aim;
	vec3 marker = mix(vec3(0.98, 0.75, 0.43), vec3(0.53, 0.94, 0.71), focus_lock);
	float edge = smoothstep(0.39, 0.72, length(UV - 0.5)) * 0.11;
	float glow = 0.008 * sin(UV.y * 520.0);
	vec3 image = mix(live_view * (1.0 - edge) + vec3(0.008, 0.014, 0.016) + glow, marker, guides);
	float card_plate = step(0.68, UV.x) * step(0.82, UV.y) * step(UV.x, 0.988) * step(UV.y, 0.974);
	image = mix(image, vec3(0.019, 0.038, 0.039), card_plate * 0.90);
	// A small recording bar moves with each exposure. The foreground
	// display cues never become part of the stored lens image.
	float curtain = (1.0 - smoothstep(0.035, 0.16, abs(UV.y - capture_phase))) * (1.0 - smoothstep(0.60, 1.0, capture_phase));
	image = mix(image, vec3(0.025, 0.042, 0.047), curtain * mix(0.62, 0.13, continuous));
	float record_strip = step(UV.y, 0.115);
	image = mix(image, vec3(0.018, 0.047, 0.045), record_strip * write_activity * 0.88);
	float anchor = mod(exposure_index * 0.13 + capture_phase * 0.62, 1.0);
	float progress = step(0.60, UV.x) * step(UV.x, 0.958) * step(0.031, UV.y) * step(UV.y, 0.052);
	float fill = step(UV.x, 0.60 + anchor * 0.358);
	image = mix(image, mix(vec3(0.10, 0.19, 0.19), vec3(0.48, 0.93, 0.77), fill), progress * write_activity);
	float dialog = step(0.18, UV.y) * step(UV.y, 0.78);
	vec3 panel = mix(image * 0.18, vec3(0.055, 0.040, 0.024), dialog * 0.90);
	float rule = (1.0 - smoothstep(0.003, 0.011, abs(UV.y - 0.19))) + (1.0 - smoothstep(0.003, 0.011, abs(UV.y - 0.77)));
	panel = mix(panel, vec3(0.68, 0.48, 0.25), clamp(rule, 0.0, 1.0) * 0.52);
	ALBEDO = mix(image, panel, media_panel);
}
