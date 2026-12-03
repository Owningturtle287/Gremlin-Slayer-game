shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

uniform vec2 variation = vec2(1.0);
uniform vec4 water_tint : source_color = vec4(0.17, 0.24, 0.25, 1.0);

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(25.13, 73.58))) * 43758.55);
}

float wet_edge(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = fract(p);
	blend = blend * blend * (3.0 - 2.0 * blend);
	float lower = mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), blend.x);
	float upper = mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + vec2(1.0, 1.0)), blend.x);
	return mix(lower, upper, blend.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float edge = length(p * vec2(0.97, 0.96));
	edge += (wet_edge(UV * 10.0 + variation) - 0.47) * 0.26;
	edge += (wet_edge(UV * 36.0 - variation * 0.8) - 0.5) * 0.095;
	float water = 1.0 - smoothstep(0.65, 0.92, edge);
	vec2 shift = p + vec2(0.22, -0.31);
	float radius = length(shift);
	float ring = cos(radius * 39.0 - TIME * 2.75) * exp(-radius * 2.4) * 0.075;
	float ambient_ripple = cos(p.x * 21.0 + p.y * 14.0 + TIME * 0.78) * 0.017;
	NORMAL_MAP = vec3(vec2(0.5) + normalize(shift + vec2(0.0001)) * ring + ambient_ripple, 1.0);
	NORMAL_MAP_DEPTH = 0.51;
	ALBEDO = water_tint.rgb;
	METALLIC = 0.05;
	SPECULAR = 0.76;
	ROUGHNESS = mix(0.34, 0.16, water);
	ALPHA = water * 0.79;
}
