// Postać w bitwie (MultiMesh). Alfa koloru wierzchołka oznacza część ciała:
// 1.0 tułów, 0.8 / 0.6 nogi piechura (lewa / prawa), 0.4 / 0.2 nogi konia
// (pary po przekątnej). Nogi kołyszą się wokół biodra według fazy kroku.
// INSTANCE_CUSTOM: x = faza kroku, y = amplituda, z = błysk trafienia.
shader_type spatial;
render_mode cull_back, diffuse_lambert;

varying float flash;

void vertex() {
	float tag = COLOR.a;
	float phase = INSTANCE_CUSTOM.x;
	float amp = INSTANCE_CUSTOM.y;
	flash = INSTANCE_CUSTOM.z;
	float s = 0.0;
	float pivot_y = 0.8;
	float pivot_z = 0.0;
	if (tag > 0.7 && tag < 0.9) {
		s = sin(phase) * amp;
	} else if (tag > 0.5 && tag < 0.7) {
		s = -sin(phase) * amp;
	} else if (tag > 0.3 && tag < 0.5) {
		s = sin(phase) * amp * 0.8;
		pivot_y = 0.82;
		pivot_z = sign(VERTEX.z) * 0.52;
	} else if (tag > 0.1 && tag < 0.3) {
		s = -sin(phase) * amp * 0.8;
		pivot_y = 0.82;
		pivot_z = sign(VERTEX.z) * 0.52;
	}
	if (s != 0.0) {
		float y = VERTEX.y - pivot_y;
		float z = VERTEX.z - pivot_z;
		float cs = cos(s);
		float sn = sin(s);
		VERTEX.y = pivot_y + y * cs - z * sn;
		VERTEX.z = pivot_z + y * sn + z * cs;
	}
}

void fragment() {
	vec3 col = COLOR.rgb;
	col = mix(col, vec3(1.0, 0.92, 0.85), clamp(flash, 0.0, 1.0) * 0.75);
	ALBEDO = col;
	ROUGHNESS = 0.85;
}
