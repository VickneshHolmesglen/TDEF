shader_type spatial;
// Painted-vector props (spec 2026-11-08-painted-vector-style-design §2): a flat
// fill with a soft vertical gradient (bottom -> top over grad_height local
// units), tinted by the vertex / MultiMesh instance colour, lit in soft bands.
render_mode specular_disabled;

#include "res://src/shaders/painted_surface.gdshaderinc"

// PBR relief (ADR-0046), laid on in world space; 0 = the flat painted fill.
uniform sampler2D surface : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float relief = 0.0;
uniform float surface_px = 90.0; // size of one tile

uniform vec3 top_color : source_color = vec3(0.6, 0.85, 0.42);
uniform vec3 bottom_color : source_color = vec3(0.25, 0.55, 0.28);
uniform float grad_bottom = 0.0;
uniform float grad_height = 60.0;
// true: the gradient runs over world height above the instance's origin (kit
// props of any mesh scale, batched or not); false: over local mesh height.
uniform bool world_gradient = false;
// Grass bend (living scenery, 2026-12-11): up to MAX_BENDERS world points
// (x, z, radius, unused) push the blades away. Only tuft materials get any;
// bender_count = 0 leaves every other prop untouched.
const int MAX_BENDERS = 24;
uniform int bender_count = 0;
uniform vec4 benders[MAX_BENDERS];
// Sideways lean of a blade tip at full contact, as a share of its height.
uniform float bend_strength = 0.9;

varying float h01;
varying vec3 tint;
varying vec3 world_pos;
varying vec3 world_n;
varying float surface_rough;

void vertex() {
	float y = world_gradient ? (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - MODEL_MATRIX[3].y : VERTEX.y;
	h01 = clamp((y - grad_bottom) / grad_height, 0.0, 1.0);
	tint = COLOR.rgb;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (bender_count > 0) {
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec2 base = MODEL_MATRIX[3].xz;
		vec2 push = vec2(0.0);
		for (int i = 0; i < min(bender_count, MAX_BENDERS); i++) {
			vec2 away = base - benders[i].xy;
			float d = length(away);
			float f = 1.0 - smoothstep(benders[i].z * 0.25, benders[i].z, d);
			push += (d > 0.001 ? away / d : vec2(0.0, 1.0)) * f;
		}
		float amount = min(length(push), 1.0);
		if (amount > 0.0) {
			// Shear: the base stays put, the tip leans and dips the most.
			float rise = max(world.y - MODEL_MATRIX[3].y, 0.0);
			vec2 lean = normalize(push) * amount * bend_strength * rise;
			vec3 offset = vec3(lean.x, -amount * 0.4 * rise, lean.y);
			VERTEX += inverse(mat3(MODEL_MATRIX)) * offset;
			// Pressed blades turn a touch darker, like trampled grass.
			tint *= 1.0 - 0.18 * amount;
		}
	}
}

void fragment() {
	ALBEDO = mix(bottom_color, top_color, h01) * tint;
	surface_rough = 1.0;
	if (relief > 0.0) {
		vec2 rough_cavity;
		vec3 n = triplanar_surface(surface, world_pos / surface_px, normalize(world_n), relief, rough_cavity);
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		surface_rough = rough_cavity.x;
		ALBEDO *= mix(1.0, rough_cavity.y, 0.6);
	}
	ROUGHNESS = 1.0;
}

void light() {
	float d = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		// The sun paints in a few soft bands.
		float bands = 0.38 + smoothstep(0.05, 0.24, d) * 0.33 + smoothstep(0.42, 0.64, d) * 0.29;
		DIFFUSE_LIGHT += bands * LIGHT_COLOR / PI;
	} else {
		// Point lights (campfires) stay smooth: banding their falloff draws hard steps.
		DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
	}
	SPECULAR_LIGHT += ggx_highlight(NORMAL, VIEW, LIGHT, surface_rough, vec3(0.04)) * ATTENUATION * LIGHT_COLOR;
}
