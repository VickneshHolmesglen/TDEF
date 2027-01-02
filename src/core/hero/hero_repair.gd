class_name HeroRepair
extends Node

## Repairing towers by hand (2026-12-24, GDD hero.md Rule 26d): during a wave,
## holding the repair key next to a damaged tower makes the hero hammer it back
## into shape, a share of its max HP per blow. The price is the hero: standing
## still, no basic attacks, and any damage taken interrupts the work.
## With no damaged tower in reach the same key and blows clear a rubble pile
## (rubble-piles spec 2026-12-25). In an escort mission a damaged caravan comes
## before both (escort-mission spec 2026-12-25), and a war totem before towers and
## rubble (war-totems spec 2027-01-03): it is the reason the hero stands there.
##
## Mission-scoped: MissionScene creates one in _ready() and injects the hero and
## the tower system. Nothing is saved. Numbers live in HeroTuning (repair_*).
##
## Usage:
## [codeblock]
## var repair := HeroRepair.new()
## repair.hero = hero
## repair.tower_system = tower_system
## repair.rubble = rubble_piles  # optional
## repair.caravan = escort_caravan  # optional
## repair.totems = war_totems  # optional
## add_child(repair)
## [/codeblock]

var hero: Hero = null
var tower_system: TowerSystem = null
## The map's rubble piles, or null when there is nothing to clear.
var rubble: RubblePiles = null
## The caravan of an escort mission, or null.
var caravan: EscortCaravan = null
## The enemy's war totems, or null.
var totems: WarTotems = null

var _tuning: HeroTuning = HeroTuning.load_default()
## The damaged tower in reach that the key repairs, -1 when there is none.
var _target_id: int = -1
## The rubble pile in reach that the key clears while no tower needs it.
var _rubble_cell: Vector2i = RubblePiles.NO_CELL
## True while the damaged caravan is in reach; tower and rubble then wait.
var _at_caravan: bool = false
## The war totem in reach while the caravan needs nothing; tower and rubble then wait.
var _totem_cell: Vector2i = WarTotems.NO_CELL
var _working: bool = false
## Seconds until the next hammer blow lands, and whether it is being swung.
var _blow_remaining: float = 0.0
var _swinging: bool = false
var _interrupted_remaining: float = 0.0


func _ready() -> void:
	GEventBus.hero_damage_taken.connect(_on_hero_damage_taken)


func _exit_tree() -> void:
	GEventBus.hero_damage_taken.disconnect(_on_hero_damage_taken)


func _physics_process(delta: float) -> void:
	tick(delta, hero.input_enabled and Input.is_action_pressed(&"repair"))


## The damaged tower the hero could repair right now, or -1.
## Example: repair.get_target()
func get_target() -> int:
	return _target_id


## The rubble pile the hero could clear right now, or RubblePiles.NO_CELL.
func get_rubble_target() -> Vector2i:
	return _rubble_cell


## True when the key repairs the caravan right now.
func is_at_caravan() -> bool:
	return _at_caravan


## True when the key hammers on a war totem right now.
func is_at_totem() -> bool:
	return _totem_cell != WarTotems.NO_CELL


## True while the hero is hammering away at whatever is in reach.
func is_working() -> bool:
	return _working


