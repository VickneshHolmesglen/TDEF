shader_type spatial;
// The flood of RisingWater (map-hazards spec 2026-12-25). `spread` holds each
// point's distance from the river in cells (halved); water stands wherever that
// distance is below `level`, so it creeps outward as the level rises. `mark`
// draws the line it will reach.
render_mode unshaded, blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D spread : filter_linear, repeat_disable;
uniform vec4 water_color : source_color = vec4(0.3, 0.56, 0.52, 0.9);
uniform vec3 foam_color : source_color = vec3(0.86, 0.95, 0.90);
uniform vec2 area_origin;
uniform vec2 area_size;
uniform float z_stretch = 1.0;
uniform float level = 0.0;
uniform float mark = 0.0;
uniform float motion = 1.0;
// How far the middle of the flood stands above the ground (px).
uniform float swell = 7.0;

// Planar mirror (PlanarReflection, ADR-0046): alpha 0 = open sky.
uniform sampler2D reflection : source_color, filter_linear, repeat_disable, hint_default_transparent;
uniform float reflectivity = 0.0;
uniform vec3 sky_color : source_color = vec3(0.72, 0.84, 0.95);

varying vec2 map_pos;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	map_pos = vec2(w.x, w.z / z_stretch);
	float far = textureLod(spread, (map_pos - area_origin) / area_size, 0.0).r * 2.0;
	VERTEX.y += swell * smoothstep(0.0, 0.5, level - far);
}

void fragment() {
	vec2 p = map_pos;
	float t = TIME * motion;
	float far = texture(spread, (p - area_origin) / area_size).r * 2.0;
	// The ragged edge only ever falls short of the true line.
	float ragged = 0.06 + 0.035 * sin(p.x * 0.05 + p.y * 0.021 + t * 0.9) + 0.025 * sin(p.y * 0.083 - p.x * 0.03 - t * 0.7);
	float depth = level - far - ragged;
	float water = step(0.0, depth);
	float wob = sin(p.x * 0.05 + t * 0.6) * 6.0;
	float band = sin((p.y + wob + t * 14.0) * 0.16 + sin(p.x * 0.03) * 2.0);
	float stroke = smoothstep(0.92, 0.985, band) * smoothstep(0.2, 0.7, sin(p.x * 0.09 + p.y * 0.02));
	float foam = 1.0 - smoothstep(0.035, 0.07, depth);
	float inner = smoothstep(0.15, 0.17, depth) * (1.0 - smoothstep(0.18, 0.20, depth)) * 0.3;
	vec3 col = mix(water_color.rgb, foam_color, clamp(stroke * 0.55 + foam * 0.9 + inner, 0.0, 1.0));
	if (reflectivity > 0.0) {
		vec2 ripple = vec2(sin(p.y * 0.21 + TIME * 1.1) + sin(p.y * 0.083 - TIME * 0.7), cos(p.x * 0.11 + TIME * 0.9)) * vec2(0.0016, 0.0022);
		vec4 mirror = texture(reflection, vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + ripple);
		col = mix(col, mix(sky_color, mirror.rgb, mirror.a), reflectivity * (1.0 - clamp(stroke + foam, 0.0, 1.0)));
	}
	float alpha = water * mix(0.62, 0.8, smoothstep(0.0, 0.6, depth));
	alpha = max(alpha, water * foam * 0.9);
	float dash = step(0.0, sin((p.x + p.y) * 0.28));
	float line = smoothstep(0.93, 0.95, far) * (1.0 - smoothstep(0.99, 1.01, far)) * dash * mark * (1.0 - water);
	ALBEDO = mix(col, foam_color, line);
	ALPHA = max(alpha, line * 0.95);
}
