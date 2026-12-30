shader_type spatial;
// Painted-vector towers (ADR-0045): the tower's own texture, brightened and a
// little more saturated, under the same soft banded sun light as the painted
// scenery, so 3D towers sit in the painted world without losing their detail.
render_mode specular_disabled;

#include "res://src/shaders/painted_tower_body.gdshaderinc"
