// Pulsujący pierścień celu marszu.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.82, 0.42, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = fract(TIME * 0.8);
	float ring = smoothstep(0.08, 0.0, abs(r - mix(0.25, 0.95, t))) * (1.0 - t);
	float core = smoothstep(0.32, 0.26, r) * smoothstep(0.16, 0.22, r);
	float a = max(ring, core * 0.9);
	ALBEDO = color.rgb * a;
	ALPHA = a;
}
