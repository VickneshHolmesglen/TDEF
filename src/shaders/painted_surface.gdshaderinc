// PBR surface detail of the painted style (ADR-0046). The packed textures of
// tools/asset-pipeline/hd2d/generate_pbr_surfaces.py hold normal xy, roughness
// and cavity; colour stays with the palette of the map.

// Same surface seen along the three axes of a space, blended by the normal.
// Returns the bent normal in that space; `rough_cavity` gets the other two channels.
vec3 triplanar_surface(sampler2D surface, vec3 p, vec3 n, float strength, out vec2 rough_cavity) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec4 sx = texture(surface, p.zy * vec2(1.0, -1.0));
	vec4 sy = texture(surface, p.xz);
	vec4 sz = texture(surface, p.xy * vec2(1.0, -1.0));
	vec2 dx = (sx.xy * 2.0 - 1.0) * w.x;
	vec2 dy = (sy.xy * 2.0 - 1.0) * w.y;
	vec2 dz = (sz.xy * 2.0 - 1.0) * w.z;
	vec3 bend = vec3(0.0, dx.y, dx.x) + vec3(dy.x, 0.0, -dy.y) + vec3(dz.x, dz.y, 0.0);
	rough_cavity = sx.zw * w.x + sy.zw * w.y + sz.zw * w.z;
	return normalize(n + bend * strength);
}

// GGX highlight of one light. `f0` is the reflectance: 0.04 for stone and leaves,
// the metal's own colour for metal.
vec3 ggx_highlight(vec3 n, vec3 v, vec3 l, float rough, vec3 f0) {
	vec3 h = normalize(v + l);
	float nl = max(dot(n, l), 0.0);
	float nv = max(dot(n, v), 0.001);
	float nh = max(dot(n, h), 0.0);
	float a = max(rough * rough, 0.02);
	float a2 = a * a;
	float d = nh * nh * (a2 - 1.0) + 1.0;
	float spread = a2 / (PI * d * d);
	float k = a * 0.5;
	float shade = 0.25 / ((nv * (1.0 - k) + k) * (nl * (1.0 - k) + k));
	vec3 fresnel = f0 + (1.0 - f0) * pow(1.0 - max(dot(v, h), 0.0), 5.0);
	return spread * shade * fresnel * nl;
}
