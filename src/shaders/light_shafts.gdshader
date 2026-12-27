shader_type spatial;
// Volumetric light over a painted map (ADR-0046), drawn as one full-screen pass: walks
// each view ray down through the lit air to whatever is solid there and adds up the
// sunbeams on the way, plus a soft halo around every fire and crystal. Godot's own
// volumetric fog stores density in 1/1024 steps, far too coarse at 1 unit = 1 px.
// Additive, so it can only brighten: nothing on the battlefield is ever hidden.
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled, cull_disabled;

const int STEPS = 10;
const int MAX_HALOS = 24;

uniform sampler2D depth_buffer : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 to_sun = vec3(0.4, 0.8, 0.4);
uniform vec2 streak = vec2(0.7, 0.7); // ground direction the beams run along on screen
uniform vec3 tint : source_color = vec3(1.0, 0.9, 0.7);
uniform float strength = 0.2;
uniform float width_px = 46.0;
uniform float length_px = 420.0;
uniform float ceiling_px = 260.0; // beams fade out up here
uniform float drift = 1.0;        // 0 under Reduce Motion
uniform int halo_count = 0;
uniform vec4 halo_at[MAX_HALOS];    // xyz centre, w radius
uniform vec3 halo_color[MAX_HALOS]; // strength included

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float beam(vec3 w) {
	// Where the sun ray through this point meets the ground: the same along a whole beam.
	vec2 foot = w.xz - to_sun.xz / to_sun.y * w.y;
	float t = TIME * 0.05 * drift;
	vec2 q = vec2(dot(foot, vec2(-streak.y, streak.x)) / width_px, dot(foot, streak) / length_px);
	float n = vnoise(q + vec2(t, 0.0)) * 0.7 + vnoise(q * vec2(2.3, 1.0) - vec2(t * 1.7, 3.7)) * 0.3;
	// Only here and there over the map, and slowly on the move.
	float where = smoothstep(0.4, 0.75, vnoise(foot / 330.0 + vec2(9.1 - t, 4.3)));
	return smoothstep(0.45, 0.85, n) * where * (1.0 - smoothstep(0.3, 1.0, w.y / ceiling_px));
}

void fragment() {
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_buffer, SCREEN_UV).r, 1.0);
	vec3 end = (INV_VIEW_MATRIX * vec4(hit.xyz / hit.w, 1.0)).xyz;
	vec3 back = normalize(INV_VIEW_MATRIX[2].xyz); // toward the (orthographic) camera
	float reach = max(ceiling_px - end.y, 0.0) / back.y;
	float jitter = hash(FRAGCOORD.xy);
	float light = 0.0;
	for (int i = 0; i < STEPS; i++) {
		light += beam(end + back * reach * (float(i) + jitter) / float(STEPS));
	}
	vec3 col = tint * strength * light / float(STEPS) * reach * back.y / ceiling_px;
	for (int i = 0; i < halo_count; i++) {
		vec3 rel = halo_at[i].xyz - end;
		float along = max(dot(rel, back), 0.0);
		float miss = length(rel - back * along) / halo_at[i].w;
		float near = max(1.0 - miss, 0.0);
		col += halo_color[i] * near * near;
	}
	ALBEDO = col;
}
