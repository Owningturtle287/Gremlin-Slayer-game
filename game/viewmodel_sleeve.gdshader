shader_type spatial;
render_mode cull_disabled;

uniform vec3 wrist;
uniform vec3 elbow;
uniform vec3 shoulder;
uniform vec3 bend_normal;
uniform vec4 cloth_color : source_color = vec4(1.0);
uniform float cloth_roughness = 0.87;
uniform bool vertex_tint = false;

void vertex() {
	float progress = clamp(-VERTEX.z / 0.36, 0.0, 1.0);
	const float bend_start = 0.38;
	const float bend_end = 0.62;
	vec3 forearm = elbow - wrist;
	vec3 upper_arm = shoulder - elbow;
	vec3 center;
	vec3 tangent;
	if (progress < bend_start) {
		center = wrist + forearm * (2.0 * progress);
		tangent = forearm;
	} else if (progress > bend_end) {
		center = elbow + upper_arm * (2.0 * progress - 1.0);
		tangent = upper_arm;
	} else {
		vec3 entry = wrist + forearm * (2.0 * bend_start);
		vec3 exit = elbow + upper_arm * (2.0 * bend_end - 1.0);
		float blend = (progress - bend_start) / (bend_end - bend_start);
		center = mix(mix(entry, elbow, blend), mix(elbow, exit, blend), blend);
		tangent = mix(elbow - entry, exit - elbow, blend);
	}

	vec3 along = normalize(tangent);
	vec3 across = normalize(cross(along, bend_normal));
	mat3 section = mat3(across, cross(across, along), -along);
	float thickness = mix(1.0, 1.18, smoothstep(0.4, 1.0, progress));
	VERTEX = center + section * vec3(VERTEX.xy * thickness, 0.0);
	NORMAL = normalize(section * vec3(NORMAL.xy, NORMAL.z * 0.42));
}

void fragment() {
	ALBEDO = vertex_tint ? COLOR.rgb : cloth_color.rgb;
	ROUGHNESS = cloth_roughness;
}
