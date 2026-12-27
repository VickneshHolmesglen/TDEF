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

varying vec2 map_pos;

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
	if (reflectivity > 0.0) {
		vec2 ripple = vec2(sin(p.y * 0.21 + TIME * 1.1) + sin(p.y * 0.083 - TIME * 0.7), cos(p.x * 0.11 + TIME * 0.9)) * vec2(0.0016, 0.0022);
		vec4 mirror = texture(reflection, vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + ripple);
		col = mix(col, mix(sky_color, mirror.rgb, mirror.a), reflectivity * (1.0 - stroke * 0.6));
	}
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
