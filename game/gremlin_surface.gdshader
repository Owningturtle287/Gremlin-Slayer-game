shader_type spatial;
#include "res://game/bounce.gdshaderinc"

uniform sampler2D relief : filter_linear_mipmap, repeat_enable;
uniform int surface_kind;
varying vec3 world_point;
varying vec3 rest_position;
varying vec3 rest_normal;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rest_position = VERTEX;
	rest_normal = NORMAL;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	if (surface_kind == 2) {
		ROUGHNESS = 0.23;
		EMISSION = COLOR.rgb * vec3(0.48, 0.16, 0.05);
	} else {
		vec3 weights = pow(abs(normalize(rest_normal)), vec3(5.0));
		weights /= weights.x + weights.y + weights.z;
		float frequency = surface_kind == 1 ? 1.85 : 2.40;
		vec3 coord = rest_position * frequency;
		float height = dot(weights, vec3(texture(relief, coord.yz).r,
			texture(relief, coord.xz).r, texture(relief, coord.xy).r));
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 rx = cross(dy, NORMAL);
		vec3 ry = cross(NORMAL, dx);
		float det = dot(dx, rx);
		vec3 gradient = sign(det) * (rx * dFdx(height) + ry * dFdy(height));
		float strength = surface_kind == 1 ? 0.0010 : 0.00325;
		NORMAL = normalize(NORMAL * max(abs(det), 0.000000001) - strength * gradient);
		float scale = smoothstep(0.23, 0.71, height);
		ALBEDO *= mix(0.34, 1.21, scale);
		EMISSION = ALBEDO * station_light(world_point);
		if (surface_kind == 1) {
			float rim = pow(1.0 - max(0.0, dot(NORMAL, VIEW)), 2.2);
			EMISSION += rim * ALBEDO * vec3(0.23, 0.084, 0.057);
			BACKLIGHT = ALBEDO * vec3(0.56, 0.29, 0.17);
		}
		ROUGHNESS = mix(0.88, 0.44, scale);
		SPECULAR = 0.38;
	}
}
