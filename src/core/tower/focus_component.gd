class_name FocusComponent
extends Resource

## Focus slot component (ADR-0008 Amendment 2026-07-19 — implementation
## catch-up). Schema per design/gdd/tower.md's Focus table (lines ~77-84).

## Content-authored identifier for this named component asset — see
## FoundationComponent.component_id's doc comment.
@export var component_id: String = ""

@export var targeting_mode: String = "CLOSEST_TO_GOAL"  # CLOSEST_TO_GOAL | SPAWN_ORDER | LOWEST_HP | HIGHEST_HP | SCATTER
@export var attack_range_cells: int = 3       # [1, 8]
## Siege towers (backlog 2026-12-14): a blind zone around the tower. Monsters
## within this many cells (the WorldRange circle, like attack_range_cells)
## can't be targeted, so a long-range lobber needs other towers covering its
## foot. 0 = no blind zone. Must stay below attack_range_cells.
@export var min_range_cells: int = 0          # [0, attack_range_cells - 1]
## Detection (backlog 2026-12-18): stealthed monsters within this many cells
## of the tower (the WorldRange circle) are revealed to every tower, the same
## as when the Hero stands near them. 0 = no detection. The Seer's Lantern
## detects across its whole aura (3 cells). A jammed tower detects nothing.
@export var detection_radius_cells: int = 0   # [0, 8]
@export var cone_half_angle: float = 180.0    # [22.5, 180.0]
@export var facing_direction: String = "N"    # N|NE|E|SE|S|SW|W|NW
## Rift Obelisk (boss-blueprints spec 2026-12-27): it reaches the whole map, and
## attack_range_cells, hills and range bonuses don't matter.
@export var whole_map: bool = false
@export var damaged: bool = false


func validate() -> bool:
	var valid: bool = true
	if attack_range_cells < 1 or attack_range_cells > 8:
		push_error("[FocusComponent] attack_range_cells %d outside [1, 8]" % attack_range_cells)
		valid = false
	if min_range_cells < 0 or (min_range_cells > 0 and min_range_cells >= attack_range_cells):
		push_error("[FocusComponent] min_range_cells %d outside [0, %d]" % [min_range_cells, attack_range_cells - 1])
		valid = false
	if detection_radius_cells < 0 or detection_radius_cells > 8:
		push_error("[FocusComponent] detection_radius_cells %d outside [0, 8]" % detection_radius_cells)
		valid = false
	if cone_half_angle < 22.5 or cone_half_angle > 180.0:
		push_error("[FocusComponent] cone_half_angle %.1f outside [22.5, 180.0]" % cone_half_angle)
		valid = false
	return valid
