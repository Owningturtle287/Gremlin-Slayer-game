shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;

uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform float clock;
uniform float gust;
varying vec3 particle;

void vertex() {
	float age = clock - INSTANCE_CUSTOM.x;
	float life = clamp(age * INSTANCE_CUSTOM.y, 0.0, 1.0);
	float kind = INSTANCE_CUSTOM.z;
	float seed = INSTANCE_CUSTOM.w;
	particle = vec3(life, kind, seed);
	float phase = TAU * seed;
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 up = vec3(0.0, 1.0, 0.0);
	float angle = phase + age * (seed - 0.5) * 2.2;
	vec2 size;
	if (kind < 0.5) {
		// Slowly expanding detached smoke, bending into the rising column.
		origin += up * age * (0.45 + 0.32 * seed);
		origin.xz += vec2(sin(phase + age * 3.0), cos(phase)) * age * 0.23;
		origin.x += gust*age*age;
		size = vec2((0.085 + 0.40 * life) * (0.76 + seed * 0.55));
	} else if (kind < 1.5) {
		origin += up * (0.045 + age * (0.63 + seed * 0.68));
		origin.xz += vec2(sin(phase), cos(phase)) * age * 0.24;
		angle = gust + .22*sin(phase + age*9.0);
		origin.x -= gust*age*.52;
		size = vec2(0.21, 0.46) * (0.73 + 0.55 * seed) * (1.0 - 0.48 * life);
	} else if (kind > 2.5) {
		// Ballistic pin sparks fan out on ignition and on floor contact.
		float speed = 1.18 + 1.34*fract(19.0*seed);
		origin.xz += vec2(sin(phase),cos(phase))*speed*age*(1.0-.36*life);
		float rise = 1.1 + 1.9*fract(37.0*seed);
		origin.y = max(.014, origin.y + age*(rise - 4.9*age));
		vec3 velocity = mat3(VIEW_MATRIX)*vec3(sin(phase)*speed,rise-9.8*age,cos(phase)*speed);
		angle = atan(velocity.x,velocity.y + .0001);
		size = vec2(.008,.008+.026*length(velocity.xy)*(1.0-life));
	} else {
		// Incandescent chips rise, tumble and cool to grey flakes.
		origin += up * max(0.0, age * (1.13 + seed * 0.89 - age * 1.32));
		origin.xz += vec2(sin(phase + life), cos(phase)) * age * (0.28 + seed * 0.36);
		angle += age * 9.0;
		size = vec2(0.009 + 0.009 * abs(cos(angle)), 0.022) * (0.55 + seed);
	}
	vec2 offset = VERTEX.xy * size * step(0.0, age) * (1.0 - step(1.0, life));
	offset = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * offset;
	VERTEX = (VIEW_MATRIX * vec4(origin, 1.0)).xyz + vec3(offset, 0.0);
}

void fragment() {
	float life = particle.x;
	float seed = particle.z;
	vec2 p = UV - 0.5;
	vec2 advect = vec2(seed, life * 0.33 + seed * 1.71);
	vec3 n = texture(turbulence, p * 0.69 + advect).rgb;
	float detail = texture(turbulence, UV + n.rg * 0.21 - advect * 0.54).g;
	float density = n.r * 0.52 + n.g * 0.27 + detail * 0.21;
	float fade = smoothstep(0.0, 0.09, life) * (1.0 - smoothstep(0.46, 1.0, life));
	if (particle.y < 0.5) {
		float cloud = density - 1.64 * dot(p, p) - 0.18;
		ALBEDO = mix(vec3(0.095, 0.10, 0.11), vec3(0.62, 0.65, 0.68), density);
		ALPHA = 0.51 * smoothstep(0.0, 0.46, cloud) * fade * (1.0 - smoothstep(0.34, 0.5, length(p)));
	} else if (particle.y < 1.5) {
		p.x += (n.g - 0.5) * 0.34 * (1.0 - UV.y);
		float heat = density * 0.52 + 0.68 - length(p * vec2(1.96 - UV.y, 1.56)) - 0.35 * (1.0 - UV.y);
		vec3 fire = mix(vec3(1.16, 0.035, 0.002), vec3(3.1, 0.56, 0.015), smoothstep(0.09, 0.47, heat));
		ALBEDO = mix(fire, vec3(4.2, 2.65, 0.71), smoothstep(0.42, 0.70, heat));
		ALPHA = smoothstep(0.06, 0.32, heat) * fade * (1.0 - smoothstep(0.37, 0.50, length(UV - 0.5)));
	} else if (particle.y > 2.5) {
		ALBEDO = mix(vec3(4.8,2.3,.61), vec3(1.45,.083,.009), smoothstep(.02,.73,life));
		ALPHA = fade * (1.0 - smoothstep(.22,.49,length(p)));
	} else {
		ALBEDO = mix(vec3(3.50, 0.57, 0.032), vec3(0.27 + 0.28 * seed), smoothstep(0.02, 0.65, life));
		ALPHA = fade * (1.0 - smoothstep(0.28, 0.5, length(p) + 0.15 * (n.g - 0.5)));
	}
}
