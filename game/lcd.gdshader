shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D feed : filter_linear;
uniform vec2 focus_uv = vec2(0.5);
uniform float focus_lock = 0.0;
uniform float aim = 0.0;
uniform float blackout = 0.0;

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
	ALBEDO = mix(image, vec3(0.013, 0.022, 0.025), blackout * 0.92);
}
