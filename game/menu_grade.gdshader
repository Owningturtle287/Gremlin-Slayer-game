shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 uv = UV;
	float left = (1.0 - smoothstep(0.24, 0.82, uv.x)) * 0.92;
	float edge = smoothstep(0.23, 0.68, length((uv - 0.5) * vec2(0.84, 1.04))) * 0.38;
	float bottom = smoothstep(0.72, 1.03, uv.y) * 0.45;
	float vignette = clamp(max(left, edge) + bottom, 0.0, 0.97);
	float grain = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	COLOR = vec4(vec3(0.035, 0.047, 0.051) + (grain - 0.5) * 0.024, vignette);
}