## Advances the work by `delta` s; `held` is the repair key. Runs from
## _physics_process; tests call it.
func tick(delta: float, held: bool) -> void:
	_interrupted_remaining = maxf(0.0, _interrupted_remaining - delta)
	var previous: int = _target_id
	var previous_cell: Vector2i = _rubble_cell
	var previous_caravan: bool = _at_caravan
	_set_at_caravan(caravan != null and tower_system.is_wave_active() and hero.get_current_hp() > 0.0 \
			and caravan.is_repairable_from(hero.global_position, _tuning.repair_range_cells))
	var previous_totem: Vector2i = _totem_cell
	_set_totem(_find_totem())
	_set_target(_find_target())
	_set_rubble_target(_find_rubble())
	var works: bool = held and (_at_caravan or is_at_totem() or _target_id != -1 or _rubble_cell != RubblePiles.NO_CELL) \
			and _interrupted_remaining <= 0.0 and hero.can_repair()
	if works and (not _working or previous != _target_id or previous_cell != _rubble_cell \
			or previous_caravan != _at_caravan or previous_totem != _totem_cell):
		_start_blow(_tuning.repair_blow_s)
	_working = works
	hero.set_repairing(works)
	if not works:
		return
	_blow_remaining -= delta
	if not _swinging and _blow_remaining <= HeroSwing.windup_seconds(HeroSwing.HAMMER):
		_swinging = true
		var at: Vector2
		if _at_caravan:
			at = caravan.get_position()
		elif is_at_totem():
			at = totems.get_center(_totem_cell)
		elif _target_id != -1:
			at = tower_system.get_tower_position(_target_id)
		else:
			at = rubble.get_center(_rubble_cell)
		hero.play_repair_blow(at, maxf(_blow_remaining, 0.0))
	if _blow_remaining <= 0.0:
		_start_blow(_blow_remaining + _tuning.repair_blow_s)
		if _at_caravan:
			caravan.repair_blow()
		elif is_at_totem():
			totems.strike(_totem_cell)
		elif _target_id != -1:
			tower_system.repair_tower(_target_id, _tuning.repair_share_per_blow, _tuning.repair_jam_cut_s)
		else:
			rubble.strike(_rubble_cell)


func _start_blow(seconds: float) -> void:
	_blow_remaining = seconds
	_swinging = false


func _find_totem() -> Vector2i:
	if totems == null or _at_caravan or not tower_system.is_wave_active() or hero.get_current_hp() <= 0.0:
		return WarTotems.NO_CELL
	return totems.reachable_from(hero.global_position)


## Keeps the tower being worked on while it is damaged and in reach, so two
## damaged neighbours don't trade the hammer; otherwise the nearest one.
func _find_target() -> int:
	if _at_caravan or is_at_totem() or not tower_system.is_wave_active() or hero.get_current_hp() <= 0.0:
		return -1
	if _working and tower_system.is_repairable_from(_target_id, hero.global_position, _tuning.repair_range_cells):
		return _target_id
	return tower_system.nearest_damaged_tower(hero.global_position, _tuning.repair_range_cells)


## A damaged tower always comes first; the pile being worked on is kept.
func _find_rubble() -> Vector2i:
	if rubble == null or _at_caravan or is_at_totem() or _target_id != -1 or not tower_system.is_wave_active() or hero.get_current_hp() <= 0.0:
		return RubblePiles.NO_CELL
	if _working and rubble.is_in_reach(_rubble_cell, hero.global_position):
		return _rubble_cell
	return rubble.nearest(hero.global_position)


func _set_at_caravan(in_reach: bool) -> void:
	if in_reach == _at_caravan:
		return
	_at_caravan = in_reach
	GEventBus.hero_caravan_in_reach_changed.emit(in_reach)


func _set_totem(cell: Vector2i) -> void:
	if cell == _totem_cell:
		return
	_totem_cell = cell
	GEventBus.hero_war_totem_in_reach_changed.emit(totems.get_center(cell) if is_at_totem() else Vector2.INF)


func _set_rubble_target(cell: Vector2i) -> void:
	if cell == _rubble_cell:
		return
	_rubble_cell = cell
	GEventBus.hero_rubble_target_changed.emit(cell)


func _set_target(tower_id: int) -> void:
	if tower_id == _target_id:
		return
	_target_id = tower_id
	GEventBus.hero_repair_target_changed.emit(tower_id)


func _on_hero_damage_taken(amount: int, _source_type: int) -> void:
	if amount > 0 and _working:
		_interrupted_remaining = _tuning.repair_interrupt_s
