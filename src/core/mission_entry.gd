class_name MissionEntry
extends Resource

## Static, immutable mission catalogue entry — boot-loaded via GameDataRegistry.
##
## Story: production/epics/epic-07-cross-cutting-flow/story-008-missionselect-catalogue-cell-size.md
## Governing ADR: docs/architecture/adr-0028-mission-select-runtime-state.md
## GDD source: design/gdd/mission-select.md (Rule 1 — static fields only;
## `completion_records` deliberately excluded here per ADR-0028's static/runtime
## split, mirroring ADR-0027's Tarot fix — see MissionSelect's own runtime
## CompletionLedger for that mutable state instead).
##
## Distinct from MissionResource (src/core/mission_resource.gd, S5-02): that
## Resource owns player-facing objective text only. This Resource owns the
## structural/gameplay catalogue data (grid footprint, wave linkage, difficulty).
## Both are keyed by the same mission_id but loaded from separate directories
## to avoid GameDataRegistry directory-scan collisions — see
## GameDataRegistry.DEFAULT_MISSION_ENTRIES_DIR.

## Unique mission identifier — matches the mission_launched EventBus payload key.
@export var mission_id: String = ""
## Player-facing catalogue display name (distinct from MissionResource.objective_text).
@export var display_name: String = ""
## Embedded grid footprint. cell_size must always be 64.0 (GDD Rule 2 — closes
## Grid System OQ-4); grid_cols/grid_rows/_cell_types are the actual per-mission lever.
@export var grid_config: GridConfig = null
## Path to this mission's WaveConfig resource (assets/data/waves/{mission_id}_waves.tres).
@export var wave_config_path: String = ""
## Display cache only — must match the linked WaveConfig.wave_scripts.size() at
## content-authoring time. Wave Manager's loaded WaveConfig remains the sole
## runtime source of truth; Mission Select never reads WaveConfig at runtime.
@export var base_wave_count: int = 5
## Suggested difficulty tier (1-3) shown in the catalogue UI.
@export var recommended_difficulty_tier: int = 1
## Position in the campaign (1 = first). Mission Select lists cards in this
## order, ties broken by mission_id. 0 = unordered (sorts last). Added
## 2026-11-02 when the catalogue grew from 4 to 8 missions.
@export var campaign_order: int = 0
## Where the map sits on the campaign map (campaign-map spec 2026-12-26), as a
## share of the map's width and height. tools/asset-pipeline/campaign_map.py
## paints the country around it, so rerun that after a change.
@export var map_position: Vector2 = Vector2(0.5, 0.5)
## Generated-path character (2026-11-03): every launch builds a new layout
## with MapGenerator; these shape it. spawn_count 1 or 2 (a second entrance
## whose lane merges into the main one); path_winding 0 (nearly straight) to
## 1 (coils freely), 0.5 = the original generator.
@export var spawn_count: int = 1
@export var path_winding: float = MapGenerator.DEFAULT_WINDING
## Terrain character (spec 2026-11-07-3d-terrain §5.1): hills and rivers
## generated with the path every launch. null = flat and dry.
@export var terrain_profile: TerrainProfile = null
## Mission events (supply caches, ambush packs) roll on this map. Off on
## the_gap so a brand-new player's first run stays calm (user, 2026-12-08).
@export var mission_events: bool = true
## The war totem only this map's land raises beside the three common ones
## (war-totems spec 2027-01-03): WarTotems.EMBER, FROST or MIRE. &"" = none.
@export var land_totem: StringName = &""
## Map hazard of this map (map-hazards spec 2026-12-25), named on Mission
## Select. &"" = none; RollingBoulders.HAZARD_ID = boulders roll up the lane,
## LavaVents.HAZARD_ID = vents on the lane erupt, RisingWater.HAZARD_ID = the
## rivers flood the lane.
@export var hazard: StringName = &""
## Rubble piles on the best building spots of this map (rubble-piles spec
## 2026-12-25): clearing one uncovers a cheap old foundation. 0 = none.
@export var rubble_piles: int = 0
## The lane splits in two and meets again; the player opens one lane at a time
## (lane-switch spec 2026-12-25). Only for maps with one entrance.
@export var lane_fork: bool = false
## This map's own rules on harder runs (difficulty-rules spec 2026-12-26), ids
## of RunTwists.difficulty: Hard plays under the first, Nightmare and Ascension
## under both. &"" = none.
@export var hard_rule: StringName = &""
@export var nightmare_rule: StringName = &""
## design/gdd/mission-select.md "Mission list presentation": "a small flat
## environment-motif icon (silhouette-level, not a diorama render)" shown per
## card. Optional at load time (null renders as no icon, not an error) since
## not every mission entry is guaranteed art-complete the moment it's
## authored — matches this project's established "content can lag code"
## tolerance for other optional per-entry art fields.
## Lazy-loaded (2026-10-11, VRAM step B): the .tres stores only the file
## path, so loading every definition at boot no longer pulls its art into
## VRAM. The texture loads on first read and is then kept; assigning a
## texture directly (tests, generated definitions) overrides the path.
@export_file("*.png") var icon_path: String = ""
var icon: Texture2D:
	get:
		if not _icon_loaded:
			_icon_loaded = true
			if icon_path != "":
				_icon = load(icon_path) as Texture2D
		return _icon
	set(value):
		_icon = value
		_icon_loaded = true
