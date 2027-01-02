class_name MissionSelect
extends Node

## Autoload #12 (ADR-0028) — reclassified from scene-instanced because
## MissionRuntimeState (Story 013) must survive the SANCTUARY->MISSION scene
## transition, and retry_current_mission() (Story 013) must be callable as a
## bare global from Mission HUD (ADR-0020 Criterion B).
##
## GDD source: design/gdd/mission-select.md
## Governing ADR: docs/architecture/adr-0028-mission-select-runtime-state.md
##
## Story 009 (TR-missel-003): difficulty-tier selection (Rule 3) and per-tier
## completion tracking (Rule 4, Formula 3). record_completion() is a pure
## Formula 3 update — the mission_phase_changed subscription that measures
## real elapsed completion_time_seconds from a cached launch timestamp is
## Story 013's scope (it depends on the MissionRuntimeState launch-time
## caching that story owns); this story's ACs (AC-6/7/8) take
## completion_time_seconds as an already-known input, matching the GDD's own
## Formula 3 worked example.
##
## Story 010 (TR-missel-001, Rule 9): run-modifier toggle emission.
## Mission Select is confirmed the SOLE emitter of run_modifier_selected
## (correcting wave-manager.md's Interactions table, which previously also
## listed Tarot — tarot.md Rule 8/AC-18 already established Tarot as
## subscribe-only from the receiving side; this is the sending-side half of
## that correction). set_run_modifier() emits immediately on every call, live
## on toggle, never batched to Launch confirm (Guardrail). No clamping
## against Wave Manager's own safe ranges (Rule 9 non-duplication) — the raw
## modifier_value is emitted bit-identical to the caller's input.
##
## Story 011 (TR-missel-001, Rules 6-7): the two-step select->configure->launch
## flow and mission_launched's payload assembly. select_mission() now emits
## mission_selected and transitions to CONFIGURING, resetting modifiers/tier
## to defaults every time it's called (from BROWSING or directly from
## CONFIGURING for a different tile — Rule 6 does not distinguish the two,
## so no separate re-selection code path is needed for AC-16). back_out()
## silently returns to BROWSING (AC-17 — nothing was locked in yet).
## confirm_launch() assembles modifiers from every non-0.0 run-modifier value
## (Rule 7 payload inclusion) and emits mission_launched.
##
## Story 012 (TR-missel-001, Rule 8): the Launch validation gate.
## can_launch() checks, in order: Save & Persistence's restore pass has
## completed (_restore_completed, set via the sanctuary_state_restored
## subscription — a defensive guard only, since restore_order=11 means this
## screen should structurally never be reachable pre-restore per
## save-persistence.md); a mission_id is actually selected (state !=
## BROWSING, i.e. CONFIGURING or later); difficulty_tier holds a valid value
## in {1,2,3} (structurally guaranteed by Rule 3's default-to-recommended
## behavior — this check exists to confirm the guarantee, not because it can
## fail in practice, AC-22). confirm_launch() now calls can_launch() first
## and no-ops (no state change, no emission) if it fails — an invalid launch
## attempt never reaches EventBus at all (AC-20).
##
## Story 013 (TR-missel-001/002, Rule 10): MissionRuntimeState and
## retry_current_mission(). This is the core reason Mission Select is
## Autoload #12 — the runtime state must survive the SANCTUARY->MISSION scene
## transition. Set once at confirm_launch() success: _runtime_mission_id,
## _runtime_grid_config (the EXACT MissionEntry.grid_config instance
## reference — never .duplicate()'d, satisfying the same-instance guarantee
## structurally via GDScript Resource reference semantics), _runtime_difficulty_tier,
## _runtime_modifiers, _runtime_launch_timestamp. Cleared on mission_phase_changed
## -> MISSION_COMPLETE (state returns to BROWSING); retained unchanged on ->
## DEFEAT (arms retry_current_mission()). retry_current_mission() re-emits
## mission_launched with the identical cached values, re-delivers the same
## _runtime_grid_config instance to Grid via direct call (ADR-0005 Criterion
## A), and refreshes _runtime_launch_timestamp (AC-26 — a retried run's
## completion-time clock restarts, never cumulative with the failed attempt).
## EC-6: if MissionRuntimeState is absent, logs an error and takes no action —
## never falls back to a fresh GridConfig fetch from the catalogue.
##
## Story 014 (TR-missel-003, EC-1/EC-5/AC-29/AC-30): edge cases and state
## transitions. EC-1 (no completion_records for a mission) already holds
## structurally via get_completion_record()'s Dictionary.get()-with-default —
## no code change needed, only confirmed by this story's own test. EC-5:
## SaveRestorer persistence for _completion_ledger (get_save_data()/
## restore_save_data()/reset_to_defaults(), restore_order=11 per
## save-persistence.md) is implemented here — no other Mission Select story
## in this epic owns persistence, so it lands in this one. Orphaned entries
## (mission_id no longer resolving via GameDataRegistry) are retained
## unconditionally on restore, with the exact specified warning logged once
## per orphan — never discarded, never surfaced by the catalogue UI (which
## must walk the MissionEntry roster, never the ledger, per the Control
## Manifest Forbidden rule). DORMANT_RETRY_ARMED added to the State enum —
## entered on DEFEAT, exited only via retry_current_mission() (-> LAUNCHED)
## or an out-of-this-GDD's-scope Mission-HUD-owned abandon action (-> BROWSING).

## Alpha-scope run modifier catalogue (Rule 5/9). No composition-altering
## modifier exists among these — that purpose is deferred to content-authoring,
## per the GDD's own flagged deferral (AC-13).
const RUN_MODIFIER_IDS: Array[StringName] = [&"extend_waves", &"difficulty_growth_boost"]

const RESTORE_ORDER: int = 11

