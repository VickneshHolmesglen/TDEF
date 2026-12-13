## Loot burst (2026-12-10): ResourceEconomy announces each kill drop with
## GEventBus.loot_dropped, and LootBurst shows it bursting out, bouncing and
## flying to the hero, emitting loot_picked_up (the chime) on arrival.
## LootBurst is stepped by hand (_process) so no real-time waits are needed.
extends GdUnitTestSuite

const STEP: float = 1.0 / 60.0

var _re: ResourceEconomy
var _spy: EventBusSpy
var _table_id: StringName = &"loot_burst_test_table"


func before_test() -> void:
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.loot_dropped)
	_spy.watch(GEventBus.loot_picked_up)
	_spy.watch(GEventBus.materials_earned)


func after_test() -> void:
	_spy.disconnect_all()
	_spy = null
	GGameDataRegistry._drop_tables.erase(_table_id)
	if _re != null and is_instance_valid(_re):
		remove_child(_re)
		_re.free()
	_re = null


func _make_burst(target: Vector2, quantity: int = 3) -> LootBurst:
	var fx: LootBurst = auto_free(LootBurst.new())
	add_child(fx)
	fx.global_position = Vector2(100.0, 100.0)
	fx.setup(&"goblin_hide", quantity, func() -> Vector2: return target, 12345)
	return fx


func _run(fx: LootBurst, seconds: float) -> void:
	var frames: int = int(seconds / STEP)
	for i: int in frames:
		if fx.is_queued_for_deletion():
			return
		fx._process(STEP)


func test_resource_economy_announces_each_drop_with_its_position() -> void:
	_re = ResourceEconomy.new()
	add_child(_re)
	var table := DropTableResource.new()
	table.drop_table_id = _table_id
	table.base_drop_rate = 1.0
	table.guaranteed_min_quantity = 1
	var entry := DropEntry.new()
	entry.material_id = &"goblin_hide"
	entry.base_quantity = 2
	table.entries = [entry]
	GGameDataRegistry._drop_tables[_table_id] = table
	var seen: Array = []
	var record := func(pos: Vector2, material_id: StringName, quantity: int) -> void:
		seen.append([pos, material_id, quantity])
	GEventBus.loot_dropped.connect(record)
	var payload := MonsterDiedEvent.new()
	payload.entity_id = 1
	payload.monster_id = &"goblin_runner"
	payload.drop_table_id = _table_id
	payload.kill_source = "tower"
	payload.wave_reward_scalar = 1.0
	payload.world_position = Vector2(320.0, 180.0)
	GEventBus.monster_died.emit(payload)
	GEventBus.loot_dropped.disconnect(record)
	assert_int(_spy.count("materials_earned")).is_greater_equal(1)
	var hide: Array = seen.filter(func(e: Array) -> bool: return e[1] == &"goblin_hide")
	assert_int(hide.size()).is_equal(1)
	assert_vector(hide[0][0]).is_equal(Vector2(320.0, 180.0))
	assert_int(hide[0][2]).is_greater_equal(1)


func test_wave_end_clears_drop_nothing() -> void:
	_re = ResourceEconomy.new()
	add_child(_re)
	var payload := MonsterDiedEvent.new()
	payload.drop_table_id = _table_id
	payload.kill_source = ResourceEconomy.KILL_SOURCE_WAVE_END
	payload.menagerie_attraction_drop_chance = 1.0
	GEventBus.monster_died.emit(payload)
	assert_int(_spy.count("loot_dropped")).is_equal(0)


func test_gem_count_caps_per_drop_and_under_load() -> void:
	assert_int(LootBurst.gem_count_for(1, 0)).is_equal(1)
	assert_int(LootBurst.gem_count_for(2, 0)).is_equal(2)
	assert_int(LootBurst.gem_count_for(9, 0)).is_equal(LootBurst.MAX_GEMS)
	assert_int(LootBurst.gem_count_for(0, 0)).is_equal(1)
	assert_int(LootBurst.gem_count_for(9, LootBurst.LIVE_GEM_SOFT_CAP)).is_equal(1)


func test_lure_and_unknown_material_colours() -> void:
	assert_object(LootBurst.color_for(&"menagerie_lure")).is_equal(LootBurst.LURE_COLOR)
	assert_object(LootBurst.color_for(&"no_such_material_xyz")).is_equal(LootBurst.RARITY_COLORS[""])


func test_gems_arc_up_bounce_and_land_away_from_the_corpse() -> void:
	var fx := _make_burst(Vector2.INF)
	var peak: float = 0.0
	for i: int in 30:
		fx._process(STEP)
		for gem: Dictionary in fx._gems:
			peak = maxf(peak, float(gem[&"z"]))
	assert_float(peak).is_greater(20.0)
	var bounced: bool = false
	for gem: Dictionary in fx._gems:
		if int(gem[&"bounces"]) >= 1:
			bounced = true
			assert_float((gem[&"ground"] as Vector2).length()).is_greater(5.0)
	assert_bool(bounced).is_true()


func test_every_gem_flies_to_the_hero_and_chimes_once() -> void:
	var base_live: int = LootBurst.live_gem_count()
	var fx := _make_burst(Vector2(400.0, 300.0), 3)
	assert_int(fx.gem_count()).is_equal(3)
	assert_int(LootBurst.live_gem_count()).is_equal(base_live + 3)
	_run(fx, 4.0)
	assert_int(_spy.count("loot_picked_up")).is_equal(3)
	assert_int(fx.gem_count()).is_equal(0)
	assert_bool(fx.is_queued_for_deletion()).is_true()
	assert_int(LootBurst.live_gem_count()).is_equal(base_live)


func test_gems_fade_without_a_chime_when_the_hero_is_down() -> void:
	var base_live: int = LootBurst.live_gem_count()
	var fx := _make_burst(Vector2.INF, 2)
	_run(fx, 3.0)
	assert_int(_spy.count("loot_picked_up")).is_equal(0)
	assert_bool(fx.is_queued_for_deletion()).is_true()
	assert_int(LootBurst.live_gem_count()).is_equal(base_live)


func test_freeing_mid_flight_releases_the_live_count() -> void:
	var base_live: int = LootBurst.live_gem_count()
	var fx := LootBurst.new()
	add_child(fx)
	fx.setup(&"goblin_hide", 3, func() -> Vector2: return Vector2(500.0, 0.0), 7)
	fx._process(STEP)
	remove_child(fx)
	fx.free()
	assert_int(LootBurst.live_gem_count()).is_equal(base_live)
