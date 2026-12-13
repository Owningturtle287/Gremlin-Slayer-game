shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D feed : filter_linear;
uniform float half_extent;
uniform float plus_size;
uniform float stroke;
uniform float ring;
uniform float dots;
uniform float corner;
uniform float confirmation;
uniform float focus_lock = 0.0;
uniform float aim = 0.0;
uniform float capture_phase = 1.0;
uniform float write_activity = 0.0;
uniform float exposure_index = 0.0;
uniform float continuous = 0.0;
uniform float media_panel = 0.0;

float sight(vec2 offset) {
	vec2 p = abs(offset);
	float hi = max(p.x, p.y);
	float lo = min(p.x, p.y);
	float crosshair = max(hi - plus_size, lo - stroke);
	float bracket = max(max(abs(hi - 1.0) - stroke, 1.0 - corner - lo), lo - 1.0);
	float angle = atan(p.y, max(p.x, 0.000001));
	float step_size = TAU / dots;
	float a = round(angle / step_size) * step_size;
	float stipple = length(p - vec2(cos(a), sin(a)) * ring) - 1.32 * stroke;
	return min(min(crosshair, bracket), stipple);
}

void fragment() {
	vec3 live_view = texture(feed, UV).rgb;
	live_view = pow(max(live_view, vec3(0.0)), vec3(0.88));
	vec2 p = (UV - 0.5) * vec2(1.6, 1.0) / half_extent;
	float d = sight(p);
	float aa = max(0.001, 0.62 * fwidth(p.y));
	float guides = (1.0 - smoothstep(-aa, aa, d)) * aim;
	float shadow = (1.0 - smoothstep(0.0, 2.5 * aa, d)) * aim;
	vec3 marker = mix(vec3(0.94, 0.97, 0.94), vec3(0.50, 1.0, 0.74), focus_lock);
	marker = mix(marker, vec3(1.0, 0.45, 0.12), confirmation);
	float edge = smoothstep(0.39, 0.72, length(UV - 0.5)) * 0.11;
	float glow = 0.008 * sin(UV.y * 520.0);
	vec3 image = mix((live_view * (1.0 - edge) + vec3(0.008, 0.014, 0.016) + glow) * (1.0 - 0.76 * shadow), marker, guides);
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
