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
		EMISSION = COLOR.rgb * vec3(0.60, 0.29, 0.10);
	} else {
		vec3 weights = pow(abs(normalize(rest_normal)), vec3(5.0));
		weights /= weights.x + weights.y + weights.z;
		float frequency = surface_kind == 1 ? 1.62 : 3.02;
		vec3 coord = rest_position * frequency;
		vec3 detail = weights.x * texture(relief, coord.yz).rgb
				+ weights.y * texture(relief, coord.xz).rgb
				+ weights.z * texture(relief, coord.xy).rgb;
		float height = surface_kind == 1 ? detail.g : dot(detail.rg, vec2(0.81, 0.19));
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 rx = cross(dy, NORMAL);
		vec3 ry = cross(NORMAL, dx);
		float det = dot(dx, rx);
		vec3 gradient = sign(det) * (rx * dFdx(height) + ry * dFdy(height));
		float strength = surface_kind == 1 ? 0.0017 : 0.0039;
		NORMAL = normalize(NORMAL * max(abs(det), 0.000000001) - strength * gradient);
		float crest = smoothstep(0.24, 0.78, height);
		ALBEDO *= mix(0.37, 1.22, crest) * mix(0.70, 1.39, detail.b);
		EMISSION = ALBEDO * station_light(world_point);
		if (surface_kind == 1) {
			float rim = pow(1.0 - max(0.0, dot(NORMAL, VIEW)), 2.2);
			EMISSION += rim * ALBEDO * vec3(0.28, 0.16, 0.072);
			BACKLIGHT = ALBEDO * vec3(0.56, 0.29, 0.17);
		}
		ROUGHNESS = surface_kind == 1 ? 0.63 : mix(0.79, 0.33, crest * (0.69 + detail.g * 0.39));
		SPECULAR = 0.38;
	}
}