## States and Transitions table (Rule 6). DORMANT_RETRY_ARMED entered on
## DEFEAT (Story 014) — exited via retry_current_mission() (-> LAUNCHED) or
## a Mission-HUD-owned abandon action (-> BROWSING, out of this GDD's scope).
enum State { BROWSING, CONFIGURING, LAUNCHED, DORMANT_RETRY_ARMED }

var state: State = State.BROWSING

## Set true once Save & Persistence signals its restore pass has completed.
## Test seam: unit tests instantiate MissionSelect.new() without add_child(),
## so _ready() never runs — tests set this directly (same convention as
## Defense Building's _is_sanctuary seam).
var _restore_completed: bool = false

## Difficulty tier for the currently selected mission. Defaults to 1 (Normal)
## until select_mission() sets it to that mission's recommended_difficulty_tier.
var difficulty_tier: int = 1
var _current_mission_id: String = ""

## Current run-modifier stepper positions, keyed by modifier_id. Absence
## (or a stored 0.0) means "off" — only non-0.0 entries are included in
## mission_launched's payload (Rule 7).
var _run_modifiers: Dictionary[StringName, float] = {}

## outer: mission_id -> inner (untyped: difficulty_tier -> MissionCompletionRecord).
## GDScript typed Dictionaries only type the outer container (ADR-0021 limitation,
## reconfirmed by ADR-0028).
var _completion_ledger: Dictionary[String, Dictionary] = {}
## Ascendant Shards earned while the bag was full (see get_held_shards()).
var _held_shards: int = 0

## MissionRuntimeState (Rule 10) — cached in memory only, NEVER persisted to
## save (excluded entirely from get_save_data()'s payload). Empty/null means
## "no armed retry state" (EC-6).
var _runtime_mission_id: String = ""
var _runtime_grid_config: GridConfig = null
var _runtime_difficulty_tier: int = 0
var _runtime_modifiers: PackedStringArray = PackedStringArray()
var _runtime_launch_timestamp: float = 0.0

## Daily Challenge (design/quick-specs/daily-challenge-2026-11-04.md).
## _daily_date: the date the CURRENT selection was rolled for ("" = a normal
## selection). _runtime_daily_date: the date of the armed run (survives
## retries, cleared on completion). Last clear + streak are persisted.
var _daily_date: String = ""
var _runtime_daily_date: String = ""
## The daily's twists (RunTwists ids); only ever set while _daily_date is.
var _twists: Array[StringName] = []
var _daily_last_cleared: String = ""
var _daily_streak: int = 0

## Endless mode (design/quick-specs/endless-mode-2026-12-24.md).
## _endless: the CURRENT selection is an endless run. _endless_best: most waves
## survived, mission_id -> (difficulty tier -> waves), saved.
## _runtime_endless_best: the best when the armed run started, so beating it is
## announced once.
var _endless: bool = false
var _endless_best: Dictionary[String, Dictionary] = {}
## Night missions (night-missions spec 2026-12-25): the CURRENT selection is
## played in the dark.
var _night: bool = false
## Escort missions (escort-mission spec 2026-12-25): the CURRENT selection sends
## a caravan along. Never together with Endless, which has no last camp.
var _escort: bool = false
## Two-gate missions (two-gates spec 2026-12-26). Never together with Endless
## (it has a gate of its own) or Escort (its caravan needs one lane).
var _two_gates: bool = false
var _runtime_endless_best: int = 0
## Star ratings (mission-stars spec 2026-12-26): what got past the gate in the
## running attempt, and the stars of the latest victory.
var _runtime_leaks: int = 0
var _runtime_boss_leaked: bool = false
var _last_stars: int = 0
var _rating: MissionRating = preload("res://assets/data/mission_rating/mission_rating.tres")
## Bonus objectives (mission-objectives spec 2026-12-26): how many were met on
## each map, saved. It decides which one the map offers next.
var _objectives_met: Dictionary[String, int] = {}
var _objective_numbers: MissionObjectivesResource = preload("res://assets/data/mission_objectives/mission_objectives.tres")
var _endless_tuning: EndlessTuning = preload("res://assets/data/endless/endless_tuning.tres")

## Campaign unlocks (maps in campaign_order, tiers one at a time). Off = every
## map and tier open: for tests that are not about unlocking, and as a debug
## switch. Not saved.
var campaign_locks_enabled: bool = true

## Developer unlock-all switch (2026-11-03): Project Settings >
## debug/sanctuary/unlock_all_maps. Opens every map and tier without touching
## the save, so later maps can be tested without replaying the campaign.
## Ignored in release exports (OS.is_debug_build() is false there).
const DEV_UNLOCK_SETTING: String = "debug/sanctuary/unlock_all_maps"

## True when the dev switch turned the locks off this session (the Mission
## Select screen shows a tag so it is never mistaken for real progress).
var dev_unlock_active: bool = false


## Example: dev_unlock_requested(true, true) == true;
## dev_unlock_requested(false, true) == false (release build ignores it).
static func dev_unlock_requested(is_debug_build: bool, setting_value: bool) -> bool:
	return is_debug_build and setting_value


func _ready() -> void:
	if dev_unlock_requested(OS.is_debug_build(), ProjectSettings.get_setting(DEV_UNLOCK_SETTING, false)):
		campaign_locks_enabled = false
		dev_unlock_active = true
		print("MissionSelect: dev unlock-all is ON (%s) -- every map and tier is open." % DEV_UNLOCK_SETTING)
	GEventBus.sanctuary_state_restored.connect(_on_sanctuary_state_restored)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.gate_reached.connect(_on_gate_reached)
	GEventBus.item_removed.connect(_on_bag_space_maybe_freed)
	GEventBus.slot_expansion_completed.connect(_on_bag_space_maybe_freed)
	GSavePersistence.register(self, RESTORE_ORDER)


