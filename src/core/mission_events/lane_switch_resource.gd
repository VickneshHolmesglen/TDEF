class_name LaneSwitchResource
extends Resource

## Numbers of the lane switch (lane-switch spec 2026-12-25). How much brambles
## slow is in TerrainTuning.bramble_speed_mult. Read by LaneSwitch from
## assets/data/mission_events/lane_switch.tres.
##
## Example:
##   var numbers: LaneSwitchResource = load(LaneSwitch.NUMBERS_PATH)

## Seconds between two switches during a wave. Between waves there is no wait.
@export var cooldown_s: float = 12.0
## How close to the signpost a click counts, in cells.
@export var click_reach_cells: float = 0.75
