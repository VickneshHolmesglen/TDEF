shader_type spatial;
render_mode unshaded;
// A monster's own unlit paint with a burning edge, worn while a dare's rule is on it
// (UnitModel3D.set_edge_glow). It replaces the body's material, so it costs no extra pass.

uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 paint_tint : source_color = vec4(1.0);
// 1 where the replaced material used vertex colours.
uniform float vertex_paint = 0.0;
// 0 holds the flames still (Reduce Motion).
uniform float flicker = 1.0;
instance uniform vec3 edge_color : source_color = vec3(1.0);

varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 body = texture(paint, UV).rgb * paint_tint.rgb * mix(vec3(1.0), COLOR.rgb, vertex_paint);
	vec3 n = normalize(NORMAL);
	float edge = 1.0 - clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
	// Lit from behind and above: the outline burns, the folds of the paint stay as they were.
	float back_light = smoothstep(-0.7, 0.4, n.y);
	// Tongues of light climb the body.
	float lick = 0.5 + 0.5 * sin(height * 0.22 - TIME * 7.0 * flicker);
	float glow = smoothstep(0.4, 0.8, edge) * back_light * mix(0.7, 1.0, lick);
	ALBEDO = mix(body, edge_color, clamp(0.14 + glow, 0.0, 1.0));
}
