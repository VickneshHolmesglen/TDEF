extends GdUnitTestSuite
## Night missions (design/quick-specs/night-missions-2026-12-25.md): what gives
## light, who stands in the dark, that towers can't target them, and the
## Mission Select option.

const HERO_AT: Vector2 = Vector2(1000.0, 1000.0)
const FAR: Vector2 = Vector2(4000.0, 4000.0)
const NIGHT: PackedStringArray = ["night"]
const DAY: PackedStringArray = []

var _night: NightLights
var _manager: MonsterManager
var _towers: TowerSystem
var _hero_at: Vector2 = Vector2.INF


func before_test() -> void:
	_hero_at = Vector2.INF
	_manager = auto_free(MonsterManager.new())
	_towers = auto_free(TowerSystem.new())
	_night = auto_free(NightLights.new())
	_night.numbers = load(NightLights.NUMBERS_PATH)
	_night.monster_manager = _manager
	_night.tower_system = _towers
	_night.hero_position_source = func() -> Vector2: return _hero_at
	_night._on_mission_launched("the_gap", NIGHT, 1)


func _monster(id: int, at: Vector2, tier: int = 0) -> MonsterEntity:
	var entity: MonsterEntity = auto_free(MonsterEntity.new())
	entity.entity_id = id
	entity.resource = MonsterResource.new()
	entity.resource.tier = tier
	entity.lifecycle_state = MonsterEntity.State.ACTIVE
	entity.position = at
	add_child(entity)
	_manager.active_monsters.append(entity)
	return entity


func _tower(id: int, at: Vector2, projectile_type: String = "HOMING", detection: int = 0) -> TowerMissionState:
	var state := TowerMissionState.new()
	state.tower_id = id
	state.world_position = at
	state.weapon = WeaponComponent.new()
	state.weapon.projectile_type = projectile_type
	state.focus = FocusComponent.new()
	state.focus.detection_radius_cells = detection
	_towers.placed_towers[id] = state
	return state


func test_night_monster_far_from_every_light_is_in_the_dark() -> void:
	_monster(1, FAR)
	_night.refresh()
	assert_bool(_night.is_in_dark(1)).is_true()


func test_night_by_day_nobody_is_in_the_dark() -> void:
	_monster(1, FAR)
	_night._on_mission_launched("the_gap", DAY, 1)
	assert_bool(_night.is_in_dark(1)).is_false()
	assert_bool(_night.is_dark_at(FAR)).is_false()


func test_night_hero_lantern_lights_its_circle_and_goes_out_with_him() -> void:
	var radius: float = WorldRange.radius_px(_night.numbers.hero_cells)
	_hero_at = HERO_AT
	_monster(1, HERO_AT + Vector2(radius - 2.0, 0.0))
	_monster(2, HERO_AT + Vector2(radius + 2.0, 0.0))
	_night.refresh()
	assert_bool(_night.is_in_dark(1)).is_false()
	assert_bool(_night.is_in_dark(2)).is_true()
	_hero_at = Vector2.INF
	_night.refresh()
	assert_bool(_night.is_in_dark(1)).is_true()


func test_night_support_and_detection_towers_shine_further() -> void:
	var plain: TowerMissionState = _tower(1, HERO_AT)
	var support: TowerMissionState = _tower(2, HERO_AT, "AURA")
	var detector: TowerMissionState = _tower(3, HERO_AT, "HOMING", 3)
	assert_float(_night.tower_light_cells(plain.weapon, plain.focus)).is_equal(_night.numbers.tower_cells)
	assert_float(_night.tower_light_cells(support.weapon, support.focus)).is_equal(_night.numbers.support_cells)
	assert_float(_night.tower_light_cells(detector.weapon, detector.focus)).is_equal(3.0)
	assert_float(_night.numbers.support_cells).is_greater(_night.numbers.tower_cells)


func test_night_jammed_tower_goes_dark() -> void:
	var state: TowerMissionState = _tower(1, HERO_AT)
	_monster(1, HERO_AT + Vector2(64.0, 0.0))
	_night.refresh()
	assert_bool(_night.is_in_dark(1)).is_false()
	state.sabotaged_remaining = 2.0
	_night.refresh()
	assert_bool(_night.is_in_dark(1)).is_true()


func test_night_burning_monster_lights_itself_and_its_neighbour() -> void:
	var burning: MonsterEntity = _monster(1, FAR)
	_monster(2, FAR + Vector2(64.0, 0.0))
	_monster(3, FAR + Vector2(400.0, 0.0))
	var burn := ActiveStatusEffect.new()
	burn.effect_type = "burn"
	burning.active_status_effects.append(burn)
	_night.refresh()
	assert_bool(_night.is_in_dark(1)).is_false()
	assert_bool(_night.is_in_dark(2)).is_false()
	assert_bool(_night.is_in_dark(3)).is_true()


func test_night_boss_is_always_visible() -> void:
	_monster(1, FAR, 2)
	_night.refresh()
	assert_bool(_night.is_in_dark(1)).is_false()


func test_night_towers_cannot_target_what_stands_in_the_dark() -> void:
	var state: TowerMissionState = _tower(1, HERO_AT)
	_monster(1, FAR)
	_monster(2, HERO_AT + Vector2(64.0, 0.0))
	_night.refresh()
	assert_bool(_towers.can_target(state, {}, 1)).is_true()  # no source: daylight
	_towers.monster_in_dark_source = _night.is_in_dark
	assert_bool(_towers.can_target(state, {}, 1)).is_false()
	assert_bool(_towers.can_target(state, {}, 2)).is_true()


func test_night_reward_only_with_the_modifier() -> void:
	assert_float(NightLights.reward_mult_for(DAY)).is_equal(1.0)
	assert_float(NightLights.reward_mult_for(NIGHT)).is_equal(_night.numbers.reward_mult)
	assert_float(_night.numbers.reward_mult).is_greater(1.0)


func test_night_option_opens_with_a_clear_and_resets_with_the_selection() -> void:
	var ms: MissionSelect = auto_free(MissionSelect.new())
	ms.campaign_locks_enabled = true
	ms._restore_completed = true
	ms.select_mission("the_gap")
	ms.set_difficulty_tier(1)
	ms.set_night(true)
	assert_bool(ms.is_night_selected()).is_false()
	ms.record_completion("the_gap", 1, 100.0)
	ms.set_night(true)
	assert_bool(ms.is_night_selected()).is_true()
	ms.set_difficulty_tier(2)  # not cleared yet
	assert_bool(ms.is_night_selected()).is_false()
	ms.set_difficulty_tier(1)
	ms.set_night(true)
	ms.select_mission("the_gap")
	assert_bool(ms.is_night_selected()).is_false()


func test_night_launch_sends_the_modifier() -> void:
	var ms: MissionSelect = auto_free(MissionSelect.new())
	ms._restore_completed = true
	ms.campaign_locks_enabled = false
	ms.select_mission("the_gap")
	ms.set_difficulty_tier(1)
	ms.set_night(true)
	var sent: Array[PackedStringArray] = []
	var listen: Callable = func(_id: String, modifiers: PackedStringArray, _tier: int) -> void: sent.append(modifiers)
	GEventBus.mission_launched.connect(listen)
	ms.confirm_launch()
	GEventBus.mission_launched.disconnect(listen)
	assert_int(sent.size()).is_equal(1)
	assert_bool(sent[0].has("night")).is_true()
