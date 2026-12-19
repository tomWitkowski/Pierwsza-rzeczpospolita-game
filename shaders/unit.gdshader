// Postać ludzka w bitwie (MultiMesh, siatka bliska i daleka tym samym shaderem).
//
// ZNACZNIKI CZĘŚCI: alfa koloru wierzchołka, kod = round(alfa * 20):
//   20 tułów i głowa (statyczne, oddycha)      19 tkanina i włosie (faluje)
//   17 proporzec lancy (faluje + obraca się z bronią, bark jeźdźca)
//   16 / 12 lewa / prawa noga piechura (wymach wokół biodra)
//   14 lewa ręka piechura (wymach przeciwny do nogi)
//   10 korpus konia (maść z INSTANCE_CUSTOM.w)  8 / 4 nogi konia (przekątne pary)
//   6  tułów i głowa jeźdźca (kołysze się na koniu)
//   3 / 2 ręka z bronią jeźdźca / piechura: obraca się w całości wokół barku
//          o kąt `ang` (pochylenie do przodu) i `side` (odchylenie) z danych instancji
//
// INSTANCE_CUSTOM (każdy kanał to liczba całkowita < 2048, dokładna także jako float16):
//   x = faza kroku (rad, 0..2π)
//   y = kąt ramienia z bronią (7 bitów, -3..3 rad) * 16 + odchylenie (4 bity, -0.7..0.7 rad)
//   z = amplituda chodu (5 bitów) * 64 + błysk trafienia (6 bitów)
//   w = maść * 64 + 32 * (siatka daleka ? 1 : 0) + pokrycie (0..16)
// Pokrycie = udział pikseli rysowanych tą siatką przy przenikaniu LOD (wzór Bayera 4x4;
// siatka daleka używa wzoru odwróconego, więc razem dają pełne pokrycie bez migotania).
// Koder: logic/UnitLod.gd (UnitLod.custom).
shader_type spatial;
render_mode cull_back, diffuse_lambert;

varying float flash;
varying float horse;
varying vec3 horse_col;
varying float cover;
varying float is_far;
varying vec3 lpos;
varying float near_k;
varying float shade;

