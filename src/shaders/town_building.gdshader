shader_type spatial;
// Sanctuary buildings (ADR-0047): one material for a whole building. Vertex colour is
// the paint, its alpha the number of a pattern (the list in tools/asset-pipeline/
// town_kit.py); bricks, tiles, planks and glow are drawn here from metric UVs, in town
// px. Lit in the same soft bands as the painted scenery (painted_tower.gdshader).
render_mode specular_disabled;

#include "res://src/shaders/painted_surface.gdshaderinc"

const int MASONRY = 1;
const int TILES = 2;
const int PLANKS = 3;
const int THATCH = 4;
const int COBBLE = 5;
const int CLOTH = 6;
const int METAL = 7;
const int WINDOW = 8;
const int MAGIC = 9;
const int LEAF = 10;
const int FIRE = 11;
const int GLASS = 12;

uniform vec3 sky_color : source_color = vec3(0.72, 0.82, 0.95);
uniform float brighten = 0.8;
uniform float saturation = 0.88;
uniform float glow_energy = 0.72;
uniform float dark = 0.0; // 0 by day, 1 at night
// Light the windows, lanterns and fires throw on the building itself (BuildingGlow).
const int GLOW_LIMIT = 32;
uniform float spill = 2.2;
uniform int glow_count = 0;
uniform vec4 glow_at[GLOW_LIMIT];    // xyz in the model, w reach
uniform vec4 glow_color[GLOW_LIMIT]; // rgb linear, w flicker

varying flat int kind;
varying vec3 local_pos;
varying vec3 local_normal;
varying float shine;
varying vec3 shine_f0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

// Rows of blocks `size` big, every other row shifted by half. Returns how deep in a
// joint the point is (0..1) and gives the block's own number.
float blocks(vec2 uv, vec2 size, float joint, out float id) {
	vec2 cell = uv / size;
	float row = floor(cell.y);
	cell.x += 0.5 * mod(row, 2.0);
	vec2 f = fract(cell);
	vec2 edge = min(f, 1.0 - f) * size;
	id = hash(vec2(floor(cell.x), row));
	float soft = max(fwidth(uv.y), 0.001);
	return 1.0 - smoothstep(joint, joint + soft, min(edge.x, edge.y));
}

void vertex() {
	kind = int(COLOR.a * 16.0);
	local_pos = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	// Multisampling can push the colour just below 0 at an edge, and pow() of that is NaN.
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float id;
	vec3 emit = vec3(0.0);
	shine = 0.0;
	if (kind == MASONRY) {
		float gap = blocks(UV, vec2(6.4, 3.4), 0.12, id);
		c *= mix(0.82 + 0.32 * id, 0.56, gap * 0.8);
	} else if (kind == COBBLE) {
		float gap = blocks(UV + vec2(sin(UV.y * 0.9), sin(UV.x * 0.8)) * 0.6, vec2(6.0, 5.0), 0.2, id);
		c *= mix(0.8 + 0.34 * id, 0.52, gap * 0.85);
	} else if (kind == TILES) {
		float gap = blocks(UV, vec2(3.4, 3.0), 0.0, id);
		float down = fract(UV.y / 3.0);  // each course shades the one below it
		c *= (0.8 + 0.34 * id) * mix(0.58, 1.08, smoothstep(0.0, 0.45, down)) * (1.0 - gap * 0.2);
		// Moonlight would turn grey slate as blue as the Castle's roofs: keep it grey.
		float top = max(c.r, max(c.g, c.b));
		float chroma = (top - min(c.r, min(c.g, c.b))) / max(top, 0.0001);
		float slate = step(top, c.b) * (1.0 - smoothstep(0.65, 0.8, chroma)) * dark;
		c = mix(c, dot(c, vec3(0.299, 0.587, 0.114)) * vec3(2.0, 1.75, 1.35), slate);
	} else if (kind == PLANKS) {
		vec2 cell = UV / 3.1;
		float edge = min(fract(cell.x), 1.0 - fract(cell.x)) * 3.1;
		id = hash(vec2(floor(cell.x), 7.0));
		c *= (0.8 + 0.32 * id) * mix(0.6, 1.0, smoothstep(0.1, 0.55, edge));
		c *= 0.94 + 0.12 * hash(floor(vec2(UV.x * 1.4, UV.y * 0.18)));
	} else if (kind == THATCH) {
		c *= 0.72 + 0.5 * hash(floor(vec2(UV.x * 1.1, UV.y * 0.22 + hash(vec2(floor(UV.x * 1.1), 3.0)))));
	} else if (kind == CLOTH) {
		c *= 0.93 + 0.1 * sin(UV.x * 1.3);
	} else if (kind == LEAF) {
		c *= 0.66 + 0.62 * hash(floor(UV * 0.62));
	} else if (kind == METAL) {
		shine = 1.0;
	} else if (kind == WINDOW) {
		emit = c * (0.75 + 0.2 * sin(UV.y * 0.35)) * glow_energy;
		c *= 0.5;
	} else if (kind == MAGIC) {
		float pulse = 0.85 + 0.15 * sin(TIME * 1.7 + local_pos.x * 0.1);
		float rim = 1.0 - abs(dot(NORMAL, VIEW));
		emit = mix(c * 1.35, vec3(1.0), pow(1.0 - rim, 3.0) * 0.55) * pulse * glow_energy;
		c *= 0.4;
	} else if (kind == FIRE) {
		float lick = 0.86 + 0.14 * sin(TIME * 7.0 + local_pos.x * 0.7) * sin(TIME * 4.3 + local_pos.y * 0.5);
		// Brighter would only burn out to yellow: at night the flame turns deeper instead.
		emit = c * mix(vec3(1.5), vec3(1.7, 0.85, 0.4), dark) * lick * min(glow_energy, 0.9);
		c *= 0.3;
	} else if (kind == GLASS) {
		shine = 0.35;
		emit = c * 0.1;
	}
	c = mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, saturation) * brighten;
	if (dark > 0.0 && emit == vec3(0.0)) {
		vec3 n = normalize(local_normal);
		vec3 fall = vec3(0.0);
		for (int i = 0; i < glow_count; i++) {
			vec3 to_glow = glow_at[i].xyz - local_pos;
			float away = length(to_glow);
			float near = max(1.0 - away / glow_at[i].w, 0.0);
			float turned = clamp(dot(n, to_glow / max(away, 0.01)) * 0.7 + 0.3, 0.0, 1.0);
			float flick = 1.0 + glow_color[i].w * 0.22 * sin(TIME * 7.0 + glow_at[i].x) * sin(TIME * 4.3 + glow_at[i].z);
			fall += glow_color[i].rgb * near * near * turned * flick;
		}
		emit = c * fall * spill * dark;
	}
	shine_f0 = mix(vec3(0.04), c, shine);
	// Metal and glass mirror the sky where they face up.
	float up = dot(reflect(-VIEW, NORMAL), (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	c = mix(c, c * 0.68 + c * sky_color * smoothstep(-0.2, 0.9, up) * 0.6, shine);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = emit;
}

void light() {
	float d = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		float bands = 0.42 + smoothstep(0.05, 0.2, d) * 0.32 + smoothstep(0.5, 0.65, d) * 0.26;
		DIFFUSE_LIGHT += bands * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
	}
	if (shine > 0.0) {
		// Capped: a long flat gilded edge at the mirror angle would burn out whole.
		SPECULAR_LIGHT += min(ggx_highlight(NORMAL, VIEW, LIGHT, 0.4, shine_f0), vec3(0.05)) * shine * ATTENUATION * LIGHT_COLOR;
	}
}