var _icon: Texture2D = null
var _icon_loaded: bool = false


## Whether mission events roll on `mission_id`'s map. Unknown missions (tests,
## generated maps) keep them on.
## Example: MissionEntry.events_enabled_for(GGameDataRegistry.get_mission_entry("the_gap")) == false
static func events_enabled_for(entry: MissionEntry) -> bool:
	return entry == null or entry.mission_events


## The rules a run on `tier` plays under (1 Normal, 2 Hard, 3 Nightmare, 4+
## Ascension), as RunTwists ids.
## Example: entry.difficulty_rules(2) == [&"forced_march"] on The Gap.
func difficulty_rules(tier: int) -> Array[StringName]:
	var rules: Array[StringName] = []
	if tier >= 2 and hard_rule != &"":
		rules.append(hard_rule)
	if tier >= DifficultyRewards.BRUTAL_TIER and nightmare_rule != &"":
		rules.append(nightmare_rule)
	return rules


## Localization key of `hazard_id`'s one-line warning.
## Example: tr(MissionEntry.hazard_key(&"boulders"))
static func hazard_key(hazard_id: StringName) -> String:
	return "HAZARD_%s" % String(hazard_id).to_upper()


## Load-time validation. Called by GameDataRegistry at boot (ADR-0009 pattern).
func validate() -> Array[String]:
	var errors: Array[String] = []
	if mission_id == "":
		errors.append("mission_id must not be empty")
	if display_name == "":
		errors.append("display_name must not be empty")
	if grid_config == null:
		errors.append("grid_config must not be null")
	elif grid_config.cell_size != 64.0:
		errors.append("grid_config.cell_size must be exactly 64.0 (got %f) — GDD Rule 2" % grid_config.cell_size)
	if wave_config_path == "":
		errors.append("wave_config_path must not be empty")
	if base_wave_count <= 0:
		errors.append("base_wave_count must be > 0 (got %d)" % base_wave_count)
	if spawn_count < 1 or spawn_count > MapGenerator.MAX_SPAWNS:
		errors.append("spawn_count must be in [1,%d] (got %d)" % [MapGenerator.MAX_SPAWNS, spawn_count])
	if lane_fork and spawn_count != 1:
		errors.append("lane_fork needs spawn_count 1 (got %d)" % spawn_count)
	if rubble_piles < 0:
		errors.append("rubble_piles must be >= 0 (got %d)" % rubble_piles)
	if not Rect2(0.0, 0.0, 1.0, 1.0).has_point(map_position):
		errors.append("map_position must be in [0,1) (got %s)" % map_position)
	if path_winding < 0.0 or path_winding > 1.0:
		errors.append("path_winding must be in [0,1] (got %f)" % path_winding)
	if recommended_difficulty_tier < 1 or recommended_difficulty_tier > 3:
		errors.append("recommended_difficulty_tier must be in [1,3] (got %d)" % recommended_difficulty_tier)
	for rule: StringName in [hard_rule, nightmare_rule]:
		if rule != &"" and not RunTwists.load_default().difficulty.has(rule):
			errors.append("unknown difficulty rule '%s'" % rule)
	if hard_rule != &"" and hard_rule == nightmare_rule:
		errors.append("hard_rule and nightmare_rule must differ (both '%s')" % hard_rule)
	return errors
