shader_type spatial;
// Runes etched into worn gear (rune-marks spec 2026-12-28): a zigzag line of
// amber light, one per imbued rune. The mesh is built by RuneEngraving:
// UV.x = metres from the mark's centre line, UV.y = metres along it,
// COLOR.a = fades the line out on surfaces it would smear over,
// UV2.x = which mark this is, UV2.y = the mark's half height in metres.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform vec3 amber : source_color = vec3(0.94, 0.56, 0.10);
uniform vec3 hot : source_color = vec3(1.0, 0.90, 0.60);
// The line's colour from afar.
uniform vec3 ember : source_color = vec3(1.0, 0.52, 0.0);
// The cut edge around the light, so the line also reads on gold.
uniform vec3 groove : source_color = vec3(0.22, 0.09, 0.02);
// Above 1 the scenery's bloom picks the marks up.
uniform float energy = 1.5;
// 0 = steady (Reduce Motion), 1 = breathing with a glint running along.
uniform float motion : hint_range(0.0, 1.0) = 1.0;

// Metres between two peaks of the zigzag.
const float TOOTH = 0.075;
// Metres the marks are drawn in front of the gear. Toward the camera and not
// along the normal: blades are modelled inside out. Every camera is orthographic,
// so this moves nothing on screen.
const float LIFT = 0.012;

void vertex() {
	mat4 to_view = VIEW_MATRIX * MODEL_MATRIX;
	VERTEX = (to_view * vec4(VERTEX, 1.0)).xyz;
	VERTEX.z += LIFT * length(MODEL_MATRIX[0].xyz);
	NORMAL = normalize(mat3(to_view) * NORMAL);
}

void fragment() {
	float reach = max(UV2.y, 0.001);
	float zigzag = abs(fract(UV.y / TOOTH) - 0.5) * 2.0 - 0.5;
	float d = abs(UV.x - zigzag * reach * 0.5) / reach;
	float edge = max(fwidth(d), 0.02);
	// A line a pixel or two wide (the mission camera) is drawn broader and keeps
	// only its deep colour: the hot core would wash out on pale steel.
	float far = smoothstep(0.2, 0.42, edge);
	float half_width = mix(0.20, 0.42, far);
	float core = 1.0 - smoothstep(half_width - edge, half_width + edge, d);
	float halo = pow(max(1.0 - d, 0.0), 2.0) * (1.0 - smoothstep(0.7, 1.0, abs(UV.x) / reach));
	float breath = 1.0 + motion * 0.18 * sin(TIME * 2.2 + UV2.x * 1.9);
	float glint = motion * pow(max(sin(UV.y * 9.0 - TIME * 2.6 + UV2.x * 2.4), 0.0), 12.0);
	// Only drawn when it is a pixel wide or more; from afar it would dull the light.
	float cut = (1.0 - smoothstep(0.32, 0.40, d)) * (1.0 - core) * (1.0 - smoothstep(0.08, 0.2, edge));
	vec3 light = mix(amber, hot, clamp(core * 0.55 + glint * 0.45, 0.0, 1.0)) * energy * breath;
	light = mix(light, ember * breath * (1.0 + glint * 0.5), far);
	ALBEDO = mix(light, groove, cut);
	ALPHA = clamp(max(max(core, cut * 0.7), halo * mix(0.55, 0.95, far) * breath), 0.0, 1.0) * COLOR.a;
}
