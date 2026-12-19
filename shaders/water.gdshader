// Woda: głębia z maski lądu, płycizny przy brzegu, piana, zmarszczki i odbłysk.
shader_type spatial;
render_mode cull_back, specular_schlick_ggx, depth_draw_opaque;

uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 mask_origin;
uniform vec2 mask_size;
uniform vec4 bounds;
uniform vec3 deep_color : source_color = vec3(0.07, 0.20, 0.30);
uniform vec3 shallow_color : source_color = vec3(0.18, 0.47, 0.52);
uniform vec3 river_color : source_color = vec3(0.20, 0.44, 0.55);
uniform vec3 foam_color : source_color = vec3(0.92, 0.94, 0.90);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = world_pos.xz;
	vec2 muv = (wp - mask_origin) / mask_size;
	vec4 m = texture(mask_tex, muv);
	float land = m.r;
	float river = m.g;

	float shallow = smoothstep(0.08, 0.42, land);
	vec3 col = mix(deep_color, shallow_color, shallow);
	col = mix(col, river_color, smoothstep(0.1, 0.5, river));

	float n1 = texture(noise_tex, wp * 0.09 + vec2(TIME * 0.012, TIME * 0.008)).r;
	float n2 = texture(noise_tex, wp * 0.16 - vec2(TIME * 0.010, -TIME * 0.006)).r;
	col *= 0.9 + 0.2 * (n1 * n2);

	// piana przy brzegu: pulsująca linia tuż przed lądem
	float band = smoothstep(0.36, 0.46, land) * (1.0 - smoothstep(0.5, 0.58, land));
	band = max(band, smoothstep(0.3, 0.36, river) * (1.0 - smoothstep(0.36, 0.46, river)) * 0.6);
	float pulse = 0.55 + 0.45 * sin(TIME * 1.4 + land * 30.0 + n1 * 6.0);
	col = mix(col, foam_color, band * pulse * 0.75);

	vec2 out_d = max(vec2(bounds.x, bounds.y) - wp, wp - vec2(bounds.z, bounds.w));
	float outside = smoothstep(0.0, 10.0, max(out_d.x, out_d.y));
	col = mix(col, col * vec3(0.7, 0.72, 0.76), outside * 0.7);

	// linia brzegu z maski (gładka), nie z siatki terenu
	float water_sea = 1.0 - smoothstep(0.5, 0.6, land);
	float water_river = smoothstep(0.3, 0.42, river);
	ALPHA = clamp(max(water_sea, water_river), 0.0, 1.0);

	ALBEDO = col;
	vec3 nm1 = texture(wave_normal, wp * 0.07 + vec2(TIME * 0.015, 0.0)).rgb;
	vec3 nm2 = texture(wave_normal, wp * 0.11 + vec2(0.0, TIME * 0.012)).rgb;
	NORMAL_MAP = normalize(mix(nm1, nm2, 0.5));
	NORMAL_MAP_DEPTH = 0.6;
	ROUGHNESS = 0.18;
	METALLIC = 0.0;
	SPECULAR = 0.55;
}
