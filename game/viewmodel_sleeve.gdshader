shader_type spatial;
render_mode cull_disabled;

uniform vec3 wrist;
uniform vec3 elbow;
uniform vec3 shoulder;
uniform vec3 bend_normal;
uniform vec4 cloth_color : source_color = vec4(1.0);
uniform float cloth_roughness = 0.87;
uniform bool vertex_tint = false;

varying vec2 cloth_uv;
varying vec2 seam_coords;
varying float nap;

void vertex() {
	float theta = atan(VERTEX.y,VERTEX.x);
	cloth_uv = vec2(theta*64.0, -VERTEX.z*1660.0);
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
	// Hold the cuff against the wrist. Build volume up the outside of
	// the forearm, taper into the elbow and round the upper sleeve.
	float belly = smoothstep(.045,.31,progress) * (1.0 - smoothstep(.32,.53,progress));
	float bicep = smoothstep(.49,.76,progress);
	float cuff = 1.0 - smoothstep(.085,.14,progress);
	float inside = dot(across,normalize(upper_arm));
	float crease = exp(-pow(abs((progress-.445)*14.0),2.0));
	float fold = sin(137.0*progress + 3.2*cos(theta)) * crease * abs(inside);
	vec2 thickness = vec2(1.16,1.20) + vec2(.25,.17)*belly + bicep*vec2(.22,.26);
	thickness -= vec2(.115,.13)*cuff;
	thickness += .048*fold - .043*crease;
	vec2 section_xy = VERTEX.xy * thickness;
	section_xy.x += belly*.005 + .003*bicep;
	seam_coords = vec2(sin(theta - 1.12),progress);
	nap = .95 + .046*cos(8.0*theta+progress*33.0) + .08*fold;
	VERTEX = center + section * vec3(section_xy, 0.0);
	NORMAL = normalize(section * vec3(NORMAL.xy/thickness, NORMAL.z * .47 + .095*fold));
}

void fragment() {
	vec3 textile = vertex_tint ? COLOR.rgb : cloth_color.rgb;
	// Double topstitch, ribbed wrist binding, and a diagonal twill. Fade
	// the individual threads before they can shimmer at smaller scales.
	vec2 footprint = fwidth(cloth_uv);
	float detail = 1.0 - smoothstep(.95, 3.0, max(footprint.x, footprint.y));
	float weave = cos(cloth_uv.x - cloth_uv.y) * sin(cloth_uv.y * 1.2);
	float rib = sin(cloth_uv.x*.75);
	float edging = abs(abs(seam_coords.x)-.06);
	float aa = max(.004,fwidth(seam_coords.x));
	float seam = 1.0 - smoothstep(.012,.012 + aa,edging);
	float stitch = smoothstep(-.28,.1,cos(cloth_uv.y*.83));
	float cuff = 1.0 - smoothstep(.085,.12,seam_coords.y);
	float thread = mix(weave,rib,cuff) * detail;
	textile *= nap * (1.0 + .23*thread) * (1.0 - .18*seam);
	textile += vec3(.12,.107,.075) * seam * stitch * detail * (1.0 - cuff);
	ALBEDO = textile;
	ROUGHNESS = cloth_roughness - .067 * thread;
	RIM = .21;
	RIM_TINT = .82;
}
