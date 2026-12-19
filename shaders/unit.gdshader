// Postać w bitwie (MultiMesh). Alfa koloru wierzchołka oznacza część ciała
// (round(alfa * 20)): 20 tułów, 16 / 12 nogi piechura (lewa / prawa), 8 / 4 nogi
// konia (pary po przekątnej), 10 korpus i głowa konia, 19 tkanina (proporzec, pióra).
// Nogi kołyszą się wokół biodra według fazy kroku. Maść konia wybiera INSTANCE_CUSTOM.w.
// INSTANCE_CUSTOM: x = faza kroku, y = amplituda, z = błysk trafienia, w = maść (indeks / 8).
shader_type spatial;
render_mode cull_back, diffuse_lambert;

varying float flash;
varying float horse;
varying vec3 horse_col;

const vec3 COATS[8] = vec3[8](
	vec3(0.36, 0.23, 0.13), vec3(0.22, 0.15, 0.11), vec3(0.50, 0.33, 0.19), vec3(0.16, 0.14, 0.13),
	vec3(0.58, 0.50, 0.40), vec3(0.62, 0.62, 0.64), vec3(0.80, 0.62, 0.34), vec3(0.94, 0.91, 0.86));

void vertex() {
	int tag = int(floor(COLOR.a * 20.0 + 0.5));
	float phase = INSTANCE_CUSTOM.x;
	float amp = INSTANCE_CUSTOM.y;
	flash = INSTANCE_CUSTOM.z;
	horse = (tag == 10 || tag == 8 || tag == 4) ? 1.0 : 0.0;
	horse_col = COATS[clamp(int(floor(INSTANCE_CUSTOM.w * 8.0 + 0.5)), 0, 7)];
	float s = 0.0;
	float pivot_y = 0.8;
	float pivot_z = 0.0;
	if (tag == 16) {
		s = sin(phase) * amp;
	} else if (tag == 12) {
		s = -sin(phase) * amp;
	} else if (tag == 8) {
		s = sin(phase) * amp * 0.8;
		pivot_y = 0.82;
		pivot_z = sign(VERTEX.z) * 0.52;
	} else if (tag == 4) {
		s = -sin(phase) * amp * 0.8;
		pivot_y = 0.82;
		pivot_z = sign(VERTEX.z) * 0.52;
	} else if (tag == 19) {
		// proporzec na lancy faluje od mocowania, pióra skrzydeł drżą lekko
		float k = VERTEX.z > 2.0 ? clamp((VERTEX.z - 2.5) * 0.45, 0.0, 0.25) : 0.02;
		VERTEX.x += sin(TIME * 11.0 + VERTEX.z * 8.0 + VERTEX.y * 4.0 + INSTANCE_CUSTOM.x) * k;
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
	vec3 col = COLOR.rgb * mix(vec3(1.0), horse_col, horse);
	col = mix(col, vec3(1.0, 0.92, 0.85), clamp(flash, 0.0, 1.0) * 0.75);
	ALBEDO = col;
	ROUGHNESS = 0.85;
}
