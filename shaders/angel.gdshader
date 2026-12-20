// Anioły w bitwie (MultiMesh). Alfa koloru wierzchołka = część ciała (round(alfa * 20)):
// 20 ciało, 19 blask (aureola, płomień miecza), 15 skrzydło (macha wokół barku).
// Przód = +Z. Anioł unosi się nad ziemią i lekko buja.
// INSTANCE_CUSTOM: x = faza kroku, y = amplituda ruchu (< 0: poległy), z = błysk trafienia, w = ziarno (0..1).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

uniform float hover = 0.4;
uniform float root_x = 0.26;
uniform float root_y = 1.9;
uniform vec3 glow_color : source_color = vec3(1.0, 0.86, 0.45);
uniform vec3 rim_color : source_color = vec3(1.0, 0.95, 0.75);

varying float flash;
varying float glow;
varying float wing;

void vertex() {
	int tag = int(floor(COLOR.a * 20.0 + 0.5));
	float amp = INSTANCE_CUSTOM.y;
	float seed = INSTANCE_CUSTOM.w * 8.0;
	flash = INSTANCE_CUSTOM.z;
	glow = 0.0;
	wing = 0.0;
	bool dead = amp < 0.0;
	if (!dead) {
		float move = clamp(amp * 1.7, 0.0, 1.0);
		VERTEX.y += hover + sin(TIME * 1.6 + seed) * 0.07 + move * 0.08;
		if (tag == 15) {
			float sx = VERTEX.x >= 0.0 ? 1.0 : -1.0;
			float ang = sin(TIME * (2.3 + move * 2.2) + seed) * (0.2 + move * 0.2) + 0.1;
			float rx = VERTEX.x - sx * root_x;
			float ry = VERTEX.y - hover - root_y;
			float phi = sx * ang;
			float c = cos(phi);
			float s = sin(phi);
			VERTEX.x = sx * root_x + rx * c - ry * s;
			VERTEX.y = hover + root_y + rx * s + ry * c;
			wing = 1.0;
		}
		if (tag == 19) {
			glow = 0.75 + 0.25 * sin(TIME * 3.1 + seed * 1.3 + VERTEX.y * 2.0);
		}
	} else {
		if (tag == 15) {
			VERTEX.y -= 0.25 * abs(VERTEX.x);
		}
		glow = tag == 19 ? 0.2 : 0.0;
	}
}

void fragment() {
	vec3 col = COLOR.rgb;
	col = mix(col, vec3(1.0, 0.97, 0.85), clamp(flash, 0.0, 1.0) * 0.6);
	ALBEDO = col;
	ROUGHNESS = 0.6;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 em = rim_color * (0.22 + f * 0.35) * (1.0 + wing * 0.25);
	em += col * glow * 1.6;
	EMISSION = em;
}
