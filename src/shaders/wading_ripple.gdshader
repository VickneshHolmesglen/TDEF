shader_type spatial;
// Rings spreading round a wading body (WadingRipples): every quad is one ring lying
// flat on the water. INSTANCE_CUSTOM: x = age (0 to 1), y = half the line's width in
// quad halves, z = strength, w = a number of its own. Lit like painted_water, so the
// rings dim with the map. Seen from above only, which keeps them out of the mirror.
render_mode specular_disabled, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform vec3 ring_color : source_color = vec3(0.83, 0.92, 0.98);

varying flat vec4 ring;

void vertex() {
	ring = INSTANCE_CUSTOM;
}

float line(float far, float radius, float width) {
	return 1.0 - smoothstep(width * 0.55, width, abs(far - radius));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float far = length(p);
	float angle = atan(p.y, p.x);
	float room = 1.0 - ring.y * 1.5;
	float reach = room * mix(0.3, 1.0, sqrt(ring.x));
	// A brush line: it swells and thins on its way round.
	float width = ring.y * (0.85 + 0.4 * sin(angle * 2.0 + ring.w * 6.28) + 0.2 * sin(angle * 5.0 - ring.w * 11.0));
	float shape = max(line(far, reach, width), line(far, reach * 0.62, width * 0.7) * 0.55);
	ALBEDO = ring_color;
	ALPHA = shape * ring.z * (1.0 - ring.x) * (1.0 - ring.x * 0.4);
}

void light() {
	DIFFUSE_LIGHT += (LIGHT_IS_DIRECTIONAL ? 0.42 + 0.58 * ATTENUATION : ATTENUATION) * LIGHT_COLOR / PI;
}
