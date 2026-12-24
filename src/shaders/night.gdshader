shader_type canvas_item;
// Night missions (night-missions spec 2026-12-25): a dark sheet over the map
// with a pool of light cut out for every light source. The edge of a pool is
// the true edge of what towers can see. Drawn in map coordinates.
render_mode unshaded, blend_premul_alpha;

const int MAX_LIGHTS = 96;

// xy = centre on screen-lifted map coordinates, z = radius, both in px.
uniform vec3 lights[MAX_LIGHTS];
uniform int light_count = 0;
uniform vec3 night_color : source_color = vec3(0.035, 0.05, 0.13);
uniform vec3 lamp_color : source_color = vec3(1.0, 0.72, 0.36);
// 0 = day, 1 = pitch black outside the light.
uniform float darkness = 0.0;
uniform float motion = 1.0;

varying vec2 map_pos;

void vertex() {
	map_pos = VERTEX;
}

void fragment() {
	float lit = 0.0;
	float glow = 0.0;
	for (int i = 0; i < light_count; i++) {
		vec3 l = lights[i];
		float flicker = 1.0 + 0.012 * sin(TIME * 5.0 * motion + float(i) * 2.1);
		float d = distance(map_pos, l.xy) / (l.z * flicker);
		// A flat pool with a narrow soft rim, in keeping with the painted look.
		lit = max(lit, 1.0 - smoothstep(0.86, 1.0, d));
		glow = max(glow, 1.0 - smoothstep(0.0, 0.9, d));
	}
	float shade = darkness * mix(1.0, 0.3, lit);
	vec3 lamp = lamp_color * glow * 0.1 * darkness;
	COLOR = vec4(night_color * shade + lamp, shade);
}
