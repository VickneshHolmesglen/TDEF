shader_type canvas_item;
// Campaign map (campaign-map spec 2026-12-26): slow banks of mist over the
// country the player has not reached, open around every open map.
render_mode unshaded;

const int MAX_OPENINGS = 24;

// xy = centre, z = radius, in px of the map.
uniform vec3 openings[MAX_OPENINGS];
uniform int opening_count = 0;
uniform vec3 shade_color : source_color = vec3(0.23, 0.27, 0.38);
uniform vec3 light_color : source_color = vec3(0.56, 0.62, 0.73);
uniform float thickness = 0.8;
uniform float motion = 1.0;

varying vec2 map_pos;

void vertex() {
	map_pos = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float banks(vec2 p) {
	return value_noise(p) * 0.55 + value_noise(p * 2.1 + 7.3) * 0.3 + value_noise(p * 4.3 + 3.1) * 0.15;
}

void fragment() {
	float drift = TIME * motion;
	float cloud = banks(map_pos / vec2(105.0, 62.0) + vec2(drift * 0.05, drift * 0.012));
	float open = 0.0;
	for (int i = 0; i < opening_count; i++) {
		float d = distance(map_pos, openings[i].xy) / max(openings[i].z, 0.001);
		open = max(open, 1.0 - smoothstep(0.62, 1.0, d + (cloud - 0.5) * 0.5));
	}
	// Two flat tones with a narrow edge, like the painted ground.
	float tone = smoothstep(0.47, 0.53, cloud) * 0.6 + cloud * 0.4;
	COLOR = vec4(mix(shade_color, light_color, tone), thickness * (0.82 + 0.18 * tone) * (1.0 - open));
}