func _exit_tree() -> void:
	GEventBus.sanctuary_state_restored.disconnect(_on_sanctuary_state_restored)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.gate_reached.disconnect(_on_gate_reached)
	GEventBus.item_removed.disconnect(_on_bag_space_maybe_freed)
	GEventBus.slot_expansion_completed.disconnect(_on_bag_space_maybe_freed)
	GSavePersistence.unregister(self)


func _on_sanctuary_state_restored(_save_slot: int) -> void:
	_restore_completed = true
	_on_bag_space_maybe_freed()


## Clears MissionRuntimeState on MISSION_COMPLETE (state returns to BROWSING,
## retry no longer armed — AC-24); transitions to DORMANT_RETRY_ARMED on
## DEFEAT, retaining MissionRuntimeState unchanged (arms
## retry_current_mission()). Takes no action on any other phase (AC-30 —
## SCOUT/PRE_WAVE/WAVE_ACTIVE/INTERMISSION are not this system's concern,
## own state does not change).
func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase == "MISSION_COMPLETE":
		_record_runtime_completion()
		_record_daily_clear()
		_runtime_daily_date = ""
		_runtime_mission_id = ""
		_runtime_grid_config = null
		_runtime_difficulty_tier = 0
		_runtime_modifiers = PackedStringArray()
		_runtime_launch_timestamp = 0.0
		state = State.BROWSING
	elif new_phase == "DEFEAT":
		state = State.DORMANT_RETRY_ARMED


## Fixed 2026-11-03: record_completion() had no production caller, so no
## clear was ever recorded (every save's completion_ledger was empty and the
## mission cards always read "Not yet cleared"). The win is recorded here,
## from the launch-time cache, before MISSION_COMPLETE clears it. Emits
## mission_completion_recorded so open screens can refresh their locks.
func _record_runtime_completion() -> void:
	if _runtime_mission_id.is_empty() or _runtime_difficulty_tier < 1:
		return
	var elapsed: float = maxf(0.0, Time.get_unix_time_from_system() - _runtime_launch_timestamp)
	var first_clear: bool = not get_completion_record(_runtime_mission_id, _runtime_difficulty_tier).completed
	_last_stars = _rating.stars_for(_runtime_leaks, _runtime_boss_leaked)
	record_completion(_runtime_mission_id, _runtime_difficulty_tier, elapsed, _last_stars)
	var record: MissionCompletionRecord = get_completion_record(_runtime_mission_id, _runtime_difficulty_tier)
	for mode: StringName in MissionCompletionRecord.MODES:
		if _runtime_modifiers.has(mode) and not record.won_modes.has(mode):
			record.won_modes.append(mode)
	_award_ascension_shards(_runtime_difficulty_tier, first_clear)
	GEventBus.mission_completion_recorded.emit(_runtime_mission_id, _runtime_difficulty_tier)


## Counts leaks for the star rating. Listens to gate_reached, not
## monster_breached: WaveManager can win the mission on the last breach before
## this system would hear of it.
func _on_gate_reached(_gate: Vector2i, tier: int, _swarmling: bool) -> void:
	if state != State.LAUNCHED:
		return
	var before: int = _rating.stars_for(_runtime_leaks, _runtime_boss_leaked)
	_runtime_leaks += 1
	_runtime_boss_leaked = _runtime_boss_leaked or tier == MissionRating.BOSS_TIER
	var now: int = _rating.stars_for(_runtime_leaks, _runtime_boss_leaked)
	if now < before and not _runtime_modifiers.has(EndlessWaves.MODIFIER_ID):
		GEventBus.stars_at_stake_changed.emit(now)


func _reset_leaks() -> void:
	_runtime_leaks = 0
	_runtime_boss_leaked = false


## Stars of the latest victory, for the outcome screen.
func get_last_stars() -> int:
	return _last_stars


## Best stars on this map and difficulty; 0 if never cleared or never rated.
func get_best_stars(mission_id: String, tier: int) -> int:
	return get_completion_record(mission_id, tier).best_stars


## The rating rules, so screens can explain them.
func get_rating() -> MissionRating:
	return _rating


## The bonus objective this map offers now (a MissionObjectives kind). It stays
## until it is met, then the next one takes its place.
func get_objective(mission_id: String) -> StringName:
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
	return _objective_numbers.kind_for(entry.campaign_order if entry != null else 1, get_objectives_met(mission_id))


## How many bonus objectives were met on this map, on any difficulty.
func get_objectives_met(mission_id: String) -> int:
	return _objectives_met.get(mission_id, 0)


## Counts a met bonus objective. Called by MissionObjectives on a victory.
func record_objective(mission_id: String) -> void:
	_objectives_met[mission_id] = get_objectives_met(mission_id) + 1


## Targets and rewards of the objectives, so screens can name them.
func get_objective_numbers() -> MissionObjectivesResource:
	return _objective_numbers


## Ascension victories pay Ascendant Shards (AscensionRewards); emitted before
## mission_completion_recorded so the outcome screen can list them.
func _award_ascension_shards(tier: int, first_clear: bool) -> void:
	var shards: int = AscensionRewards.shards_for_victory(tier, first_clear)
	if shards <= 0:
		return
	# Shardbound temperament (menagerie-rehoming spec): HABITAT bonus per win.
	shards = roundi(float(shards) * (1.0 + GMenagerie.trait_bonus(Temperament.SHARDBOUND)))
	_held_shards += shards
	deliver_held_shards()
	GEventBus.ascension_shards_awarded.emit(shards, first_clear)


## Shards earned but not yet in the bag (it was full). Saved; delivered by
## deliver_held_shards() as soon as there is room, so a once-only first-clear
## bounty is never lost.
## Today's Daily Challenge setup (DailyChallenge.roll over the launchable
## maps): {mission_id, twists, tier, date}. Tier = the best tier the
## player has cleared on that map (1 if none): their proven level, which the
## twists then change.
func get_daily_setup(now_unix: float = Time.get_unix_time_from_system()) -> Dictionary:
	var key: String = DailyChallenge.date_key(now_unix)
	var candidates: Array[String] = []
	for mission_id: String in GGameDataRegistry.get_all_mission_entries().keys():
		if is_mission_unlocked(mission_id):
			candidates.append(mission_id)
	var setup: Dictionary = DailyChallenge.roll(key, candidates)
	var mission_id: String = setup["mission_id"]
	setup["tier"] = maxi(1, get_highest_completed_tier(mission_id)) if not mission_id.is_empty() else 1
	setup["date"] = key
	return setup


