## Boss loot chest (2026-12-23): ResourceEconomy gathers a boss kill's drops
## into one boss_chest_dropped (never empty), and BossLootChest shows them
## landing, bursting open and flying to the hero. Stepped by hand (_process).
extends GdUnitTestSuite

const STEP: float = 1.0 / 60.0
const TABLE_ID: StringName = &"boss_chest_test_table"

var _spy: EventBusSpy
var _re: ResourceEconomy
var _chests: Array[Dictionary] = []


func before_test() -> void:
	_chests.clear()
	_spy = EventBusSpy.new()
	for sig: Signal in [GEventBus.loot_dropped, GEventBus.materials_earned,
			GEventBus.boss_chest_landed, GEventBus.boss_chest_opened]:
		_spy.watch(sig)
	GEventBus.boss_chest_dropped.connect(_record_chest)


func after_test() -> void:
	GEventBus.boss_chest_dropped.disconnect(_record_chest)
	_spy.disconnect_all()
	GGameDataRegistry._drop_tables.erase(TABLE_ID)
	if is_instance_valid(_re):
		_re.free()
	_re = null


func _record_chest(_position: Vector2, contents: Dictionary[StringName, int]) -> void:
	_chests.append(contents)


## A table of two entries, 2 goblin_hide and 1 warlord_emblem.
func _add_economy(drop_rate: float) -> void:
	var table := DropTableResource.new()
	table.drop_table_id = TABLE_ID
	table.base_drop_rate = drop_rate
	var hide := DropEntry.new()
	hide.material_id = &"goblin_hide"
	hide.base_quantity = 2
	var emblem := DropEntry.new()
	emblem.material_id = &"warlord_emblem"
	emblem.base_quantity = 1
	table.entries = [hide, emblem]
	GGameDataRegistry._drop_tables[TABLE_ID] = table
	_re = ResourceEconomy.new()
	add_child(_re)


func _kill(tier: int, source: String = "tower") -> void:
	var payload := MonsterDiedEvent.new()
	payload.tier = tier
	payload.drop_table_id = TABLE_ID
	payload.kill_source = source
	GEventBus.monster_died.emit(payload)


func _make_chest() -> BossLootChest:
	var fx: BossLootChest = auto_free(BossLootChest.new())
	add_child(fx)
	var contents: Dictionary[StringName, int] = {&"goblin_hide": 2, &"warlord_emblem": 1}
	fx.setup(contents, func() -> Vector2: return Vector2(300.0, 100.0))
	return fx


func _run(fx: BossLootChest, seconds: float) -> void:
	for i: int in int(seconds / STEP):
		if fx.is_queued_for_deletion():
			return
		fx._process(STEP)


func _bursts() -> Array[Node]:
	return get_children().filter(func(n: Node) -> bool:
		return n is LootBurst and not n.is_queued_for_deletion())


func test_boss_kill_puts_every_drop_in_one_chest() -> void:
	_add_economy(1.0)
	_kill(2)
	assert_int(_chests.size()).is_equal(1)
	assert_int(_chests[0].size()).is_equal(2)
	assert_int(_chests[0][&"goblin_hide"]).is_greater_equal(2)
	assert_int(_spy.count("loot_dropped")).is_equal(0)
	assert_int(_spy.count("materials_earned")).is_equal(2)


func test_boss_chest_is_never_empty() -> void:
	_add_economy(0.0)
	for i: int in 20:
		_kill(2)
	assert_int(_chests.size()).is_equal(20)
	for contents: Dictionary in _chests:
		assert_array(contents.keys()).is_equal([&"goblin_hide"])


func test_other_kills_and_wave_end_clears_give_no_chest() -> void:
	_add_economy(1.0)
	_kill(1)
	_kill(2, "wave_end")
	assert_int(_chests.size()).is_equal(0)
	assert_int(_spy.count("loot_dropped")).is_equal(2)


func test_chest_lands_then_bursts_one_fountain_per_material() -> void:
	var fx: BossLootChest = _make_chest()
	_run(fx, BossLootChest.LAND_AT + 0.1)
	assert_bool(fx.has_landed()).is_true()
	assert_bool(fx.is_open()).is_false()
	assert_int(_bursts().size()).is_equal(0)
	_run(fx, BossLootChest.OPEN_AT - BossLootChest.LAND_AT)
	assert_bool(fx.is_open()).is_true()
	assert_int(_bursts().size()).is_equal(2)
	assert_int((_bursts()[0] as LootBurst).gem_count()).is_equal(BossLootChest.MIN_GEMS)
	assert_int(_spy.count("boss_chest_landed")).is_equal(1)
	assert_int(_spy.count("boss_chest_opened")).is_equal(1)
	for burst: Node in _bursts():
		burst.free()


func test_seconds_left_counts_down_and_the_chest_frees_itself() -> void:
	assert_float(BossLootChest.seconds_left(get_tree())).is_equal(0.0)
	var fx: BossLootChest = _make_chest()
	assert_float(BossLootChest.seconds_left(get_tree())).is_equal_approx(BossLootChest.PANEL_FREE_AT, 0.01)
	_run(fx, 1.0)
	assert_float(BossLootChest.seconds_left(get_tree())).is_equal_approx(BossLootChest.PANEL_FREE_AT - 1.0, 0.05)
	_run(fx, BossLootChest.GONE_AT)
	assert_bool(fx.is_queued_for_deletion()).is_true()
	assert_float(BossLootChest.seconds_left(get_tree())).is_equal(0.0)
	for burst: Node in _bursts():
		burst.free()


func test_model_has_a_lid_that_can_open() -> void:
	var model: Node3D = auto_free((load(BossLootChest.MODEL_PATH) as PackedScene).instantiate())
	assert_object(model.find_child("Lid", true, false)).is_not_null()
