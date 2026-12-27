extends Resource

## Shared tuning only. Runtime counters belong to the hero, tower or monster.
@export_group("Readiness")
@export_range(0, 250, 5) var skill_buffer_ms: int = 120
@export_range(0.01, 0.5, 0.01) var tower_retry_seconds: float = 0.06
@export_range(0.05, 1.0, 0.05) var support_retry_seconds: float = 0.25

@export_group("Water")
@export_range(0.0, 1.0, 0.05) var shock_seconds: float = 0.35
@export_range(1.0, 6.0, 0.1) var shock_cooldown_seconds: float = 2.0
@export_range(0.0, 0.75, 0.05) var frost_slow: float = 0.2
@export_range(0.0, 4.0, 0.05) var frost_seconds: float = 1.25