## Selects today's Daily Challenge: the rolled map, tier and twists. The map
## goes through the normal selection path (so the screen and Tarot see the
## usual mission_selected event). False if no map is open.
func select_daily(now_unix: float = Time.get_unix_time_from_system()) -> bool:
	var setup: Dictionary = get_daily_setup(now_unix)
	if (setup["mission_id"] as String).is_empty():
		return false
	select_mission(setup["mission_id"])
	difficulty_tier = setup["tier"]
	_twists.assign(setup["twists"])
	_daily_date = setup["date"]
	return true


## Twists of the current selection (RunTwists ids), empty outside the daily.
func get_twists() -> Array[StringName]:
	return _twists.duplicate()


## Every rule the current selection plays under (RunTwists ids): the daily's
## twists, or the map's own rules for the chosen difficulty. The daily keeps to
## its twists, so its rules are the same for everyone that day.
## Example: select_mission("the_gap"), set_difficulty_tier(2) -> [&"forced_march"]
func get_run_rules() -> Array[StringName]:
	if is_daily_selected():
		return get_twists()
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(_current_mission_id)
	return entry.difficulty_rules(difficulty_tier) if entry != null else ([] as Array[StringName])


## A changed setup is no longer the daily, and loses its twists.
func _end_daily() -> void:
	_daily_date = ""
	_twists.clear()


## True while the current selection is today's daily (for the screen).
func is_daily_selected() -> bool:
	return not _daily_date.is_empty()


func has_cleared_daily(key: String) -> bool:
	return _daily_last_cleared == key


func get_daily_streak() -> int:
	return _daily_streak


func get_daily_last_cleared() -> String:
	return _daily_last_cleared


## First clear of the armed daily's date: advance the streak and grant shards
## through the held-shard path (full bag safe). Repeat clears pay nothing.
func _record_daily_clear() -> void:
	if _runtime_daily_date.is_empty() or _daily_last_cleared == _runtime_daily_date:
		return
	_daily_streak = DailyChallenge.next_streak(_runtime_daily_date, _daily_last_cleared, _daily_streak)
	_daily_last_cleared = _runtime_daily_date
	var shards: int = DailyChallenge.clear_shards(_daily_streak)
	_held_shards += shards
	deliver_held_shards()
	GEventBus.ascension_shards_awarded.emit(shards, false)


## Endless opens on a map and difficulty once that difficulty is cleared there.
func is_endless_unlocked(mission_id: String, tier: int) -> bool:
	if not campaign_locks_enabled:
		return true
	return get_completion_record(mission_id, tier).completed


## Turns Endless on or off for the current selection; ignored while it is locked.
func set_endless(enabled: bool) -> void:
	_endless = enabled and is_endless_unlocked(_current_mission_id, difficulty_tier)
	_escort = _escort and not _endless
	_two_gates = _two_gates and not _endless
	_end_daily()


func is_endless_selected() -> bool:
	return _endless


## Night opens on a map and difficulty once that difficulty is cleared there,
## the same rule as Endless; the two can be combined.
## Example: is_night_unlocked("the_gap", 1) is true once The Gap is cleared on Normal.
func is_night_unlocked(mission_id: String, tier: int) -> bool:
	return is_endless_unlocked(mission_id, tier)


## Turns Night on or off for the current selection; ignored while it is locked.
func set_night(enabled: bool) -> void:
	_night = enabled and is_night_unlocked(_current_mission_id, difficulty_tier)
	_end_daily()


func is_night_selected() -> bool:
	return _night


## Escort opens on a map and difficulty once that difficulty is cleared there,
## the same rule as Endless and Night.
## Example: is_escort_unlocked("the_gap", 1) is true once The Gap is cleared on Normal.
func is_escort_unlocked(mission_id: String, tier: int) -> bool:
	return is_endless_unlocked(mission_id, tier)


## Turns Escort on or off for the current selection; ignored while it is
## locked. Turning it on turns Endless off, and the other way round.
func set_escort(enabled: bool) -> void:
	_escort = enabled and is_escort_unlocked(_current_mission_id, difficulty_tier)
	_endless = _endless and not _escort
	_two_gates = _two_gates and not _escort
	_end_daily()


func is_escort_selected() -> bool:
	return _escort


## Two Gates opens on a map and difficulty once that difficulty is cleared
## there, the same rule as Endless, Night and Escort.
## Example: is_two_gates_unlocked("the_gap", 1) is true once The Gap is cleared on Normal.
func is_two_gates_unlocked(mission_id: String, tier: int) -> bool:
	return is_endless_unlocked(mission_id, tier)


## Turns Two Gates on or off for the current selection; ignored while it is
## locked. Turning it on turns Endless and Escort off, and the other way round.
func set_two_gates(enabled: bool) -> void:
	_two_gates = enabled and is_two_gates_unlocked(_current_mission_id, difficulty_tier)
	_endless = _endless and not _two_gates
	_escort = _escort and not _two_gates
	_end_daily()


func is_two_gates_selected() -> bool:
	return _two_gates


## Most waves survived in Endless on this map and difficulty, 0 if never played.
func get_endless_best(mission_id: String, tier: int) -> int:
	return (_endless_best.get(mission_id, {}) as Dictionary).get(tier, 0)


