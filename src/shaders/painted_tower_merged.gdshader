shader_type spatial;
// painted_tower.gdshader for merged tower parts (TowerMeshMerger, ADR-0050).
render_mode specular_disabled;

#define MERGED
#include "res://src/shaders/painted_tower_body.gdshaderinc"
