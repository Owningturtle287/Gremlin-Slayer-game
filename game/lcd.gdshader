shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D feed : filter_linear, repeat_disable;
uniform float half_extent;
uniform float plus_size;
uniform float stroke;
uniform float ring;
uniform float dots;
uniform float corner;
uniform float confirmation;
uniform float snap = 0.0;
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
	float bracket = max(max(abs(hi - 1.0) - stroke, 1.0 - corner + 0.21 * snap - lo), lo - 1.0);
	float angle = atan(p.y, max(p.x, 0.000001));
	float step_size = TAU / dots;
	float a = round(angle / step_size) * step_size;
	float stipple = length(p - vec2(cos(a), sin(a)) * ring) - 1.32 * stroke;
	return min(min(crosshair, bracket), stipple);
}

// Apply visibility changes on the glass only. The photograph always gets
// the unmarked sensor texture. Lift the shadows without clipping the flash.
vec3 viewfinder(vec2 uv) {
	vec3 c = texture(feed, uv).rgb;
	// Integrate the area covered by a display pixel when the HD panel is
	// viewed at a steep reduction. Avoid aliasing without frame blending.
	vec2 across = dFdx(uv);
	vec2 down = dFdy(uv);
	vec2 pixels = vec2(textureSize(feed, 0));
	if (max(length(across*pixels), length(down*pixels)) > 2.35) {
		vec2 a = across * 0.36;
		vec2 b = down * 0.36;
		c += texture(feed, uv+a).rgb + texture(feed, uv-a).rgb
				+ texture(feed, uv+b).rgb + texture(feed, uv-b).rgb
				+ texture(feed, uv+a+b).rgb + texture(feed, uv+a-b).rgb
				+ texture(feed, uv-a+b).rgb + texture(feed, uv-a-b).rgb;
		c /= 9.0;
	} else {
		vec2 dx = vec2(1.0 / float(textureSize(feed, 0).x), 0.0);
		vec2 dy = vec2(0.0, 1.0 / float(textureSize(feed, 0).y));
		vec3 average = (texture(feed, uv + dx).rgb + texture(feed, uv - dx).rgb
				+ texture(feed, uv + dy).rgb + texture(feed, uv - dy).rgb) * 0.25;
		// Smooth fine noise within surfaces, retaining silhouettes. No
		// previous-frame samples, so a moving subject leaves no trail.
		vec3 detail = abs(average - c);
		float contrast = max(detail.r, max(detail.g, detail.b));
		c = mix(c, average, 0.48 * (1.0 - smoothstep(0.012, 0.085, contrast)));
	}
	c = max(c, vec3(0.0));
	float light = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float lift = mix(1.80, 1.70, aim);
	c *= lift / (1.0 + (lift - 1.0) * light);
	return pow(c, vec3(0.86)) + vec3(0.003, 0.006, 0.007);
}

void fragment() {
	vec3 live_view = viewfinder(UV);
	vec2 p = (UV - 0.5) * vec2(1.6, 1.0) / half_extent;
	float d = sight(p);
	float aa = max(0.001, 0.62 * fwidth(p.y));
	float guides = (1.0 - smoothstep(-aa, aa, d)) * aim;
	float shadow = (1.0 - smoothstep(0.0, 2.5 * aa, d)) * aim;
	vec3 marker = mix(vec3(0.94, 0.97, 0.94), vec3(0.50, 1.0, 0.74), focus_lock);
	marker = mix(marker, vec3(1.0, 0.45, 0.12), confirmation);
	vec3 image = mix(live_view * (1.0 - 0.80 * shadow), marker, guides);
	float echo = abs(length(p) - mix(0.85, ring, snap));
	image = mix(image, vec3(0.58, 0.91, 1.0), aim * snap * 0.78 * (1.0 - smoothstep(0.0, aa * 2.5, echo)));
	float card_plate = step(0.64, UV.x) * step(0.828, UV.y) * step(UV.x, 0.994) * step(UV.y, 0.99);
	image = mix(image, vec3(0.010, 0.022, 0.025), card_plate * 0.92);
	// A small recording bar moves with each exposure. The foreground
	// display cues never become part of the stored lens image.
	float curtain = (1.0 - smoothstep(0.035, 0.16, abs(UV.y - capture_phase))) * (1.0 - smoothstep(0.60, 1.0, capture_phase));
	image = mix(image, vec3(0.025, 0.042, 0.047), curtain * mix(0.42, 0.075, continuous) * (1.0 - aim));
	float record_strip = step(UV.y, 0.158);
	image = mix(image, vec3(0.018, 0.047, 0.045), record_strip * write_activity * 0.88);
	float anchor = mod(exposure_index * 0.13 + capture_phase * 0.62, 1.0);
	float progress = step(0.60, UV.x) * step(UV.x, 0.958) * step(0.066, UV.y) * step(UV.y, 0.09);
	float fill = step(UV.x, 0.60 + anchor * 0.358);
	image = mix(image, mix(vec3(0.10, 0.19, 0.19), vec3(0.48, 0.93, 0.77), fill), progress * write_activity);
	float dialog = step(0.18, UV.y) * step(UV.y, 0.78);
	vec3 panel = mix(image * 0.18, vec3(0.055, 0.040, 0.024), dialog * 0.90);
	float rule = (1.0 - smoothstep(0.003, 0.011, abs(UV.y - 0.19))) + (1.0 - smoothstep(0.003, 0.011, abs(UV.y - 0.77)));
	panel = mix(panel, vec3(0.68, 0.48, 0.25), clamp(rule, 0.0, 1.0) * 0.52);
	ALBEDO = mix(image, panel, media_panel);
}
