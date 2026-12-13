shader_type spatial;
#include "res://game/bounce.gdshaderinc"

uniform sampler2D finish_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color;
uniform float base_roughness;
uniform float metalness;
uniform bool concrete;

varying vec3 world_point;
varying vec3 world_axis;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_axis = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// The station is built from hard-surface primitives. Choose the dominant
	// plane per face so walls, floor and crates need one albedo read each.
	vec3 n = normalize(world_axis);
	vec3 a = abs(n);
	vec3 tangent = a.x > a.z && a.x > a.y ? vec3(0.0,0.0,-1.0) : vec3(1.0,0.0,0.0);
	vec3 bitangent = normalize(cross(n, tangent));
	tangent = cross(bitangent, n);
	vec2 uv = vec2(dot(tangent, world_point), dot(bitangent, world_point)) * 0.78;
	vec3 detail = texture(finish_map, uv).rgb;
	float grit = dot(detail, vec3(0.27, 0.55, 0.18));
	float grime = (1.0 - smoothstep(0.0, 0.63, world_point.y)) * (1.0 - a.y);
	ALBEDO = tint.rgb * detail * (1.0 - grime * 0.31);
	ROUGHNESS = clamp(base_roughness + (0.54 - grit) * 0.36 - grime * 0.11, 0.16, 0.98);
	METALLIC = metalness;
	if (concrete) {
		vec2 slope = texture(concrete_normal, uv).rg * 2.0 - 1.0;
		vec3 bumped = normalize(n + 0.57 * (tangent * slope.x + bitangent * slope.y));
		NORMAL = normalize(mat3(VIEW_MATRIX) * bumped);
	}
	vec3 bounced = station_light(world_point + n * 0.29);
	EMISSION = ALBEDO * bounced * (1.0 - 0.65 * metalness);
}
