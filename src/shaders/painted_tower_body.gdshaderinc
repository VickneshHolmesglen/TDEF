// The painted tower look (ADR-0045), shared by painted_tower.gdshader (one kit material),
// painted_tower_cloth.gdshader (CLOTH: flags that flutter) and
// painted_tower_merged.gdshader (MERGED: a whole tower part in one draw).
#include "res://src/shaders/painted_surface.gdshaderinc"

// PBR relief (ADR-0046), laid on in the part's own space so it turns with it;
// 0 = flat. `metal` and `roughness` come from the model's own material.
uniform float surface_px = 46.0; // size of one tile
#ifdef MERGED
// One mesh, many kit materials: UV2.x holds the row of the vertex's material in these
// tables (TowerMeshMerger fills them), the textures are layers of one array.
const int MAX_PARTS = 64;
uniform sampler2D surface_metal : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D surface_rock : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D surface_wood : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2DArray kit_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 part_color[MAX_PARTS] : source_color;
uniform vec4 part_glow[MAX_PARTS] : source_color;
uniform vec4 part_tint[MAX_PARTS] : source_color; // alpha: how much of the old colour goes
uniform vec4 part_surface[MAX_PARTS]; // metal, roughness, relief, surface (0 none, 1 metal, 2 rock, 3 wood, 4 crystal facets, 5 fire)
uniform vec4 part_layers[MAX_PARTS]; // albedo layer, emission layer, emission energy, glint
varying flat int part;
#else
uniform sampler2D surface : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float relief = 0.0;
uniform float metal = 0.0;
uniform float roughness = 1.0;
#endif
uniform vec3 sky_color : source_color = vec3(0.72, 0.82, 0.95);

uniform float brighten = 1.07;
uniform float saturation = 1.08;
// Tower looks (TowerSkinResource): the part's new colour, what lies on every
// part that faces the sky, and a glint that climbs the metal now and then.
uniform vec4 skin_cover : source_color = vec4(0.0); // alpha: how much of it
#ifndef MERGED
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 albedo_color : source_color = vec4(1.0);
// Glowing parts (crystals, fires) keep their emission from the source material.
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 skin_tint : source_color = vec4(0.0); // alpha: how much of the old colour goes
uniform float skin_glint = 0.0;
// Crystals that turn, see FACET_GLOW.
uniform bool facets = false;
// Flames, see firelight().
uniform bool fire = false;
#endif
// Battered stone and wood (GateVisual), set per object: 0 whole, 1 cracked all over.
instance uniform float cracks = 0.0;
const float CRACK_PX = 24.0; // size of the pieces between the cracks
// Turning crystals: their faces keep a side in the light and a deeper one, or
// the glow would wash the whole stone out and nobody could see it turn.
const float FACET_GLOW = 0.3;
const float SKIN_MID = 0.42; // brightness of the kit's textures that gets exactly skin_tint
const float GLINT_PX = 260.0; // height between two glints
const float GLINT_SPEED = 60.0;

#ifdef CLOTH
// Flags and banners in the wind. The model says in its second UV map how far
// each corner swings (kit units, 0 where the cloth is held) and where along the
// ripple it hangs (tower_kit.py, flutter()).
const float FLUTTER_SPEED = 5.5;
varying float swings;
#endif

varying vec3 part_pos;
varying vec3 part_n;
varying float surface_rough;
varying vec3 surface_f0;
varying float world_height;

// Soft patches a quarter of a tower across, with a finer uneven edge; 0 to 1.
float blotch(vec3 p) {
	float wide = sin(p.x * 0.24 + 1.6 * sin(p.z * 0.17 + 0.8)) + sin(p.z * 0.27 + 1.4 * sin(p.x * 0.13 + p.y * 0.2));
	float fine = sin(p.x * 1.1 + 1.7 * sin(p.z * 0.9)) + sin(p.z * 1.3 + p.y * 0.9);
	return clamp(0.5 + 0.2 * wide + 0.07 * fine, 0.0, 1.0);
}