const vec3 COATS[8] = vec3[8](
	vec3(0.36, 0.23, 0.13), vec3(0.22, 0.15, 0.11), vec3(0.50, 0.33, 0.19), vec3(0.16, 0.14, 0.13),
	vec3(0.58, 0.50, 0.40), vec3(0.62, 0.62, 0.64), vec3(0.80, 0.62, 0.34), vec3(0.94, 0.91, 0.86));

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
const vec3 SHOULDER_FOOT = vec3(0.25, 1.4, 0.0);
const vec3 SHOULDER_RIDER = vec3(0.25, 2.02, 0.0);

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	int tag = int(floor(COLOR.a * 20.0 + 0.5));
	float phase = INSTANCE_CUSTOM.x;
	float yy = INSTANCE_CUSTOM.y;
	float a_i = floor(yy / 16.0);
	float ang = a_i / 126.0 * 6.0 - 3.0;
	float side = (yy - a_i * 16.0) / 15.0 * 1.4 - 0.7;
	float zz = INSTANCE_CUSTOM.z;
	float am_i = floor(zz / 64.0);
	float amp = am_i / 31.0;
	flash = (zz - am_i * 64.0) / 63.0;
	float ww = INSTANCE_CUSTOM.w;
	float coat = floor(ww / 64.0);
	float rest = ww - coat * 64.0;
	is_far = rest >= 32.0 ? 1.0 : 0.0;
	cover = (rest - is_far * 32.0) / 16.0;
	horse = (tag == 10 || tag == 8 || tag == 4) ? 1.0 : 0.0;
	horse_col = COATS[clamp(int(coat), 0, 7)];
	lpos = VERTEX;
	// każdy żołnierz ma nieco inny odcień i oddech
	float rnd = hash13(vec3(float(INSTANCE_ID), 3.7, 9.1));
	shade = 0.92 + 0.14 * rnd;
	vec3 vv = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	near_k = clamp(1.0 - (-vv.z) / 26.0, 0.0, 1.0);

	float s = 0.0;
	float pivot_y = 0.8;
	float pivot_z = 0.0;
	if (tag == 16) {
		s = sin(phase) * amp;
	} else if (tag == 12) {
		s = -sin(phase) * amp;
	} else if (tag == 14) {
		s = -sin(phase) * amp * 0.9;
		pivot_y = 1.38;
	} else if (tag == 8) {
		s = sin(phase) * amp * 0.8;
		pivot_y = 0.82;
		pivot_z = sign(VERTEX.z) * 0.52;
	} else if (tag == 4) {
		s = -sin(phase) * amp * 0.8;
		pivot_y = 0.82;
		pivot_z = sign(VERTEX.z) * 0.52;
	} else if (tag == 19 || tag == 17) {
		// proporzec na lancy faluje od mocowania, włosie i pióra drżą lekko
		float k = VERTEX.z > 2.0 ? clamp((VERTEX.z - 2.5) * 0.45, 0.0, 0.25) : 0.02;
		VERTEX.x += sin(TIME * 11.0 + VERTEX.z * 8.0 + VERTEX.y * 4.0 + phase) * k;
	}
	// oddech piechura w spoczynku i kołysanie jeźdźca na koniu
	float idle = 1.0 - clamp(amp * 3.0, 0.0, 1.0);
	if (tag == 20 || tag == 14 || tag == 2 || tag == 19) {
		VERTEX.y += sin(TIME * 1.9 + rnd * 40.0) * 0.007 * idle * clamp(VERTEX.y - 0.8, 0.0, 1.0);
	} else if (tag == 6 || tag == 3 || tag == 17) {
		VERTEX.y += sin(phase * 2.0 + 1.0) * amp * 0.035 + sin(TIME * 1.7 + rnd * 40.0) * 0.006 * idle;
		VERTEX.z += sin(phase * 2.0 + 2.2) * amp * 0.012;
	}
	if (s != 0.0) {
		float y = VERTEX.y - pivot_y;
		float z = VERTEX.z - pivot_z;
		float cs = cos(s);
		float sn = sin(s);
		VERTEX.y = pivot_y + y * cs - z * sn;
		VERTEX.z = pivot_z + y * sn + z * cs;
	}
	if (tag == 2 || tag == 3 || tag == 17) {
		// ręka z bronią: pochylenie wokół X, potem odchylenie wokół Y (jak Basis(UP, side) * Basis(RIGHT, ang))
		vec3 piv = tag == 2 ? SHOULDER_FOOT : SHOULDER_RIDER;
		float ca = cos(ang);
		float sa = sin(ang);
		float cs2 = cos(side);
		float ss2 = sin(side);
		vec3 p = VERTEX - piv;
		p = vec3(p.x, p.y * ca - p.z * sa, p.y * sa + p.z * ca);
		p = vec3(p.x * cs2 + p.z * ss2, p.y, -p.x * ss2 + p.z * cs2);
		VERTEX = piv + p;
		vec3 n = NORMAL;
		n = vec3(n.x, n.y * ca - n.z * sa, n.y * sa + n.z * ca);
		NORMAL = vec3(n.x * cs2 + n.z * ss2, n.y, -n.x * ss2 + n.z * cs2);
	}
}

void fragment() {
	// przenikanie LOD: rastrowy wzór Bayera 4x4, daleka siatka dostaje wzór odwrócony
	if (cover < 0.999) {
		int ix = int(mod(FRAGCOORD.x, 4.0));
		int iy = int(mod(FRAGCOORD.y, 4.0));
		float t = (BAYER[iy * 4 + ix] + 0.5) / 16.0;
		if (is_far > 0.5) {
			t = 1.0 - t;
		}
		if (t >= cover) {
			discard;
		}
	}
	vec3 col = COLOR.rgb * mix(vec3(1.0), horse_col, horse) * shade;
	// ziarno tkaniny (tylko z bliska) i przyciemnienie przy ziemi
	float n = hash13(floor(lpos * 48.0));
	col *= 1.0 + (n - 0.5) * 0.16 * near_k;
	col *= mix(0.72, 1.0, clamp((lpos.y - 0.02) / 0.55, 0.0, 1.0));
	float metal = step(max(col.r, max(col.g, col.b)) - min(col.r, min(col.g, col.b)), 0.08) * step(0.5, max(col.r, max(col.g, col.b)));
	col = mix(col, vec3(1.0, 0.92, 0.85), clamp(flash, 0.0, 1.0) * 0.75);
	ALBEDO = col;
	ROUGHNESS = mix(0.85, 0.45, metal);
}
