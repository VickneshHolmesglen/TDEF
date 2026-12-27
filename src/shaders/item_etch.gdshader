shader_type canvas_item;
// The item on the Forge's anvil (rune-marks spec 2026-12-28, slice 2): the
// picture with one etched amber zigzag per rune, and the flash of a strike.
// Canvas sibling of rune_marks.gdshader, which marks the worn 3D gear.

uniform int marks = 0;
// How far the newest mark has run out from its middle, 0..1.
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 flash_color : source_color = vec3(1.0, 0.93, 0.76);
uniform vec3 amber : source_color = vec3(0.98, 0.62, 0.12);
uniform vec3 hot : source_color = vec3(1.0, 0.93, 0.68);
uniform vec3 groove : source_color = vec3(0.16, 0.07, 0.02);
// Weapons lie from bottom left (tip) to top right (grip): their marks run
// across the blade instead of straight across the picture.
uniform bool held = false;
// 0 = steady (Reduce Motion), 1 = breathing.
uniform float motion : hint_range(0.0, 1.0) = 1.0;

const float TOOTH = 0.085;
const float SWING = 0.035;

// The item pictures are drawn at about a seventh of their size and carry no
// mipmaps, so the shrink is averaged here.
vec4 shrunk(sampler2D picture, vec2 uv, vec2 footprint) {
	vec4 sum = vec4(0.0);
	for (int y = 0; y < 4; y++) {
		for (int x = 0; x < 4; x++) {
			vec4 tap = texture(picture, uv + (vec2(float(x), float(y)) / 4.0 - 0.375) * footprint);
			sum += vec4(tap.rgb * tap.a, tap.a);
		}
	}
	return vec4(sum.rgb / max(sum.a, 0.001), sum.a / 16.0);
}

void fragment() {
	vec4 item = shrunk(TEXTURE, UV, fwidth(UV));
	vec2 along_axis = held ? normalize(vec2(-1.0, 1.0)) : vec2(0.0, 1.0);
	vec2 span = held ? vec2(-0.12, 0.46) : vec2(-0.26, 0.32);
	float along = dot(UV - 0.5, along_axis);
	float across = dot(UV - 0.5, vec2(along_axis.y, -along_axis.x));
	float zigzag = (abs(fract(across / TOOTH) - 0.5) * 2.0 - 0.5) * SWING;
	vec3 color = item.rgb;
	for (int i = 0; i < marks; i++) {
		float d = abs(along - mix(span.x, span.y, (float(i) + 0.5) / float(marks)) - zigzag);
		float front = i == marks - 1 ? reveal * 0.62 : 1.0;
		float shown = 1.0 - smoothstep(front - 0.04, front, abs(across) + 0.001);
		// The tip of a line still running is white hot.
		float tip = (1.0 - reveal) * smoothstep(front - 0.16, front - 0.03, abs(across)) * float(i == marks - 1);
		float breath = 1.0 + motion * 0.12 * sin(TIME * 2.2 + float(i) * 1.9);
		color = mix(color, groove, (1.0 - smoothstep(0.013, 0.019, d)) * 0.85 * shown);
		color += amber * exp(-d * 38.0) * 0.38 * shown * breath;
		color = mix(color, mix(amber, hot, clamp(0.35 * breath + tip, 0.0, 1.0)), (1.0 - smoothstep(0.006, 0.011, d)) * shown);
	}
	COLOR = vec4(mix(color, flash_color, flash), item.a);
}
