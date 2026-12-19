// Chorągiew na wietrze: fala wzdłuż płata, dwa pasy barw, jaskółczy ogon.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

uniform vec3 top_color : source_color = vec3(0.95, 0.93, 0.88);
uniform vec3 bottom_color : source_color = vec3(0.78, 0.13, 0.18);
uniform float wave = 0.12;
uniform float speed = 4.0;
uniform float notch = 0.22;

void vertex() {
	float x = UV.x;   // 0 przy drzewcu, 1 na końcu
	float phase = TIME * speed + x * 7.0 + NODE_POSITION_WORLD.x;
	VERTEX.z += sin(phase) * wave * x;
	VERTEX.y += cos(phase * 0.7) * wave * 0.25 * x;
}

void fragment() {
	// wcięcie: na końcu płata wycinamy trójkąt wokół środka wysokości
	float cut = (UV.x - (1.0 - notch)) / notch;
	if (cut > 0.0 && abs(UV.y - 0.5) < cut * 0.5) {
		discard;
	}
	vec3 col = UV.y < 0.5 ? top_color : bottom_color;
	float shade = 0.85 + 0.15 * sin(TIME * speed + UV.x * 7.0 + NODE_POSITION_WORLD.x);
	ALBEDO = col * shade;
	ROUGHNESS = 0.9;
}
