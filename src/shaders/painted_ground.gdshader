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
uniform float paving = 0.0; // town lanes: 1 rough track .. 5 dressed stone; 0 = a map's dirt road
uniform float lane_wear = 9.0; // px the lane edges wander
uniform float water_y = 0.0; // the water's height (below 0), 0 on a dry map
uniform vec3 bank_color : source_color = vec3(0.45, 0.36, 0.24);
uniform float wetness = 0.0; // 1 = a rainy map: darker earth, puddles on the road
uniform vec3 puddle_color : source_color = vec3(0.42, 0.52, 0.58);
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

// Rounded stones of about `size` px. x = distance to the joint in px, y = the stone's number.
vec2 cobbles(vec2 p, float size) {
	vec2 q = p / size; vec2 cell = floor(q);
	float first = 9.0; float second = 9.0; float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 at = cell + vec2(float(x), float(y));
			vec2 mid = at + 0.5 + (vec2(hash(at), hash(at + 19.7)) - 0.5) * 0.55;
			float away = length(q - mid);
			if (away < first) { second = first; first = away; id = hash(at + 7.3); }
			else if (away < second) { second = away; }
		}
	}
	return vec2((second - first) * 0.5 * size, id);
}

// Dressed slabs in a running bond, same result as cobbles().
vec2 slabs(vec2 p, vec2 size) {
	vec2 q = p / size; float row = floor(q.y);
	q.x += 0.5 * mod(row, 2.0);
	vec2 f = fract(q); vec2 edge = min(f, 1.0 - f) * size;
	return vec2(min(edge.x, edge.y), hash(vec2(floor(q.x), row)));
}

// A stone laid over what is there: its own shade, a dark joint, lit on its upper rim.
vec3 lay(vec3 under, vec3 paint, vec2 stone, float there) {
	float face = smoothstep(0.35, 1.25, stone.x);
	vec3 top = paint * (0.8 + 0.36 * stone.y);
	return mix(under, mix(paint * 0.5, top, face), there);
}

// The town's lanes at stage `paving` (between two stages the new stones are being laid,
// one by one). `in_lane` = the lane mask, 0.5 at the edge, 1 from 5 px inside.
vec3 pave(vec3 earth, vec3 grass, float in_lane, out float stony) {
	float s2 = clamp(paving - 1.0, 0.0, 1.0);
	float s3 = clamp(paving - 2.0, 0.0, 1.0);
	float s4 = clamp(paving - 3.0, 0.0, 1.0);
	float s5 = clamp(paving - 4.0, 0.0, 1.0);
	// 1: a rough track, muddy and half overgrown.
	float mud = smoothstep(0.45, 0.75, vnoise(map_pos / 26.0 + 5.0));
	vec3 c = earth * mix(1.0 - 0.3 * mud, 1.0, s2);
	c = mix(c, grass, smoothstep(0.56, 0.7, vnoise(map_pos / 13.0 + 11.0)) * 0.8 * (1.0 - s2));
	// 2: firm earth with stones trodden in, 3: cobbles with gaps, 4: cobbled all over.
	vec2 stone = cobbles(map_pos, 11.0);
	float laid = 0.16 * s2 + 0.56 * s3 + 0.28 * s4;
	float there = step(fract(stone.y * 7.31), laid) * mix(smoothstep(0.5, 0.75, in_lane), 1.0, s4);
	c = lay(c, stone_color, stone, there);
	// 5: dressed slabs.
	vec2 slab = slabs(map_pos, vec2(20.0, 13.333));
	float dressed = step(fract(slab.y * 5.17), s5) * step(0.001, s5);
	c = lay(c, stone_color * vec3(1.16, 1.14, 1.12), slab, dressed);
	// 4 and 5: a kerb along both sides.
	float kerb = smoothstep(0.9, 0.8, in_lane) * s4;
	vec2 block = vec2(min(fract(map_pos.x / 10.0), fract(map_pos.y / 10.0)) * 10.0, hash(floor(map_pos / 10.0)));
	c = mix(c, stone_color * mix(1.12, 1.32, s5) * (0.9 + 0.18 * block.y) * mix(0.6, 1.0, smoothstep(0.3, 1.2, block.x)), kerb);
	c *= 1.0 - 0.35 * s4 * smoothstep(0.07, 0.0, abs(in_lane - 0.88));
	stony = max(max(there, dressed), kerb);
	return c;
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
	vec2 worn = (vec2(vnoise(map_pos / 17.0), vnoise(map_pos / 17.0 + 37.0)) - 0.5) * lane_wear * (paving > 0.0 ? mix(1.5, 0.15, (paving - 1.0) / 4.0) : 1.0);
	vec2 muv = (map_pos + worn - mask_origin) / mask_size;
	float inside_mask = step(0.0, muv.x) * step(muv.x, 1.0) * step(0.0, muv.y) * step(muv.y, 1.0);
	vec4 mask = texture(lane_mask, muv) * inside_mask;
	float lane_w = smoothstep(0.42, 0.58, mask.r);
	float lip = smoothstep(0.3, 0.45, mask.r) * (1.0 - lane_w);
	col *= 1.0 - lip * 0.22;
	vec3 road = lane_color * (0.96 + 0.08 * vnoise(map_pos / 40.0));
	float stony = 0.0;
	if (paving > 0.0) {
		road = pave(road, col, mask.r, stony);
	}
	col = mix(col, road, lane_w);
	col = mix(col, stone_color, smoothstep(0.42, 0.58, mask.g));
	// Riverbanks: earth where the ground dips to the water, wet and dark under it.
	if (water_y < 0.0) {
		float dip = world_y / water_y;
		col = mix(col, bank_color, smoothstep(0.12, 0.6, dip) * 0.85);
		col *= 1.0 - 0.35 * smoothstep(0.75, 1.15, dip);
	}
	float puddle = 0.0;
	if (wetness > 0.0) {
		col *= 1.0 - wetness * mix(0.06, 0.2, lane_w);
		float pool = vnoise(map_pos * vec2(1.0, 1.5) / 34.0 + 71.0);
		float road_core = smoothstep(0.6, 0.85, mask.r) * smoothstep(0.35, 0.1, abs(world_front));
		puddle = smoothstep(0.66, 0.69, pool) * road_core * wetness;
		float shore = smoothstep(0.62, 0.66, pool) * (1.0 - smoothstep(0.66, 0.69, pool)) * road_core * wetness;
		col = mix(col * (1.0 - 0.25 * shore), puddle_color * (0.92 + 0.3 * smoothstep(0.7, 0.85, pool)), puddle * 0.75);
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
		s = mix(s, stone, max(smoothstep(0.42, 0.58, mask.g), lane_w * stony * 0.5));
		vec2 bend = (s.xy * 2.0 - 1.0) * relief * (1.0 - puddle);
		vec3 n = normalize(normalize(world_n) + vec3(bend.x, 0.0, -bend.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		surface_rough = mix(s.z, 0.12, puddle);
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
