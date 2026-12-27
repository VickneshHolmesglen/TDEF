shader_type spatial;
// Lava vent on the lane (map-hazards spec 2026-12-25). UV 0..1 spans EDGE x the
// vent's reach, so r = 1 is exactly where it stops hurting.
// heat: 0 = dark rock with a dim glow, 1 = cracks open and glowing to the edge.
// pool: 0 = none, 1 = molten to the edge. ring: strength of the danger ring.
render_mode specular_disabled, shadows_disabled;

const float EDGE = 1.08;

uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float pool : hint_range(0.0, 1.0) = 0.0;
uniform float ring : hint_range(0.0, 1.0) = 0.0;
uniform float flow_time = 0.0;
uniform float seed = 0.0;
// Above 1 the scenery's bloom picks the lava up.
uniform float glow_energy = 1.7;
uniform vec3 rock_color : source_color = vec3(0.23, 0.19, 0.20);
uniform vec3 deep_color : source_color = vec3(0.78, 0.16, 0.05);
uniform vec3 mid_color : source_color = vec3(1.0, 0.45, 0.08);
uniform vec3 hot_color : source_color = vec3(1.0, 0.86, 0.36);

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// Distance to the nearest border between two cells: the cracks.
float cracks(vec2 p, float drift) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 best_r = vec2(0.0);
	vec2 best_g = vec2(0.0);
	float best = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = 0.5 + 0.4 * sin(drift + 6.2831 * hash2(cell + g));
			vec2 r = g + o - f;
			if (dot(r, r) < best) { best = dot(r, r); best_r = r; best_g = g; }
		}
	}
	float d = 8.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			vec2 g = best_g + vec2(float(x), float(y));
			vec2 o = 0.5 + 0.4 * sin(drift + 6.2831 * hash2(cell + g));
			vec2 r = g + o - f;
			if (dot(best_r - r, best_r - r) > 0.0001) {
				d = min(d, dot(0.5 * (best_r + r), normalize(r - best_r)));
			}
		}
	}
	return d;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * EDGE;
	float r = length(p);
	float a = atan(p.y, p.x);
	float wobble = 0.05 * sin(a * 5.0 + seed) + 0.04 * sin(a * 9.0 - seed * 2.0);
	float d = cracks(p * 2.6 + seed * 3.7, 0.0);

	// Broken rock: a scorched patch that spreads as the vent heats up.
	float rock_r = mix(0.52, 0.86, max(heat, pool)) + wobble;
	float rock = 1.0 - smoothstep(rock_r - 0.05, rock_r, r);
	float open = mix(0.035, 0.16, heat) * (1.0 - 0.6 * r);
	float line = 1.0 - smoothstep(open * 0.6, open + 0.03, d);
	vec3 col = rock_color * (0.85 + 0.35 * smoothstep(0.05, 0.3, d));
	float glow = line * mix(0.45, 1.0, heat);
	vec3 lava = mix(deep_color, hot_color, clamp(heat * (1.15 - r), 0.0, 1.0));
	col = mix(col, vec3(0.0), glow);
	vec3 light = lava * glow;

	// Molten pool: flat bands of colour with drifting crust.
	float pool_r = pool * (0.93 + wobble * 0.6);
	float wet = 1.0 - smoothstep(pool_r - 0.03, pool_r, r);
	float crust = cracks(p * 3.1 + seed, flow_time * 0.7);
	vec3 molten = mix(hot_color, mid_color, smoothstep(0.02, 0.07, crust));
	molten = mix(molten, deep_color, smoothstep(0.17, 0.27, crust) * 0.8);
	molten = mix(molten, hot_color, (1.0 - smoothstep(0.03, 0.09, abs(r - pool_r + 0.05))) * 0.7);
	wet *= step(0.01, pool);
	col = mix(col, vec3(0.0), wet);
	light = mix(light, molten, wet);

	// Where it hurts.
	float edge = (1.0 - smoothstep(0.02, 0.035, abs(r - 0.975))) * ring;
	float fill = (1.0 - smoothstep(0.96, 0.975, r)) * ring * 0.22;
	float body = max(rock, wet);
	light = mix(light, mid_color, edge);
	light = mix(light, mid_color, fill * (1.0 - body));
	col = mix(col, vec3(0.0), max(edge, fill * (1.0 - body)));

	ALBEDO = col;
	EMISSION = light * glow_energy;
	ROUGHNESS = 1.0;
	ALPHA = max(max(body, edge), fill);
}
