// Teren mapy: kolor z szerokości geograficznej (zielona północ, żółty step),
// piasek przy wodzie, ciemniejsze zbocza, ziarno, cienie przesuwających się chmur.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform vec2 mask_origin;
uniform vec2 mask_size;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 bounds;            // min_x, min_z, max_x, max_z
uniform vec3 north_color : source_color = vec3(0.36, 0.50, 0.25);
uniform vec3 south_color : source_color = vec3(0.74, 0.65, 0.36);
uniform vec3 hill_color : source_color = vec3(0.52, 0.55, 0.30);
uniform vec3 sand_color : source_color = vec3(0.80, 0.76, 0.60);
uniform vec3 earth_color : source_color = vec3(0.42, 0.33, 0.22);
uniform vec3 seabed_color : source_color = vec3(0.30, 0.36, 0.30);
uniform float cloud_strength = 0.22;
uniform vec2 cold_range = vec2(-12.0, -50.0);   // z, od którego ziemia robi się chłodniejsza, i z pełnego chłodu
uniform vec3 cold_color : source_color = vec3(0.40, 0.50, 0.38);
uniform vec3 marsh_color : source_color = vec3(0.27, 0.36, 0.25);   // bagna (Polesie): ciemna, podmokła zieleń

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 wp = world_pos.xz;
	// barwa wg szerokości: zielona północ (z <= -8), żółtawy step na południu (z ~ 70)
	float t = clamp((wp.y + 8.0) / 78.0, 0.0, 1.0);
	float n_large = texture(noise_tex, wp * 0.018).r;
	float n_small = texture(noise_tex, wp * 0.21).r;
	float n_grain = texture(noise_tex, wp * 1.3).r;

	vec3 col = mix(north_color, south_color, smoothstep(0.12, 0.9, t + (n_large - 0.5) * 0.35));
	float cold = smoothstep(cold_range.x, cold_range.y, wp.y);
	col = mix(col, cold_color, cold * 0.55);
	col = mix(col, hill_color, smoothstep(0.45, 1.1, world_pos.y) * 0.6);
	col *= 0.86 + 0.28 * n_small;
	col *= 0.94 + 0.12 * n_grain;

	// zbocza: ziemia
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	col = mix(col, earth_color, smoothstep(0.08, 0.3, slope) * 0.55);

	// brzeg: piasek z gładkiej maski (nie z wysokości siatki), pod wodą dno
	vec4 m = texture(mask_tex, (wp - mask_origin) / mask_size);
	float marsh = smoothstep(0.15, 0.65, m.b) * smoothstep(0.7, 0.85, m.r);
	col = mix(col, marsh_color * (0.8 + 0.4 * n_small), marsh * 0.65);
	float shore = max(1.0 - smoothstep(0.58, 0.78, m.r), smoothstep(0.12, 0.3, m.g));
	col = mix(col, sand_color, shore * 0.6);
	col = mix(col, seabed_color, smoothstep(0.1, -0.4, world_pos.y));

	// poza grywalnym obszarem: przygaszone barwy
	vec2 out_d = max(vec2(bounds.x, bounds.y) - wp, wp - vec2(bounds.z, bounds.w));
	float outside = smoothstep(0.0, 10.0, max(out_d.x, out_d.y));
	float grey = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, vec3(grey) * vec3(0.78, 0.72, 0.64), outside * 0.75);

	// cienie chmur
	float cloud = texture(noise_tex, wp * 0.011 + vec2(TIME * 0.0035, TIME * 0.0016)).r;
	col *= 1.0 - smoothstep(0.56, 0.78, cloud) * cloud_strength;

	ALBEDO = col;
	ROUGHNESS = 1.0;
}
