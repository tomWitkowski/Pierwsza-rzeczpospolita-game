// Potwory Pomiotu w bitwie (MultiMesh). Alfa koloru wierzchołka = część ciała
// (round(alfa * 20)): 20 ciało, 19 blask (worek jadowy, końcówki macek), 18 oczy,
// 17 pancerz (sztywniejszy), 16 wiertło (obraca się), 1..9 macka (numer segmentu).
// Ciało faluje wzdłuż osi Z (przód = +Z) jak dżdżownica.
// INSTANCE_CUSTOM: x = faza kroku, y = amplituda (< 0: padlina), z = błysk trafienia, w = ziarno (0..1).
shader_type spatial;
render_mode cull_back, diffuse_lambert;

uniform float wave_k = 2.5;
uniform float wave_amp = 0.2;
uniform float wave_lift = 0.07;
uniform float head_z = 1.0;
uniform float body_len = 3.0;
uniform float sway = 1.0;
uniform float drill_y = 0.75;
uniform vec3 glow_color : source_color = vec3(0.6, 1.0, 0.25);
uniform vec3 rim_color : source_color = vec3(0.55, 1.0, 0.35);

varying float flash;
varying float glow;
varying float eye;

void vertex() {
	int tag = int(floor(COLOR.a * 20.0 + 0.5));
	float phase = INSTANCE_CUSTOM.x;
	float amp = INSTANCE_CUSTOM.y;
	float seed = INSTANCE_CUSTOM.w * 8.0;
	flash = INSTANCE_CUSTOM.z;
	glow = 0.0;
	eye = 0.0;
	bool dead = amp < 0.0;
	float move = clamp(amp * 1.7, 0.0, 1.0);
	if (!dead) {
		float tail = clamp((head_z - VERTEX.z) / body_len, 0.0, 1.0);
		float w = 0.25 + 0.75 * tail;
		if (tag == 17) {
			w *= 0.35;
		}
		float run = sin(phase - VERTEX.z * wave_k) * move;
		float idle = sin(TIME * 1.7 + seed - VERTEX.z * wave_k * 0.7) * 0.22 * (1.0 - move);
		VERTEX.x += (run + idle) * w * wave_amp;
		VERTEX.y += cos(phase * 2.0 - VERTEX.z * wave_k * 2.0) * move * w * wave_lift
				+ sin(TIME * 1.3 + seed) * 0.015;
		if (tag == 16) {
			float a = TIME * 7.0 + seed;
			float y = VERTEX.y - drill_y;
			float c = cos(a);
			float s = sin(a);
			float nx = VERTEX.x * c - y * s;
			float ny = VERTEX.x * s + y * c;
			VERTEX.x = nx;
			VERTEX.y = drill_y + ny;
		}
		if (tag >= 1 && tag <= 9) {
			float t = float(tag) / 9.0;
			float g = 1.0 + move * 1.6;
			VERTEX.x += sin(TIME * 2.1 + seed + float(tag) * 0.7 + VERTEX.z * 1.5) * 0.1 * t * sway * g;
			VERTEX.y += cos(TIME * 1.7 + seed + float(tag) * 0.9 + VERTEX.x * 1.3) * 0.08 * t * sway * g;
		}
		if (tag == 19) {
			glow = 0.6 + 0.4 * sin(TIME * 2.6 + seed * 1.7 + VERTEX.x * 3.0);
		}
		if (tag == 18) {
			eye = 1.0;
		}
	}
}

void fragment() {
	vec3 col = COLOR.rgb;
	col = mix(col, vec3(1.0, 0.95, 0.85), clamp(flash, 0.0, 1.0) * 0.7);
	ALBEDO = col;
	ROUGHNESS = 0.55;
	SPECULAR = 0.45;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 em = rim_color * f * 0.28;
	em += glow_color * glow * 1.3;
	em += vec3(1.0, 0.9, 0.25) * eye * 1.5;
	EMISSION = em;
}
