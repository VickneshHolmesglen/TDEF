shader_type spatial;
// What tower shots do to the ground (ShotMarks): every quad is one shadow, one pool
// of light or one mark, lying flat. INSTANCE_CUSTOM: x = age (0 to 1), y = kind
// (ShotMarks.Kind), z = strength, w = a number of its own. COLOR: the element's
// colour. Lit like painted_ground, so the marks dim with the map.
render_mode world_vertex_coords, specular_disabled, blend_mix, depth_draw_never, cull_back;

// The camera is orthographic: moved toward it, a mark keeps its place on the screen
// and stops flickering into the ground.
const float LIFT = 3.0;
const vec3 SOOT = vec3(0.045, 0.03, 0.028);
const vec3 DUG_EARTH = vec3(0.1, 0.065, 0.045);

varying flat vec4 mark;
varying flat vec3 tint;

void vertex() {
	mark = INSTANCE_CUSTOM;
	tint = COLOR.rgb;
	VERTEX += INV_VIEW_MATRIX[2].xyz * LIFT;
}

float hash(float n) {
	return fract(sin(n * 91.17 + mark.w * 47.3) * 4375.85);
}

// A smooth random number round the circle, `points` bumps on the way.
float around(float angle, float points) {
	float at = (angle / TAU + 0.5) * points;
	float i = floor(at);
	return mix(hash(i), hash(mod(i + 1.0, points)), smoothstep(0.0, 1.0, at - i));
}

// Thin rays: 1 in the middle of each of `count`, every one with its own length.
float rays(float far, float angle, float count, float reach, float thick) {
	float at = (angle / TAU + 0.5) * count;
	float i = floor(at);
	float off = abs(at - i - 0.5 + (hash(i + 20.0) - 0.5) * 0.4) * TAU / count * far;
	float len = reach * mix(0.6, 1.0, hash(i + 40.0));
	float width = thick * (1.0 - far / len);
	return step(far, len) * smoothstep(width, width * 0.4, off);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float far = length(p);
	float angle = atan(p.y, p.x);
	int kind = int(mark.y + 0.5);
	float fade = 1.0 - smoothstep(0.45, 1.0, mark.x);
	float hot = 1.0 - smoothstep(0.0, 0.22, mark.x);
	vec3 c = vec3(0.0);
	float shape = 0.0;
	if (kind == 0) {  // shadow
		shape = smoothstep(1.0, 0.55, far);
		fade = 1.0;
	} else if (kind == 1) {  // pool of light under a glowing shot
		shape = pow(max(1.0 - far, 0.0), 1.6);
		EMISSION = tint;
		fade = 1.0;
	} else if (kind == 2) {  // hole: a dark hollow with a pale lip of thrown earth
		float edge = 0.52 + 0.16 * around(angle, 9.0);
		float hollow = smoothstep(edge, edge - 0.12, far);
		float lip = smoothstep(edge + 0.2, edge + 0.1, far) * (1.0 - hollow);
		float lit = 0.5 + 0.5 * dot(p / max(far, 0.001), vec2(0.6, 0.8));
		c = mix(vec3(0.34, 0.25, 0.17) * (0.6 + 0.8 * lit), DUG_EARTH * mix(0.45, 1.7, lit), hollow);
		shape = max(hollow, lip * 0.75);
		shape = max(shape, rays(far, angle, 9.0, 0.98, 0.075) * 0.6 * (1.0 - hollow));
	} else if (kind == 3) {  // burn: soot, with embers in the first second
		float edge = 0.5 + 0.22 * around(angle, 11.0);
		float core = smoothstep(edge * 0.72, edge * 0.5, far);
		shape = smoothstep(edge, edge - 0.14, far) * mix(0.7, 1.0, core);
		shape = max(shape, rays(far, angle, 10.0, 1.0, 0.075) * 0.85);
		c = SOOT;
		float ember = max(rays(far, angle + 0.3, 7.0, 0.72, 0.075), smoothstep(0.22, 0.05, far));
		EMISSION = tint * ember * hot * 1.6;
	} else if (kind == 4) {  // frost: a star of ice needles on a pale patch
		float patch = smoothstep(0.8, 0.62, far + 0.2 * around(angle, 12.0));
		float star = rays(far, angle, 8.0, 1.0, 0.13);
		c = mix(tint * vec3(0.4, 0.52, 0.72), vec3(0.66, 0.8, 0.92), star);
		shape = max(patch * 0.7, star);
	} else {  // splat: a puddle with drops round it
		float edge = 0.42 + 0.26 * around(angle, 8.0);
		float puddle = smoothstep(edge, edge - 0.07, far);
		float drop_at = (angle / TAU + 0.5) * 7.0;
		float i = floor(drop_at);
		vec2 off = vec2((drop_at - i - 0.5) * TAU / 7.0 * far, far - mix(0.74, 0.88, hash(i + 60.0)));
		float drops = smoothstep(0.09, 0.05, length(off));
		c = tint * mix(0.62, 0.36, smoothstep(edge - 0.2, edge - 0.02, far));
		shape = max(puddle, drops);
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	ALPHA = shape * mark.z * fade;
}

void light() {
	DIFFUSE_LIGHT += (LIGHT_IS_DIRECTIONAL ? 0.42 + 0.58 * ATTENUATION : ATTENUATION) * LIGHT_COLOR / PI;
}
