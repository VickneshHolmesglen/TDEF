class_name MonsterSpawnRequest
extends Resource

## Event-payload Resource for the monster_spawn_requested EventBus signal.
##
## ADR-0001 Rule 3: 6 fields — requires Resource subclass payload.
## ADR-0009: Event-payload Resources are short-lived; never saved as .tres files.
## GDD source: design/gdd/event-bus.md — Wave Manager event catalogue.
##
## Emitted by: Wave Manager (per spawn entry during WAVE_ACTIVE, after pre_delay elapses).
## Key subscribers: Monster System (instantiate entity).
##
## IMPORTANT — wave_reward_scalar:
##   Consumed by Resource Economy only.
##   Monster System must NOT apply wave_reward_scalar to combat stats.
##   Monster System forwards this value unchanged into MonsterDiedEvent.

@export var monster_id: StringName = &""
@export var spawn_cell: Vector2i = Vector2i(-1, -1)
@export var wave_index: int = -1
@export var difficulty_tier: int = 0
@export var wave_reward_scalar: float = 1.0
@export var is_penultimate_wave: bool = false
## Swarm waves (2026-12-15): spawn a tiny swarm member (less HP, smaller body,
## reduced reward, no affix roll) instead of a full monster.
@export var swarmling: bool = false
## Ambush burrowers (2026-12-19): > 0 = surface this far along the route; a
## flyer dives in there instead (WaveSpawnEntry.surface_fraction).
@export var surface_fraction: float = 0.0
## Captains (2026-12-23): name key of a named mini-boss, &"" for a normal spawn
## (WaveSpawnEntry.captain_name_key).
@export var captain_name_key: StringName = &""
## Endless mode (2026-12-24): extra HP factor on top of the wave and difficulty
## growth, 1.0 everywhere else.
@export var hp_mult: float = 1.0