vec3 crack_seed(vec3 cell) {
	vec3 p = fract(cell * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// How bright a flame burns now, and how orange it turns when it sinks. Every flame of a
// tower keeps its own time.
vec3 firelight(vec3 p) {
	float own = dot(p, vec3(0.11, 0.03, 0.14)) + world_height * 0.02;
	float f = sin(TIME * 7.0 + own * 3.0) + 0.7 * sin(TIME * 12.7 + own * 5.1) + 0.5 * sin(TIME * 21.0 + own * 2.3);
	return mix(vec3(0.42, 0.25, 0.14), vec3(1.0), clamp(0.62 + 0.3 * f, 0.0, 1.0));
}

// Distance (px, roughly) from `p` to the nearest edge between two pieces.
float crack_distance(vec3 p) {
	p += 3.0 * sin(p.yzx * 0.31) + 1.2 * sin(p.zxy * 0.9); // jagged, not straight
	p /= CRACK_PX;
	vec3 home = floor(p);
	float nearest = 9.0;
	float second = 9.0;
	for (int i = 0; i < 27; i++) {
		vec3 cell = home + vec3(float(i % 3), float((i / 3) % 3), float(i / 9)) - 1.0;
		float d = distance(p, cell + crack_seed(cell));
		second = min(second, max(d, nearest));
		nearest = min(nearest, d);
	}
	return (second - nearest) * CRACK_PX;
}

void vertex() {
#ifdef MERGED
	part = int(UV2.x + 0.5);
#endif
	part_pos = VERTEX * length(MODEL_MATRIX[0].xyz);
	part_n = NORMAL;
	world_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
#ifdef CLOTH
	swings = UV2.x;
	float place = dot(MODEL_MATRIX[3].xz, vec2(0.021, 0.034)); // no two flags in step
	float gust = 0.72 + 0.28 * sin(TIME * 0.9 + place * 1.7);
	float ripple = TIME * FLUTTER_SPEED + place - UV2.y * TAU;
	VERTEX.z += swings * gust * (sin(ripple) + 0.3 * sin(ripple * 1.7 + 1.0));
#endif
}

void fragment() {
#ifdef CLOTH
	if (swings > 0.0) { // light the folds as they are now
		vec3 folded = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		NORMAL = dot(folded, VIEW) < 0.0 ? -folded : folded;
	}
#endif
#ifdef MERGED
	float metal = part_surface[part].x;
	float roughness = part_surface[part].y;
	float relief = part_surface[part].z;
	int kind = int(part_surface[part].w + 0.5);
	bool facets = kind == 4;
	bool fire = kind == 5;
	vec4 skin_tint = part_tint[part];
	float skin_glint = part_layers[part].w;
	vec3 c = texture(kit_tex, vec3(UV, part_layers[part].x)).rgb * part_color[part].rgb;
	vec3 glow = part_glow[part].rgb * texture(kit_tex, vec3(UV, part_layers[part].y)).rgb * part_layers[part].z;
#else
	vec3 c = texture(albedo_tex, UV).rgb * albedo_color.rgb;
	vec3 glow = emission_color * texture(emission_tex, UV).rgb * emission_energy;
#endif
	if (fire) {
		glow *= firelight(part_pos);
		c *= 0.6;
	}
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation) * brighten;
	c = mix(c, skin_tint.rgb * clamp(l / SKIN_MID, 0.35, 1.7), skin_tint.a);
	surface_rough = roughness;
	vec3 world_up = vec3(0.0, 1.0, 0.0);
	if (relief > 0.0) {
		vec2 rough_cavity;
#ifdef MERGED
		vec3 n;
		if (kind == 1) {
			n = triplanar_surface(surface_metal, part_pos / surface_px, normalize(part_n), relief, rough_cavity);
		} else if (kind == 2) {
			n = triplanar_surface(surface_rock, part_pos / surface_px, normalize(part_n), relief, rough_cavity);
		} else {
			n = triplanar_surface(surface_wood, part_pos / surface_px, normalize(part_n), relief, rough_cavity);
		}
#else
		vec3 n = triplanar_surface(surface, part_pos / surface_px, normalize(part_n), relief, rough_cavity);
#endif
		NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * n, 0.0)).xyz);
		surface_rough = clamp(roughness * (0.55 + 0.75 * rough_cavity.x), 0.08, 1.0);
		c *= mix(1.0, rough_cavity.y, 0.5);
	}
	if (cracks > 0.0 && relief > 0.0 && metal < 0.5) {
		// They start in a few patches and spread and widen from there.
		float reach = smoothstep(-0.12, 0.1, cracks - blotch(part_pos * 0.7 + 40.0));
		float gap = crack_distance(part_pos);
		float width = mix(2.2, 4.4, cracks) * reach;
		c *= 1.0 + 0.35 * reach * (1.0 - smoothstep(width, width + 2.5, gap)); // chipped, lighter rim
		c = mix(c, vec3(0.07, 0.05, 0.05), 0.9 * reach * (1.0 - smoothstep(width * 0.6, width, gap)));
	}
	float shine = metal;
	if (skin_cover.a > 0.0) {
		float facing_up = dot(normalize(NORMAL), (VIEW_MATRIX * vec4(world_up, 0.0)).xyz);
		float patch = blotch(part_pos);
		float lies = smoothstep(0.55, 0.8, facing_up) * smoothstep(-0.1, 0.08, skin_cover.a - patch);
		// Thicker in the middle of a patch, thin and shaded at its edge.
		float thick = smoothstep(0.0, 0.45, skin_cover.a - patch);
		c = mix(c, skin_cover.rgb * (0.72 + 0.28 * thick), lies);
		shine *= 1.0 - lies;
		surface_rough = mix(surface_rough, 1.0, lies);
	}
	surface_f0 = mix(vec3(0.04), c, shine);
	// Metal mirrors the sky: bright where it faces up, dark underneath.
	float up = dot(reflect(-VIEW, NORMAL), (VIEW_MATRIX * vec4(world_up, 0.0)).xyz);
	vec3 sheen = c * sky_color * smoothstep(-0.2, 0.9, up);
	c = mix(c, c * 0.62 + sheen * 0.5, shine);
	float glint = skin_glint * pow(max(0.0, cos((world_height - TIME * GLINT_SPEED) * TAU / GLINT_PX)), 24.0);
	c += c * glint;
	if (facets) {
		float lit = dot(NORMAL, normalize((VIEW_MATRIX * vec4(-0.75, 0.45, 0.5, 0.0)).xyz));
		c = mix(c * c * c * 0.6, c * 0.72, smoothstep(0.1, 0.85, lit));
		glow = c * FACET_GLOW;
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = glow;
}

void light() {
	float d = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		float bands = 0.48 + smoothstep(0.05, 0.2, d) * 0.28 + smoothstep(0.5, 0.65, d) * 0.24;
		DIFFUSE_LIGHT += bands * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
	}
	SPECULAR_LIGHT += ggx_highlight(NORMAL, VIEW, LIGHT, surface_rough, surface_f0) * ATTENUATION * LIGHT_COLOR;
}
