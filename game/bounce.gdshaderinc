// Eight XZ slices packed horizontally. Bilinear reads plus a Y lerp yield
// continuous incident light without requiring 3D texture support on web.
uniform sampler2D bounce_atlas : filter_linear, repeat_disable;
uniform float bounce_gain = 1.0;

vec3 station_light(vec3 world_point) {
	vec3 point = (world_point + vec3(25.2, -0.15, 92.4)) / vec3(0.80, 0.48, 0.80);
	point = clamp(point, vec3(0.0), vec3(63.0, 7.0, 123.0));
	vec2 uv = (point.xz + vec2(0.5)) / vec2(512.0, 124.0);
	uv.x += floor(point.y) * 0.125;
	vec3 a = texture(bounce_atlas, uv).rgb;
	vec3 b = texture(bounce_atlas, uv + vec2(0.125, 0.0)).rgb;
	vec3 encoded = mix(a, b, fract(point.y));
	return encoded * encoded * bounce_gain;
}
