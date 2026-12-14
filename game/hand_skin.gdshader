shader_type spatial;

uniform sampler2D surface_detail : filter_linear_mipmap, repeat_enable;

void fragment() {
	// A small, bind-space relief over the sculpted tendons and palm creases.
	vec3 skin = texture(surface_detail, UV).rgb;
	float h = dot(skin, vec3(0.32, 0.21, 0.47));
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 rx = cross(dy, NORMAL);
	vec3 ry = cross(NORMAL, dx);
	float det = dot(dx, rx);
	vec3 gradient = sign(det) * (rx * dFdx(h) + ry * dFdy(h));
	NORMAL = normalize(NORMAL * max(abs(det), 0.0000000001) - gradient * 0.00028);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float warmth = smoothstep(.18,.74,skin.r*.7 + skin.g*.3);
	ALBEDO = COLOR.rgb * (.91 + .17*h) * mix(vec3(.99,1.01,1.025),vec3(1.10, .97,.95),warmth);
	ROUGHNESS = .48 + .20 * skin.g;
	SPECULAR = 0.29;
	BACKLIGHT = ALBEDO * vec3(0.48, 0.19, 0.08);
	EMISSION = ALBEDO * vec3(0.088, 0.029, 0.015) * rim;
}
