shader_type spatial;
// A monster cast in metal (trophy-court spec 2026-12-27): the model's painted
// texture turned into three shades of one metal, with a glint where the
// surface faces the light. `life` brings its own colours back.
render_mode unshaded;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec3 dark : source_color = vec3(0.25, 0.13, 0.08);
uniform vec3 mid : source_color = vec3(0.68, 0.4, 0.2);
uniform vec3 bright : source_color = vec3(1.0, 0.82, 0.56);
uniform float life : hint_range(0.0, 1.0) = 0.0;
// White flash while the metal changes.
uniform float glow : hint_range(0.0, 1.0) = 0.0;

// Toward the light and the viewer, in view space.
const vec3 GLINT = vec3(-0.35, 0.62, 0.70);

void fragment() {
	vec3 paint = texture(albedo_tex, UV).rgb * albedo_color.rgb;
	float shade = sqrt(dot(paint, vec3(0.299, 0.587, 0.114)));
	float facing = dot(normalize(NORMAL), normalize(GLINT));
	// The paint gives the detail, the form gives the volume.
	float tone = clamp(shade * 0.55 + facing * 0.5, 0.0, 1.0);
	vec3 metal = mix(dark, mid, smoothstep(0.12, 0.52, tone));
	metal = mix(metal, bright, smoothstep(0.6, 0.78, tone) * 0.65 + smoothstep(0.88, 0.96, facing) * 0.35);
	ALBEDO = mix(mix(metal, paint, life), vec3(1.0, 0.98, 0.9), glow);
}
