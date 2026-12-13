shader_type canvas_item;

uniform float side;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = smoothstep(0.34, 1.16, length(p));
	COLOR = vec4(0.75, 0.055, 0.028, COLOR.a * edge * (0.51 + 0.38 * p.x * side));
}