## Records an endless run wave by wave, so leaving early still counts, and pays
## the milestone shards the moment they are reached.
func _on_wave_completed(wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	if state != State.LAUNCHED or not _runtime_modifiers.has(EndlessWaves.MODIFIER_ID):
		return
	var best: int = get_endless_best(_runtime_mission_id, _runtime_difficulty_tier)
	if wave_number <= best:
		return
	if not _endless_best.has(_runtime_mission_id):
		_endless_best[_runtime_mission_id] = {}
	_endless_best[_runtime_mission_id][_runtime_difficulty_tier] = wave_number
	if best > 0 and best == _runtime_endless_best:
		GEventBus.endless_record_broken.emit(_runtime_mission_id, wave_number)
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(_runtime_mission_id)
	if entry == null:
		return
	var shards: int = _endless_tuning.shards_between(best, wave_number, entry.base_wave_count)
	if shards > 0:
		_held_shards += shards
		deliver_held_shards()
		GEventBus.ascension_shards_awarded.emit(shards, false)


func get_held_shards() -> int:
	return _held_shards


## Moves as many held shards into GInventory as fit, without triggering the
## inventory-full rejection. Called on award, on load, and (deferred) whenever
## the bag frees space.
func deliver_held_shards() -> void:
	if _held_shards <= 0:
		return
	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(AscensionRewards.SHARD_ITEM_ID)
	var fits: int = mini(_held_shards, GInventory.stackable_room(definition))
	if fits <= 0:
		return
	_held_shards -= fits
	GEventBus.materials_earned.emit(String(AscensionRewards.SHARD_ITEM_ID), fits, AscensionRewards.SHARD_SOURCE)


func _on_bag_space_maybe_freed(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	if _held_shards > 0:
		deliver_held_shards.call_deferred()


## Highest Ascension rank cleared on any map (0 if none). Tarot cards with
## unlock_ascension_rank read this.
func get_highest_ascension_rank() -> int:
	var best: int = 0
	for mission_id: String in _completion_ledger:
		best = maxi(best, DifficultyRewards.ascension_rank(get_highest_completed_tier(mission_id)))
	return best


# ---------------------------------------------------------------------------
# Campaign unlocks + Ascension (2026-11-03)
# ---------------------------------------------------------------------------
# Maps open in MissionEntry.campaign_order: a map is open once the map just
# before it has any tier cleared (campaign_order <= 1, 0, or no predecessor =
# always open). On an open map, tier N+1 opens once tier N is cleared, up to
# DifficultyRewards.MAX_TIER (tiers 4+ are Ascension ranks).

## True when `mission_id` can be played at all.
## Example: is_mission_unlocked("the_foothills") is true once The Gap is cleared.
func is_mission_unlocked(mission_id: String) -> bool:
	return get_unlock_prerequisite(mission_id).is_empty()


## The mission that must be cleared first, or "" when `mission_id` is open.
func get_unlock_prerequisite(mission_id: String) -> String:
	if not campaign_locks_enabled:
		return ""
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
	if entry == null or entry.campaign_order <= 1:
		return ""
	var entries: Dictionary[String, MissionEntry] = GGameDataRegistry.get_all_mission_entries()
	for other_id: String in entries:
		if entries[other_id].campaign_order == entry.campaign_order - 1:
			return "" if get_highest_completed_tier(other_id) > 0 else other_id
	return ""


## Highest tier cleared on `mission_id`, 0 if never cleared.
func get_highest_completed_tier(mission_id: String) -> int:
	var highest: int = 0
	var by_tier: Dictionary = _completion_ledger.get(mission_id, {})
	for tier: int in by_tier:
		var record: MissionCompletionRecord = by_tier[tier]
		if record.completed and tier > highest:
			highest = tier
	return highest


## Highest tier the player may launch on `mission_id`; 0 when the map is locked.
## Example: The Gap with Normal and Hard cleared -> 3 (Brutal open).
func get_highest_unlocked_tier(mission_id: String) -> int:
	if not campaign_locks_enabled:
		return DifficultyRewards.MAX_TIER
	if not is_mission_unlocked(mission_id):
		return 0
	return mini(get_highest_completed_tier(mission_id) + 1, DifficultyRewards.MAX_TIER)


func is_tier_unlocked(mission_id: String, tier: int) -> bool:
	return tier >= 1 and tier <= get_highest_unlocked_tier(mission_id)


## Selects a mission for configuring (Rule 6). Emits mission_selected
## immediately, transitions to CONFIGURING, and resets difficulty_tier to
## that mission's recommended_difficulty_tier and every run-modifier to its
## 0.0 default — identical behavior whether called from BROWSING (AC-15) or
## directly from CONFIGURING for a different mission_id (AC-16), matching
## Rule 6's undifferentiated handling of the two entry paths. No gameplay
## state (Grid, Wave Manager phase) changes as a result — this only updates
## Mission Select's own local state and emits mission_selected.
func select_mission(mission_id: String) -> void:
	_current_mission_id = mission_id
	_end_daily()
	_endless = false
	_night = false
	_escort = false
	_two_gates = false
	_run_modifiers.clear()
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
	var recommended: int = entry.recommended_difficulty_tier if entry != null else 1
	# Never default onto a tier that is still locked.
	difficulty_tier = clampi(recommended, 1, maxi(1, get_highest_unlocked_tier(mission_id)))
	state = State.CONFIGURING
	GEventBus.mission_selected.emit(mission_id)


## Backs out of CONFIGURING to BROWSING without pressing Launch (AC-17).
## Emits no EventBus event — nothing was locked in, so nothing is cancelled.
func back_out_to_browsing() -> void:
	state = State.BROWSING


## Read-only accessor for the Mission Select screen (added 2026-07-25 — no
## public getter existed before for either field, only the private fields
## themselves).
func get_current_mission_id() -> String:
	return _current_mission_id


## Current stepper value for modifier_id, or 0.0 ("off") if never toggled.
func get_run_modifier_value(modifier_id: StringName) -> float:
	return _run_modifiers.get(modifier_id, 0.0)


## Sets the difficulty tier for the current CONFIGURING selection. Accepts
## any of {1,2,3} with no validation blocking (AC-4). Emits zero EventBus
## events — there is no difficulty_tier_selected event in the frozen contract
## (Rule 3); the only observable signal is mission_launched's own field,
## fired once at confirm time by confirm_launch() (AC-5).
func set_difficulty_tier(tier: int) -> void:
	difficulty_tier = tier
	_endless = _endless and is_endless_unlocked(_current_mission_id, tier)
	_night = _night and is_night_unlocked(_current_mission_id, tier)
	_escort = _escort and is_escort_unlocked(_current_mission_id, tier)
	_two_gates = _two_gates and is_two_gates_unlocked(_current_mission_id, tier)
	_end_daily()


## Toggles a run modifier's stepper position and emits run_modifier_selected
## immediately (Guardrail — live on toggle, never batched to Launch confirm).
## modifier_value is emitted exactly as passed — no clamping against Wave
## Manager's own safe ranges (Rule 9 non-duplication, AC-14). Formula 1/2's
## requested_wave_count/requested_r derivations are conceptual only (Wave
## Manager's own consumption-side computation) — never transmitted as their
## own fields, only the raw modifier_value is sent (AC-11/AC-12). The value
## is also cached locally for confirm_launch()'s payload assembly (Rule 7).
func set_run_modifier(modifier_id: StringName, modifier_value: float) -> void:
	_run_modifiers[modifier_id] = modifier_value
	_end_daily()
	GEventBus.run_modifier_selected.emit(modifier_id, modifier_value)


## Launch validation gate (Rule 8). A defensive guard, not the primary
## prevention mechanism — the UI itself should gray out/hide Launch outside
## CONFIGURING; this exists in case that's somehow bypassed (AC-20). Also
## confirms the selected mission_id still resolves to a real MissionEntry —
## keeps confirm_launch() symmetric with retry_current_mission()'s EC-6
## guard, since a null grid_config would otherwise reach mission_launched.
func can_launch() -> bool:
	if not _restore_completed:
		return false
	if state == State.BROWSING:
		return false
	if difficulty_tier < 1 or difficulty_tier > DifficultyRewards.MAX_TIER:
		return false
	if GGameDataRegistry.get_mission_entry(_current_mission_id) == null:
		return false
	# Campaign gate (2026-11-03): locked maps and tiers cannot launch.
	if not is_tier_unlocked(_current_mission_id, difficulty_tier):
		return false
	return true


## Confirms launch: runs the Launch validation gate (can_launch()) first — if
## it fails, this is a no-op, no state change, no emission (AC-20/AC-21).
## Otherwise assembles mission_launched's modifiers payload from every
## run-modifier currently at a non-0.0 value (Rule 7 — a still-0.0 modifier
## is omitted, not included with a zero value; AC-18/AC-19), emits
## mission_launched, and transitions to LAUNCHED.
##
## Real bug found and fixed 2026-07-25 (while wiring the Mission Select
## screen for real, end-to-end for the first time): this method never
## actually called `Grid.initialize()`, despite Rule 10/this GDD's own
## Interactions table stating Grid initialization happens "at mission_launched
## (initial launch)". `retry_current_mission()` below already does this
## correctly for the retry path; the initial-launch path was silently
## missing it — WaveManager's own `_on_mission_launched()` handler reads
## `Grid.get_spawn_cells()` synchronously, so without this fix it would read
## stale/uninitialized Grid state on every first launch. Now initializes
## Grid BEFORE emitting mission_launched, matching Grid Rule 9's own direct-
## call-exception precedent (ADR-0005 Criterion A).
func confirm_launch() -> void:
	if not can_launch():
		return
	var modifiers: PackedStringArray = PackedStringArray()
	for modifier_id: StringName in _run_modifiers:
		if _run_modifiers[modifier_id] != 0.0:
			modifiers.append(modifier_id)
	if _endless:
		modifiers.append(EndlessWaves.MODIFIER_ID)
	if _night:
		modifiers.append(NightLights.MODIFIER_ID)
	if _escort:
		modifiers.append(EscortCaravan.MODIFIER_ID)
	if _two_gates:
		modifiers.append(TwoGates.MODIFIER_ID)
	for rule: StringName in get_run_rules():
		modifiers.append(rule)
	state = State.LAUNCHED
	# MissionRuntimeState (Rule 10) — cache the exact GridConfig instance
	# reference, never duplicated, so retry_current_mission() can later
	# re-deliver the identical object to Grid.
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(_current_mission_id)
	_runtime_mission_id = _current_mission_id
	# Player-requested 2026-08-15: every launch generates a fresh procedural
	# map (MapGenerator) instead of reusing the mission's static, hand-
	# authored grid_config.cells layout. entry.grid_config still supplies
	# cols/rows/cell_size (content-authored per mission) -- only the cell
	# layout itself is now generated, never read from the .tres. retry_
	# current_mission() below intentionally reuses this same generated
	# instance rather than regenerating, so a retry keeps the map you were
	# just playing.
	# A brand-new layout every launch (retry reuses this one), shaped per map.
	# Daily Challenge: the date seeds the layout, so every attempt that day
	# plays the same board. Normal runs stay fresh per launch.
	_runtime_daily_date = _daily_date
	var map_rng: RandomNumberGenerator = DailyChallenge.rng_for(_daily_date) if not _daily_date.is_empty() else null
	# Two gates: one entrance and no lane switch, the lane splits to the gates instead.
	_runtime_grid_config = MapGenerator.generate(entry.grid_config.cols, entry.grid_config.rows, entry.grid_config.cell_size,
			map_rng, 1 if _two_gates else entry.spawn_count, entry.path_winding, entry.terrain_profile,
			entry.lane_fork and not _two_gates, _two_gates) if entry != null else null
	_runtime_difficulty_tier = difficulty_tier
	_runtime_modifiers = modifiers
	_runtime_endless_best = get_endless_best(_runtime_mission_id, _runtime_difficulty_tier)
	_runtime_launch_timestamp = Time.get_unix_time_from_system()
	_reset_leaks()
	if _runtime_grid_config != null:
		GGrid.initialize(_runtime_grid_config)
	GEventBus.mission_launched.emit(_current_mission_id, modifiers, difficulty_tier)


## Re-emits mission_launched with the cached MissionRuntimeState values —
## called by Mission HUD as a direct Autoload call (ADR-0020 Criterion B),
## never via EventBus. Re-delivers the exact _runtime_grid_config instance
## to Grid (ADR-0005 Criterion A direct write call) — never a re-fetched
## equivalent (AC-23). Refreshes _runtime_launch_timestamp so the retried
## attempt's completion-time clock restarts, not cumulative with the failed
## attempt (AC-26). EC-6: if MissionRuntimeState is absent (empty mission_id
## or null grid_config), logs an error and takes no action — never falls
## back to fetching a fresh GridConfig from the catalogue (AC-25).
func retry_current_mission() -> void:
	if _runtime_mission_id.is_empty() or _runtime_grid_config == null:
		push_error("MissionSelect.retry_current_mission() called with no armed MissionRuntimeState.")
		return
	_runtime_launch_timestamp = Time.get_unix_time_from_system()
	_reset_leaks()
	_runtime_endless_best = get_endless_best(_runtime_mission_id, _runtime_difficulty_tier)
	GGrid.initialize(_runtime_grid_config)
	state = State.LAUNCHED
	GEventBus.mission_launched.emit(_runtime_mission_id, _runtime_modifiers, _runtime_difficulty_tier)


## Returns the completion record for mission_id/tier, or a fresh default
## record if none exists yet (EC-1 — absence == {completed:false,
## best_time_seconds:-1.0}, per Dictionary.get()-with-default, never by
## presence-testing alone).
func get_completion_record(mission_id: String, tier: int) -> MissionCompletionRecord:
	var by_tier: Dictionary = _completion_ledger.get(mission_id, {})
	return by_tier.get(tier, MissionCompletionRecord.new())


## Records a mission completion for mission_id/tier (Formula 3). Tiers are
## tracked independently (AC-6) — completing tier 1 never touches tier 2/3's
## records for the same mission_id. best_time_seconds is monotonically
## non-increasing: a slower or first-ever attempt only ever improves or
## initializes the record, never regresses it (AC-7/AC-8). The best star rating
## is kept the same way, on its own: the fastest win need not be the cleanest.
func record_completion(mission_id: String, tier: int, completion_time_seconds: float, stars: int = 0) -> void:
	if not _completion_ledger.has(mission_id):
		_completion_ledger[mission_id] = {}
	var by_tier: Dictionary = _completion_ledger[mission_id]
	var record: MissionCompletionRecord = by_tier.get(tier, null)
	if record == null:
		record = MissionCompletionRecord.new()
		by_tier[tier] = record
	record.completed = true
	record.best_stars = maxi(record.best_stars, stars)
	# Formula 3: keep the existing time only if a real prior record exists
	# (best_time_seconds >= 0.0, i.e. not the -1.0 sentinel) AND it is
	# already faster-or-equal; otherwise adopt the new attempt's time.
	if record.best_time_seconds < 0.0 or completion_time_seconds < record.best_time_seconds:
		record.best_time_seconds = completion_time_seconds


## Save-file key this system's payload is stored under.
func get_save_key() -> String:
	return "mission_select"


## MissionRuntimeState is intentionally excluded (Rule 10 — "never persisted
## to save"). Only _completion_ledger is saved.
func get_save_data() -> Dictionary:
	var ledger_data: Dictionary = {}
	for mission_id: String in _completion_ledger:
		var by_tier: Dictionary = _completion_ledger[mission_id]
		var tier_data: Dictionary = {}
		for tier: int in by_tier:
			var record: MissionCompletionRecord = by_tier[tier]
			tier_data[str(tier)] = {
				"completed": record.completed,
				"best_time_seconds": record.best_time_seconds,
				"best_stars": record.best_stars,
				"won_modes": record.won_modes.duplicate(),
			}
		ledger_data[mission_id] = tier_data
	var endless_data: Dictionary = {}
	for mission_id: String in _endless_best:
		var tier_waves: Dictionary = {}
		for tier: int in _endless_best[mission_id]:
			tier_waves[str(tier)] = _endless_best[mission_id][tier]
		endless_data[mission_id] = tier_waves
	return {"completion_ledger": ledger_data, "endless_best": endless_data, "held_shards": _held_shards,
			"objectives_met": _objectives_met.duplicate(),
			"daily": {"last_cleared": _daily_last_cleared, "streak": _daily_streak}}


## Parses one raw {"completed": bool, "best_time_seconds": float} leaf into a
## MissionCompletionRecord, or returns null on any shape/type mismatch —
## leaf values are real type-guarded (`is bool`/`is float or is int`), not
## lenient `as` coercions, so malformed save data is rejected rather than
## silently coerced into a wrong-but-accepted value.
func _parse_completion_record(record_raw: Variant) -> MissionCompletionRecord:
	if not (record_raw is Dictionary):
		return null
	var record_dict: Dictionary = record_raw as Dictionary
	if not (record_dict.has("completed") and record_dict.has("best_time_seconds")):
		return null
	var completed_raw: Variant = record_dict["completed"]
	var best_time_raw: Variant = record_dict["best_time_seconds"]
	if not (completed_raw is bool):
		return null
	if not (best_time_raw is float or best_time_raw is int):
		return null
	var record: MissionCompletionRecord = MissionCompletionRecord.new()
	record.completed = completed_raw as bool
	record.best_time_seconds = float(best_time_raw)
	# Optional (added 2026-12-26): older saves have no ratings.
	var stars_raw: Variant = record_dict.get("best_stars", 0)
	record.best_stars = clampi(int(stars_raw), 0, MissionRating.MAX_STARS) if (stars_raw is int or stars_raw is float) else 0
	# Optional (added 2027-01-02).
	var modes_raw: Variant = record_dict.get("won_modes", [])
	if modes_raw is Array:
		for mode: StringName in MissionCompletionRecord.MODES:
			if (modes_raw as Array).any(func(raw: Variant) -> bool: return (raw is String or raw is StringName) and StringName(raw) == mode):
				record.won_modes.append(mode)
	return record


## Returns false (not void!) on any malformed/missing data so SavePersistence
## falls back to reset_to_defaults(), matching every other SaveRestorer in
## this project. EC-5: an entry keyed by a mission_id that no longer resolves
## via GameDataRegistry.get_mission_entry() is retained unconditionally
## (never discarded — supports the mission being re-added later), with the
## exact specified warning logged once per orphan. Never blocks or fails the
## load — orphans are a push_warning, not a validation rejection.
func restore_save_data(data: Dictionary) -> bool:
	if not data.has("completion_ledger"):
		return false
	var ledger_raw: Variant = data["completion_ledger"]
	if not (ledger_raw is Dictionary):
		return false

	var restored_ledger: Dictionary[String, Dictionary] = {}
	for mission_id: Variant in (ledger_raw as Dictionary):
		if not (mission_id is String):
			return false
		var tier_raw: Variant = (ledger_raw as Dictionary)[mission_id]
		if not (tier_raw is Dictionary):
			return false
		var by_tier: Dictionary = {}
		for tier_key: Variant in (tier_raw as Dictionary):
			if not (tier_key is String) or not (tier_key as String).is_valid_int():
				return false
			var record: MissionCompletionRecord = _parse_completion_record((tier_raw as Dictionary)[tier_key])
			if record == null:
				return false
			by_tier[int(tier_key as String)] = record
		restored_ledger[mission_id as String] = by_tier

		if GGameDataRegistry.get_mission_entry(mission_id as String) == null:
			push_warning("Orphaned completion record for unknown mission_id '%s' — retained, not discarded." % mission_id)

	_completion_ledger = restored_ledger
	# Optional (added 2026-11-03): older saves have no held shards.
	var held_raw: Variant = data.get("held_shards", 0)
	_held_shards = maxi(0, int(held_raw)) if (held_raw is int or held_raw is float) else 0
	# Optional (added 2026-11-04): older saves have no daily record.
	var daily_raw: Variant = data.get("daily", {})
	_daily_last_cleared = ""
	_daily_streak = 0
	if daily_raw is Dictionary:
		var last_raw: Variant = (daily_raw as Dictionary).get("last_cleared", "")
		var streak_raw: Variant = (daily_raw as Dictionary).get("streak", 0)
		_daily_last_cleared = last_raw as String if last_raw is String else ""
		_daily_streak = maxi(0, int(streak_raw)) if (streak_raw is int or streak_raw is float) else 0
	_restore_endless_best(data.get("endless_best", {}))
	# Optional (added 2026-12-26): older saves have met no objectives.
	_objectives_met.clear()
	var met_raw: Variant = data.get("objectives_met", {})
	if met_raw is Dictionary:
		for mission_id: Variant in met_raw:
			if mission_id is String and met_raw[mission_id] is int and met_raw[mission_id] > 0:
				_objectives_met[mission_id as String] = met_raw[mission_id]
	return true


## Optional (added 2026-12-24): older saves have no endless records. Entries
## that make no sense are skipped, never a reason to reject the save.
func _restore_endless_best(raw: Variant) -> void:
	_endless_best.clear()
	if not (raw is Dictionary):
		return
	for mission_id: Variant in raw:
		if not (mission_id is String and raw[mission_id] is Dictionary):
			continue
		var by_tier: Dictionary = {}
		for tier: Variant in raw[mission_id]:
			var waves: Variant = raw[mission_id][tier]
			if tier is String and (tier as String).is_valid_int() and waves is int and waves > 0:
				by_tier[int(tier as String)] = waves
		if not by_tier.is_empty():
			_endless_best[mission_id as String] = by_tier


## Clears ALL state to its starting (brand-new-save) state. Never called by
## mission end — only by SavePersistence when no save data exists yet, or
## when restore_save_data() rejects malformed data.
##
## Real bug found and fixed 2026-07-25 (while wiring the Mission Select
## screen for real — its own test suite's first run surfaced this via
## cross-test leakage within a single file): this method previously only
## cleared `_completion_ledger`, leaving `state`/`_current_mission_id`/
## `difficulty_tier`/`_run_modifiers`/every `_runtime_*` field untouched —
## silently violating the same "reset clears ALL state" contract every other
## SaveRestorer in this project already correctly implements (e.g.
## menagerie.gd's own reset_to_defaults()). `_runtime_*` fields are cleared
## too even though they're never persisted (Rule 10) — a brand-new save has
## no armed retry state, matching a fresh boot's own natural default.
func reset_to_defaults() -> void:
	_completion_ledger.clear()
	_endless = false
	_night = false
	_escort = false
	_two_gates = false
	_endless_best.clear()
	_objectives_met.clear()
	_runtime_endless_best = 0
	_reset_leaks()
	_last_stars = 0
	_held_shards = 0
	_end_daily()
	_runtime_daily_date = ""
	_daily_last_cleared = ""
	_daily_streak = 0
	state = State.BROWSING
	_current_mission_id = ""
	difficulty_tier = 1
	_run_modifiers.clear()
	_runtime_mission_id = ""
	_runtime_grid_config = null
	_runtime_difficulty_tier = 0
	_runtime_modifiers = PackedStringArray()
	_runtime_launch_timestamp = 0.0
