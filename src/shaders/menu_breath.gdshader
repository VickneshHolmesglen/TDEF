shader_type canvas_item;
// The main menu painting breathing: it swells about its centre and settles again.
// Never smaller than its frame, so no edge shows.

// 3600 (where TIME wraps) should be a multiple of this.
uniform float breath_seconds = 7.5;
uniform float swell = 0.028;
// Brighter at the fullest point of the breath.
uniform float glow = 0.05;

void fragment() {
	float breath = 0.5 - 0.5 * cos(TIME * TAU / breath_seconds);
	vec2 uv = (UV - 0.5) / (1.0 + swell * breath) + 0.5;
	COLOR = texture(TEXTURE, uv);
	COLOR.rgb *= 1.0 + glow * breath;
}
