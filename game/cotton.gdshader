shader_type spatial;
render_mode cull_disabled;
uniform vec4 tint : source_color;
uniform bool ribbed;
varying vec3 rest;

void vertex() {
	rest = VERTEX;
}

void fragment() {
	vec2 cloth = vec2(rest.x + .17 * rest.z, rest.y + .32 * rest.z);
	vec2 thread = cloth * vec2(1370.0, 905.0);
	float fade = 1.0 - smoothstep(1.0,3.2,length(fwidth(thread)));
	float stitch = sin(thread.x + .85*cos(thread.y)) * cos(thread.y);
	float rib = sin(cloth.y * 452.0 + sin(cloth.x * 17.0));
	float relief = (ribbed ? .06*rib : .0) + .12*stitch;
	ALBEDO = tint.rgb * (1.0 + relief * fade);
	ROUGHNESS = .83 - relief * fade;
	RIM = .26;
	RIM_TINT = .85;
}
