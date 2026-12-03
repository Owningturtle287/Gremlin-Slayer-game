shader_type spatial;

uniform sampler2D relief : filter_linear_mipmap, repeat_enable;
uniform int surface_kind;
varying vec3 rest_position;
varying vec3 rest_normal;

void vertex() {
	rest_position = VERTEX;
	rest_normal = NORMAL;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	if (surface_kind == 2) {
		ROUGHNESS = 0.23;
		EMISSION = COLOR.rgb * vec3(0.27, 0.11, 0.04);
	} else {
		vec3 weights = pow(abs(normalize(rest_normal)), vec3(5.0));
		weights /= weights.x + weights.y + weights.z;
		float frequency = surface_kind == 1 ? 1.95 : 3.35;
		vec3 coord = rest_position * frequency;
		float height = dot(weights, vec3(texture(relief, coord.yz).r,
			texture(relief, coord.xz).r, texture(relief, coord.xy).r));
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 rx = cross(dy, NORMAL);
		vec3 ry = cross(NORMAL, dx);
		float det = dot(dx, rx);
		vec3 gradient = sign(det) * (rx * dFdx(height) + ry * dFdy(height));
		float strength = surface_kind == 1 ? 0.0013 : 0.00195;
		NORMAL = normalize(NORMAL * max(abs(det), 0.000000001) - strength * gradient);
		ALBEDO *= mix(0.55, 1.34, height);
		ROUGHNESS = mix(0.86, 0.52, height);
		SPECULAR = 0.38;
	}
}
