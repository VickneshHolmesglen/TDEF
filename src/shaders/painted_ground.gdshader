shader_type spatial;
// Painted-vector ground (spec 2026-11-08-painted-vector-style-design §2).
// Flat colour tiers by height (lighter per level, a soft gradient inside each),
// a thin rim at each level's mid-height, a darker cool side band on slopes
// facing the camera, warm low-frequency patches and faint directional brush
// grain. The lane mask (R = path, G = flagstone) is the HD-2D one. Light is
// banded (a few smooth tones) in light(). No pixel snapping.
render_mode specular_disabled;

#include "res://src/shaders/painted_surface.gdshaderinc"

// PBR relief (ADR-0046): grass, dirt road and flagstones.
uniform sampler2D grass_surface : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D dirt_surface : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D stone_surface : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float relief = 0.0; // 0 = the flat painted fill

uniform sampler2D lane_mask : filter_linear, repeat_disable;
uniform vec2 mask_origin = vec2(0.0);
uniform vec2 mask_size = vec2(1024.0, 768.0);
uniform float z_stretch = 1.0;
uniform vec3 tier_low : source_color = vec3(0.37, 0.62, 0.27);
uniform vec3 tier_high : source_color = vec3(0.86, 0.95, 0.6);
uniform vec3 side_shade : source_color = vec3(0.64, 0.73, 0.91);
uniform vec3 lane_color : source_color = vec3(0.94, 0.81, 0.56);
uniform vec3 stone_color : source_color = vec3(0.82, 0.80, 0.74);
uniform vec3 patch_tint : source_color = vec3(1.0, 1.0, 0.85);
uniform float level_height = 32.0;   // 2D px per height level
uniform float max_level = 2.0;
uniform float rim_strength = 0.23;
uniform float lane_wear = 9.0; // px the lane edges wander
uniform float water_y = 0.0; // the water's height (below 0), 0 on a dry map
uniform vec3 bank_color : source_color = vec3(0.45, 0.36, 0.24);
uniform float grain = 0.065;
uniform float patch_strength = 0.26;

varying vec2 map_pos;
varying float world_y;
varying float world_front;
varying vec3 world_n;
varying float surface_rough;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	map_pos = vec2(w.x, w.z / z_stretch);
	world_y = w.y;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	world_front = world_n.z;
}

void fragment() {
	// Height tiers: a band per level with a soft painted gradient inside it.
	float lv = max(world_y, 0.0) / level_height;
	float tier = floor(lv + 0.5);
	float inside = clamp(lv - tier + 0.5, 0.0, 1.0);
	float t = clamp((tier + inside * 0.45) / (max_level + 0.45), 0.0, 1.0);
	vec3 col = mix(tier_low, tier_high, t);
	// Warm low-frequency patches.
	float pn = vnoise(map_pos / 150.0);
	col *= mix(vec3(1.0), patch_tint, smoothstep(0.45, 0.7, pn) * patch_strength);
	// Side band: slopes turned toward the camera are darker and cooler.
	col *= mix(vec3(1.0), side_shade, smoothstep(0.02, 0.3, world_front));
	// Rim at each level's mid-height (the outline of every buildable top).
	float d = abs(fract(lv) - 0.5) * level_height;
	float rim = (1.0 - smoothstep(fwidth(world_y) * 1.0 + 0.3, fwidth(world_y) * 1.0 + 0.9, d)) * step(0.25, lv);
	col *= 1.0 - rim_strength * rim;
	// Lane and flagstones.
	// Worn, slightly uneven edges instead of ruled ones (a few px: the lane still reads).
	vec2 worn = (vec2(vnoise(map_pos / 17.0), vnoise(map_pos / 17.0 + 37.0)) - 0.5) * lane_wear;
	vec2 muv = (map_pos + worn - mask_origin) / mask_size;
	float inside_mask = step(0.0, muv.x) * step(muv.x, 1.0) * step(0.0, muv.y) * step(muv.y, 1.0);
	vec4 mask = texture(lane_mask, muv) * inside_mask;
	float lane_w = smoothstep(0.42, 0.58, mask.r);
	float lip = smoothstep(0.3, 0.45, mask.r) * (1.0 - lane_w);
	col *= 1.0 - lip * 0.22;
	col = mix(col, lane_color * (0.96 + 0.08 * vnoise(map_pos / 40.0)), lane_w);
	col = mix(col, stone_color, smoothstep(0.42, 0.58, mask.g));
	// Riverbanks: earth where the ground dips to the water, wet and dark under it.
	if (water_y < 0.0) {
		float dip = world_y / water_y;
		col = mix(col, bank_color, smoothstep(0.12, 0.6, dip) * 0.85);
		col *= 1.0 - 0.35 * smoothstep(0.75, 1.15, dip);
	}
	// Directional brush grain.
	float g = vnoise(map_pos * vec2(0.08, 0.32)) * 0.6 + vnoise(map_pos * vec2(0.21, 0.7)) * 0.4;
	col *= 1.0 + (g - 0.5) * 2.0 * grain;
	surface_rough = 1.0;
	if (relief > 0.0) {
		vec4 grass = texture(grass_surface, map_pos / 230.0);
		vec4 dirt = texture(dirt_surface, map_pos / 200.0);
		vec4 stone = texture(stone_surface, map_pos / 170.0);
		vec4 s = mix(grass, dirt, lane_w);
		s = mix(s, stone, smoothstep(0.42, 0.58, mask.g));
		vec2 bend = (s.xy * 2.0 - 1.0) * relief;
		vec3 n = normalize(normalize(world_n) + vec3(bend.x, 0.0, -bend.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		surface_rough = s.z;
		col *= mix(1.0, s.w, 0.55 * min(relief, 1.0));
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	float d = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		// The sun paints in a few soft bands.
		float bands = 0.42 + smoothstep(0.05, 0.2, d) * 0.3 + smoothstep(0.45, 0.6, d) * 0.28;
		DIFFUSE_LIGHT += bands * LIGHT_COLOR / PI;
	} else {
		// Point lights (campfires) stay smooth: banding their falloff draws hard steps.
		DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
	}
	SPECULAR_LIGHT += ggx_highlight(NORMAL, VIEW, LIGHT, surface_rough, vec3(0.04)) * ATTENUATION * LIGHT_COLOR;
}
