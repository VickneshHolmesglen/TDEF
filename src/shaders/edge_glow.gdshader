shader_type canvas_item;
// Glow along one screen edge, strongest at the edge itself: the breach flash of
// MissionHud. The rect's colour gives hue and strength.

// Side of the rect that lies on the screen's edge: 0 top, 1 bottom, 2 left, 3 right.
uniform int side = 0;

void fragment() {
	vec2 from_edge = side == 1 || side == 3 ? 1.0 - UV : UV;
	float inward = side < 2 ? from_edge.y : from_edge.x;
	COLOR.a *= pow(1.0 - inward, 2.2);
}
