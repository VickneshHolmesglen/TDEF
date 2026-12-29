shader_type spatial;
// Raindrops landing (RainSplashes): every quad is one spot that a drop hits over and
// over, each time a little to the side. INSTANCE_CUSTOM: x = start (share of the
// period), y = period (s), z = 1 on water, where the river draws the rings itself.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 drop_color : source_color = vec4(0.86, 0.94, 0.98, 0.8);
// How long one splash shows (s), and how far each one lands from the last (quad halves).
uniform float splash_seconds = 0.34;
uniform float wander = 1.1;

varying flat float age;
varying flat float on_water;

void vertex() {
	float clock = TIME / INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x;
	age = fract(clock) * INSTANCE_CUSTOM.y / splash_seconds;
	on_water = INSTANCE_CUSTOM.z;
	VERTEX.x += (fract(sin(floor(clock) * 12.9898 + INSTANCE_CUSTOM.x * 78.233) * 43758.5453) - 0.5) * 2.0 * wander;
	// Nothing to draw between two drops.
	VERTEX *= step(age, 1.0);
}

float droplet(vec2 p, vec2 at, float radius) {
	return 1.0 - smoothstep(radius * 0.7, radius, length(p - at));
}

void fragment() {
	// x -1..1, y 0 at the ground, 1.6 at the top.
	vec2 p = vec2(UV.x * 2.0 - 1.0, (1.0 - UV.y) * 2.0 - 0.4);
	float up = 4.0 * age * (1.0 - age);
	float shape = 0.0;
	shape = max(shape, droplet(p, vec2(-0.75 * age, up * 0.75), 0.17));
	shape = max(shape, droplet(p, vec2(0.7 * age, up * 0.9), 0.15));
	shape = max(shape, droplet(p, vec2(0.1 * age, up * 1.25), 0.13));
	float r = length(vec2(p.x, p.y / 0.55));
	float reach = mix(0.15, 0.75, sqrt(age));
	float ring = smoothstep(reach - 0.24, reach - 0.12, r) * (1.0 - smoothstep(reach - 0.08, reach, r));
	shape = max(shape, ring * 0.75 * (1.0 - on_water));
	ALBEDO = drop_color.rgb;
	ALPHA = drop_color.a * shape * (1.0 - age * age);
}
