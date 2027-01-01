shader_type spatial;
// Painted-vector towers (ADR-0045) with cloth that flutters. Kept apart because
// moving vertices costs the rest of the tower its shared shadow pass.
render_mode specular_disabled;

#define CLOTH
#include "res://src/shaders/painted_tower_body.gdshaderinc"
