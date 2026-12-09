shader_type canvas_item;
render_mode unshaded;

// Local reflection layer only: the live labels are drawn afterwards.
uniform float sweep = -0.6;
void fragment() {
	vec2 p = UV - vec2(0.5);
	vec2 a = abs(p);
	// Matches the inner glass octagon (60..195 on a 256px texture).
	float edge = max(max(a.x, a.y) - 0.260, (a.x + a.y) - 0.460);
	float mask = 1.0 - smoothstep(-0.008, 0.0, edge);
	float v = abs(UV.x + (UV.y - 0.5) * 0.42 - sweep);
	float broad = (1.0 - smoothstep(0.0, 0.125, v)) * 0.12;
	float glint = (1.0 - smoothstep(0.0, 0.024, v)) * 0.09;
	COLOR = vec4(0.72, 0.90, 1.0, (broad + glint) * mask);
}
