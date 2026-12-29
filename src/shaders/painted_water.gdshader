shader_type spatial;
// Painted-vector river (spec 2026-11-08-painted-vector-style-design §2): flat
// blue with drifting painted ripple strokes and a few pale glints. Takes the map's
// light and shadows like the ground does, clears toward the banks and ends in a thin
// foam line, so it reads as lying in the ground.
render_mode specular_disabled, blend_mix, depth_draw_opaque, cull_back;

uniform vec4 water_color : source_color = vec4(0.25, 0.62, 0.85, 0.9);
uniform vec3 stroke_color : source_color = vec3(0.83, 0.92, 0.98);
uniform float z_stretch = 1.0;
uniform float flow_speed = 4.8;
uniform sampler2D depth_buffer : hint_depth_texture, filter_nearest, repeat_disable;
uniform float full_depth = 7.0; // px of water along the view that look fully deep

// Planar mirror (PlanarReflection, ADR-0046): alpha 0 = open sky.
uniform sampler2D reflection : source_color, filter_linear, repeat_disable, hint_default_transparent;
uniform float reflectivity = 0.0;
uniform vec3 sky_color : source_color = vec3(0.72, 0.84, 0.95);

// Rain on the water: strength of the rings the drops leave (0 = dry).
uniform float rain = 0.0;

varying vec2 map_pos;

vec3 hash3(vec2 c) {
	return fract(sin(vec3(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)), dot(c, vec2(419.2, 371.9)))) * 43758.5453);
}

// One ring per square of `size` px, spreading from a new spot each time. `p` is in
// world px, so the rings lie flat under the tilted camera. xy = the way the water
// leans, z = the ring's strength.
vec3 rain_rings(vec2 p, float size, float seconds) {
	vec2 square = floor(p / size);
	vec3 start = hash3(square);
	float clock = TIME / (seconds * (0.8 + 0.4 * start.y)) + start.x;
	float age = fract(clock);
	vec3 spot = hash3(square + floor(clock) * 17.0);
	float reach = size * 0.34;
	vec2 out_from = p - (square + 0.5 + (spot.xy - 0.5) * 0.32) * size;
	float far = length(out_from);
	float ring = 1.0 - smoothstep(0.4, 1.5, abs(far - mix(1.0, reach, sqrt(age))));
	ring *= (1.0 - age) * step(0.4, spot.z);
	return vec3(out_from / max(far, 0.01) * ring, ring);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	map_pos = vec2(w.x, w.z / z_stretch);
}

void fragment() {
	vec2 p = map_pos;
	float wob = sin(p.x * 0.05 + TIME * 0.6) * 6.0;
	float band = sin((p.y + wob + TIME * flow_speed) * 0.16 + sin(p.x * 0.03) * 2.0);
	float stroke = smoothstep(0.93, 0.985, band) * smoothstep(0.3, 0.7, sin(p.x * 0.09 + p.y * 0.02));
	vec3 col = mix(water_color.rgb, stroke_color, stroke * 0.6);
	col *= 0.94 + 0.06 * sin(p.x * 0.013 + p.y * 0.011);
	vec3 rings = vec3(0.0);
	if (rain > 0.0) {
		vec2 flat_pos = vec2(p.x, p.y * z_stretch);
		rings = (rain_rings(flat_pos, 44.0, 1.4) + rain_rings(flat_pos * mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) + 90.0, 30.0, 1.0)) * rain;
	}
	if (reflectivity > 0.0) {
		vec2 ripple = vec2(sin(p.y * 0.21 + TIME * 1.1) + sin(p.y * 0.083 - TIME * 0.7), cos(p.x * 0.11 + TIME * 0.9)) * vec2(0.0016, 0.0022) + rings.xy * 0.006;
		vec4 mirror = texture(reflection, vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + ripple);
		col = mix(col, mix(sky_color, mirror.rgb, mirror.a), reflectivity * (1.0 - stroke * 0.6));
	}
	col = mix(col, stroke_color, clamp(rings.z, 0.0, 1.0) * 0.55);
	vec4 bed = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_buffer, SCREEN_UV).r, 1.0);
	float deep = clamp((VERTEX.z - bed.z / bed.w) / full_depth, 0.0, 1.0);
	float foam = (1.0 - smoothstep(0.05, 0.2 + 0.06 * sin(p.x * 0.17 + p.y * 0.13 + TIME * 1.4), deep)) * 0.4;
	ALBEDO = mix(col * (1.12 - 0.24 * deep), stroke_color, foam);
	ALPHA = water_color.a * max(mix(0.45, 1.0, deep), foam);
}

void light() {
	// Flat water: no slope to shade, only sun or shadow.
	DIFFUSE_LIGHT += (LIGHT_IS_DIRECTIONAL ? 0.42 + 0.58 * ATTENUATION : ATTENUATION) * LIGHT_COLOR / PI;
}
