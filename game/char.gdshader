shader_type spatial;
render_mode cull_disabled;
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform float elapsed;
uniform vec2 offset;
uniform float burn_start;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

void fragment() {
	// Bind the burn to the sculpt so patches travel with the falling limbs.
	vec2 p = (local_point.xy + local_point.z * vec2(0.67, -0.86)) * 1.94;
	vec3 n = texture(turbulence, p + offset).rgb;
	float grain = dot(n, vec3(0.58, 0.28, 0.14));
	float front = smoothstep(burn_start, 1.78, elapsed) * 1.32 - 0.16;
	float edge = grain - front;
	if (edge < 0.0) {
		discard;
	}
	float charred = smoothstep(0.0, 0.22, elapsed - 0.27 * grain);
	float ember = (1.0 - smoothstep(0.0, 0.086, edge)) + 0.37 * smoothstep(0.61, 0.82, n.g) * charred;
	float cooling = 1.0 - smoothstep(0.72, 1.58, elapsed);
	vec3 ash = vec3(0.019, 0.015, 0.014) + vec3(0.32 * n.b * (1.0 - cooling));
	ALBEDO = mix(COLOR.rgb, ash, charred);
	ROUGHNESS = 0.92;
	EMISSION = vec3(2.9, 0.40, 0.018) * (ember + charred * 0.16 * n.b) * cooling;
}
