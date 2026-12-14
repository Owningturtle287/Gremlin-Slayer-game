shader_type spatial;
#include "res://game/bounce.gdshaderinc"

uniform sampler2D finish_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color;
uniform float base_roughness;
uniform float metalness;
uniform bool concrete;
uniform int style;
uniform sampler2D wear_map : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 world_point;
varying vec3 world_axis;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_axis = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// A brushed lip outside a dark, recessed joint. Fade both together at
// distance, especially in the second view on the small LCD.
float joint(float d, float w, float px) {
	return (1.0 - smoothstep(w, w + px, d)) * (1.0 - smoothstep(0.016, 0.068, px));
}

void fragment() {
	vec3 n = normalize(world_axis);
	vec3 a = abs(n);
	bool side = a.x > a.z && a.x > a.y;
	vec3 tangent = side ? vec3(0.0,0.0,-1.0) : vec3(1.0,0.0,0.0);
	vec3 bitangent = normalize(cross(n,tangent));
	tangent = cross(bitangent,n);
	// Use the same grain scale on differently sized panels. The secondary
	// low-frequency field crosses joints so adjacent panels age differently.
	vec2 m = side ? world_point.zy : (a.y > a.z ? world_point.xz : world_point.xy);
	vec2 uv = vec2(dot(tangent,world_point),dot(bitangent,world_point)) * 0.78;
	vec3 base = texture(finish_map,uv).rgb;
	vec3 relief = texture(wear_map, m * 0.45).rgb;
	vec3 stain = texture(wear_map, (m.yx + world_point.xz * .17) * 0.084).rgb;
	float px = max(.0004, max(fwidth(m.x), fwidth(m.y)));
	float mineral = relief.r - .5;
	float streak = mix(stain.g, relief.g, .66);
	float etched = smoothstep(.075, .52, relief.b);
	float grime = (1.0 - smoothstep(.02, .36 + .55 * streak, world_point.y)) * (1.0 - a.y);
	float wear = smoothstep(.52, .91, streak + .18 * etched + grime * .22);
	float rough = base_roughness + mineral * .21 - grime * .14 + (stain.r-.5)*.27;
	float metal = metalness;
	vec3 color = tint.rgb * base * (.98 + mineral*.53 + (stain.g-.5)*.32);
	float cut = 0.0;
	float lip = 0.0;
	float polish = 0.0;
	// Distinct welded panels, sealed resin paving and clinical wall tile.
	bool clinical = (world_point.x > 8.0 && world_point.z < -21.0) ||
			(abs(world_point.x) <= 8.0 && world_point.z < -63.0);
	if (style == 1 || style == 2 || style == 3) {
		bool floor_face = style == 1;
		bool ceiling = style == 2 && n.y < -.95;
		vec2 pitch = floor_face ? vec2(1.6) : vec2(2.0, 1.85);
		if (clinical) {
			pitch = floor_face ? vec2(.80) : vec2(.8,.46);
			color *= vec3(1.17,1.34,1.29);
			rough -= .095;
		}
		if (ceiling) {
			pitch = vec2(1.2,.60);
			color *= .78;
		}
		vec2 tile = m / pitch;
		vec2 edge = (.5 - abs(fract(tile)-.5)) * pitch;
		float d = min(edge.x,edge.y);
		float bevel = (floor_face || clinical ? .0038 : .007) * (.89 + relief.r * .26);
		cut = joint(d,bevel,px);
		lip = joint(d,bevel+.008,px) - cut;
		vec2 key = floor(tile);
		float shift = fract(dot(key, vec2(.3873,.7341)));
		color *= .93 + .14 * shift;
		if (floor_face) {
			// More polished and scuffed along the traffic lanes.
			float lane = 1.0 - smoothstep(1.0,2.8,abs(mod(m.x + 8.0,16.0)-8.0));
			polish = smoothstep(.22,.78,stain.r*.47 + stain.g*.36 + lane*.21);
			rough = mix(rough,.195+.12*streak,polish);
			color *= 1.14 - .18*polish + .28*etched;
		} else if (!clinical && !ceiling) {
			// Circular tie recesses in poured concrete, capped fasteners on trim.
			float hole = length(edge - vec2(.121,.117));
			cut = max(cut,joint(hole, .024,px));
			lip += joint(hole,.034,px) - joint(hole,.023,px);
			color *= 1.09 - .27*wear;
		}
	}
	if (!concrete || style == 3) {
		// Flaked enamel and exposed nickel take sharper highlights.
		float chip = clamp(etched + .62*wear,0.0,1.0);
		color = mix(color,vec3(.19,.177,.146) * (.59 + mineral),chip*.54);
		color = mix(color,vec3(.096,.036,.015),wear*.44);
		metal = mix(metal,.72,chip);
		rough -= .15*etched;
	}
	if (style == 4) {
		color *= 1.0 - .72 * smoothstep(.43,.84,relief.b + .47*streak);
	}
	color *= (1.0 - grime*.35) * (1.0 - cut*.76 + lip*.39);
	ALBEDO = max(color,vec3(.0));
	ROUGHNESS = clamp(rough + .19*cut - .10*lip, .145, .98);
	METALLIC = metal;
	// Perturb the view-space normal using derivatives of the same height
	// field as the joints. This also works on the ends of rotated fittings.
	float height = mineral * .00065 - etched * .00053 - cut * .006 + lip * .0018;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 tx = cross(dy, NORMAL);
	vec3 ty = cross(NORMAL, dx);
	float det = dot(dx,tx);
	vec3 grad = (tx*dFdx(height) + ty*dFdy(height)) * sign(det);
	vec3 bumped = NORMAL;
	if (concrete) {
		vec2 slope = texture(concrete_normal, uv).rg * 2.0 - 1.0;
		bumped += mat3(VIEW_MATRIX) * (tangent * slope.x + bitangent * slope.y) * (.44 - polish*.23);
	}
	NORMAL = normalize(bumped - grad / max(abs(det),1e-9));
	EMISSION = ALBEDO * station_light(world_point + n*.29) * (1.0-.65*metal);
}
