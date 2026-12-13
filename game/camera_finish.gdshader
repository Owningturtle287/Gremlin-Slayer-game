shader_type spatial;

// Fine bead blasting in object space, with wider grain on the rubber grip.
uniform vec4 base : source_color;
uniform float metal;
uniform float grain;
uniform float finish;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 p = floor(local * (800.0 - 330.0 * grain));
	vec3 q = fract(p * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	float speckle = fract((q.x + q.y) * q.z) - 0.5;
	float detail = 1.0 - smoothstep(0.00065, 0.0042, length(fwidth(local)));
	float n = speckle * detail;
	ALBEDO = base.rgb * (1.0 + n * (0.25 + grain * 0.28));
	ROUGHNESS = clamp(finish + n * 0.22, 0.16, 0.95);
	METALLIC = metal;
	SPECULAR = mix(0.48, 0.31, grain);
}
