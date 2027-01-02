## Achievements (design/quick-specs/achievements-2026-12-26.md): what each total
## counts, winning medals, paying them once, older saves, and saving.
extends GdUnitTestSuite

var _select: MissionSelect
var _gold: SanctuaryGold
var _book: Encyclopedia
var _keep: DefenseBuilding
var _achv: Achievements
var _won: Array[String] = []


## Not in the tree: nodes stay off the real save system and event bus.
func before_test() -> void:
	_select = auto_free(MissionSelect.new())
	_gold = auto_free(SanctuaryGold.new())
	_book = auto_free(Encyclopedia.new())
	_keep = auto_free(DefenseBuilding.new())
	_achv = _make()
	_won.clear()
	GEventBus.achievement_medal_won.connect(_on_won)


func after_test() -> void:
	GEventBus.achievement_medal_won.disconnect(_on_won)


func _on_won(id: StringName, medal: int) -> void:
	_won.append("%s %d" % [id, medal])


func _make() -> Achievements:
	var achv: Achievements = auto_free(Achievements.new())
	achv.mission_select = _select
	achv.sanctuary_gold = _gold
	achv.encyclopedia = _book
	achv.defense_building = _keep
	return achv


func _find(id: StringName) -> AchievementResource:
	return _achv.get_catalog().find(id)


func _death(source: String, tier: int = 0) -> MonsterDiedEvent:
	var event := MonsterDiedEvent.new()
	event.monster_id = &"goblin_runner"
	event.kill_source = source
	event.tier = tier
	return event


func test_achievements_catalog_is_valid_and_every_text_exists() -> void:
	var catalog: AchievementCatalog = _achv.get_catalog()
	var seen: Dictionary[StringName, bool] = {}
	assert_int(catalog.medal_gold.size()).is_equal(Achievements.MEDAL_COUNT)
	for achievement: AchievementResource in catalog.achievements:
		assert_array(Array(achievement.validate())).is_empty()
		assert_bool(seen.has(achievement.achievement_id)).is_false()
		seen[achievement.achievement_id] = true
		assert_bool(Achievements.STATS.has(achievement.counts)).override_failure_message("unknown stat %s" % achievement.counts).is_true()
		assert_str(achievement.title()).is_not_empty().not_contains("ACHV_")
		for medals: int in Achievements.MEDAL_COUNT + 1:
			assert_str(achievement.task(medals)).not_contains("ACHV_").not_contains("%") \
				.contains(str(achievement.targets[mini(medals, 2)]))
	for category: int in AchievementResource.Category.values():
		assert_int(catalog.in_category(category).size()).is_between(1, 8)  # what a tab of the Hall holds


func test_achievements_marks_fit_what_the_game_holds() -> void:
	var maps: int = GGameDataRegistry.get_all_mission_entries().size()
	for id: StringName in [&"pathfinder", &"hard_road", &"nightmare_walker"]:
		assert_int(_find(id).targets[2]).is_equal(maps)
	assert_int(_find(&"stargazer").targets[2]).is_less_equal(maps * 9)
	assert_int(_find(&"creature_keeper").targets[2]).is_equal(GGameDataRegistry.get_all_species().size())
	assert_int(_find(&"master_builder").targets[2]) \
		.is_equal(GGameDataRegistry.get_all_tech_nodes().size() + GGameDataRegistry.get_all_structures().size())
	assert_int(_find(&"seasoned").targets[2]).is_equal(Hero.LEVEL_CAP)
	assert_int(_find(&"curious_mind").targets[2]).is_less_equal(
			GGameDataRegistry.get_all_recipes().size() + GGameDataRegistry.get_all_species().size()
			+ GGameDataRegistry.get_all_tech_nodes().size() + GGameDataRegistry.get_all_skill_definitions().size())


func test_achievements_kills_count_by_source_and_tier_but_not_the_wave_end_sweep() -> void:
	_achv._on_monster_died(_death("tower"))
	_achv._on_monster_died(_death("hero", 2))
	_achv._on_monster_died(_death("wave_end", 2))
	_achv._on_monsters_died_batch([_death("hero"), _death("trap")] as Array[MonsterDiedEvent])
	assert_int(_achv.get_total(Achievements.KILLS)).is_equal(4)
	assert_int(_achv.get_total(Achievements.HERO_KILLS)).is_equal(2)
	assert_int(_achv.get_total(Achievements.BOSS_KILLS)).is_equal(1)


func test_achievements_other_deeds_count_only_when_earned() -> void:
	_achv._on_tower_ranked_up(1, 2)
	_achv._on_tower_ranked_up(1, 3)
	assert_int(_achv.get_total(Achievements.VETERANS)).is_equal(1)
	_achv._on_hero_bomb_exploded(Vector2.ZERO, 50.0, 2)
	_achv._on_hero_bomb_exploded(Vector2.ZERO, 50.0, 3)
	assert_int(_achv.get_total(Achievements.BIG_BLASTS)).is_equal(1)
	_achv._on_boss_wrath_ended(1, false)
	_achv._on_boss_wrath_ended(1, true)
	assert_int(_achv.get_total(Achievements.WRATHS_BROKEN)).is_equal(1)
	_achv._on_war_totem_ended(Vector2.ZERO, false, 0)  # crumbled with the wave
	_achv._on_war_totem_ended(Vector2.ZERO, true, 0)  # the first of a bound pair
	_achv._on_war_totem_ended(Vector2.ZERO, true, 48)
	assert_int(_achv.get_total(Achievements.TOTEMS_BROKEN)).is_equal(2)
	_achv._on_captive_freed(Vector2.ZERO, &"villager_smith")
	assert_int(_achv.get_total(Achievements.CAPTIVES_FREED)).is_equal(1)
	_achv._on_wave_completed(1, 0, true)
	_achv._on_wave_completed(2, 0, false)
	assert_int(_achv.get_total(Achievements.WAVES)).is_equal(1)
	_achv._on_mission_launched("the_gap", PackedStringArray(["extend_waves"]), 1)
	_achv._on_mission_completion_recorded("the_gap", 1)
	assert_int(_achv.get_total(Achievements.SPECIAL_WINS)).is_equal(0)
	for mode: StringName in Achievements.SPECIAL_MODES:
		_achv._on_mission_launched("the_gap", PackedStringArray([mode]), 1)
		_achv._on_mission_completion_recorded("the_gap", 1)
	assert_int(_achv.get_total(Achievements.SPECIAL_WINS)).is_equal(3)


func test_achievements_dares_count_when_fought_and_when_won() -> void:
	const State := WaveDares.State
	for step: Array in [[&"iron_hides", State.OFFERED], [&"iron_hides", State.TAKEN], [&"iron_hides", State.OFFERED],
			[&"iron_hides", State.TAKEN], [&"iron_hides", State.RUNNING], [&"iron_hides", State.LOST],
			[&"iron_tide", State.TAKEN], [&"iron_tide", State.RUNNING], [&"iron_tide", State.WON],
			[&"wildblood", State.RUNNING], [&"wildblood", State.WON], [&"", State.NONE]]:
		_achv._on_wave_dare_changed(step[0], step[1])
	assert_int(_achv.get_total(Achievements.DARES_FOUGHT)).is_equal(3)
	assert_int(_achv.get_total(Achievements.DARES_WON)).is_equal(2)
	assert_int(_achv.get_total(Achievements.GREAT_DARES_WON)).is_equal(1)


## The deeds counted by a one-line listener are wired on the real autoload.
func test_a_freed_villager_owes_thanks_until_they_gave_them() -> void:
	assert_bool(_achv.owes_thanks(&"villager_farmer")).is_false()
	_achv._on_captive_freed(Vector2.ZERO, &"villager_farmer_b")
	_achv._on_captive_freed(Vector2.ZERO, &"villager_farmer")
	assert_bool(_achv.owes_thanks(&"villager_smith")).is_false()
	var loaded: Achievements = _make()
	loaded.restore_save_data(_achv.get_save_data())
	assert_bool(loaded.owes_thanks(&"villager_farmer")).is_true()
	loaded.note_thanked(&"villager_farmer")  # once, for both times
	assert_bool(loaded.owes_thanks(&"villager_farmer_b")).is_false()
	loaded._on_captive_freed(Vector2.ZERO, &"villager_farmer")
	assert_bool(loaded.owes_thanks(&"villager_farmer")).is_true()


func test_achievements_autoload_hears_the_event_bus() -> void:
	for event: Signal in [GEventBus.captain_slain, GEventBus.elemental_reaction, GEventBus.hero_dodged_blow,
			GEventBus.hero_ultimate_unleashed, GEventBus.hero_xp_progress_changed, GEventBus.bounty_collected,
			GEventBus.component_crafted, GEventBus.hero_equipment_crafted, GEventBus.mission_launched,
			GEventBus.wave_dare_changed, GEventBus.war_totem_ended, GEventBus.captive_freed]:
		var heard: bool = event.get_connections().any(func(link: Dictionary) -> bool:
				return (link["callable"] as Callable).get_object() == GAchievements)
		assert_bool(heard).override_failure_message(String(event.get_name())).is_true()


func test_achievements_medal_is_announced_once_when_its_mark_is_passed() -> void:
	_achv._totals[Achievements.BOSS_KILLS] = 2
	_achv._on_monster_died(_death("tower", 2))
	_achv._on_monster_died(_death("tower", 2))
	assert_array(_won).is_equal(["giant_killer 0"])
	assert_int(_achv.get_medals(_find(&"giant_killer"))).is_equal(1)
	assert_int(_achv.waiting_count()).is_equal(1)
	assert_int(_achv.waiting_count(AchievementResource.Category.HERO)).is_equal(0)


func test_achievements_collect_pays_every_waiting_medal_once() -> void:
	_achv._totals[Achievements.BOSS_KILLS] = 30
	_achv._totals[Achievements.DODGES] = 10
	assert_int(_achv.waiting_gold()).is_equal(15 + 40 + 15)
	assert_int(_achv.collect_all()).is_equal(70)
	assert_int(_gold.get_balance()).is_equal(70)
	assert_int(_achv.collect_all()).is_equal(0)
	assert_int(_gold.get_balance()).is_equal(70)
	assert_int(_achv.medal_count()).is_equal(3)
	_achv._totals[Achievements.BOSS_KILLS] = 100
	assert_int(_achv.waiting_gold()).is_equal(100)


func test_achievements_older_save_finds_its_medals_waiting_without_a_word() -> void:
	for mission_id: String in ["the_gap", "the_foothills", "the_mirefen"]:
		_select.record_completion(mission_id, 1, 60.0, 3)
	_select.record_completion("the_gap", 2, 60.0, 2)
	_achv._read_standing(false)
	assert_int(_achv.get_total(Achievements.MAPS)).is_equal(3)
	assert_int(_achv.get_total(Achievements.HARD_MAPS)).is_equal(1)
	assert_int(_achv.get_total(Achievements.STARS)).is_equal(11)
	assert_int(_achv.waiting_count(AchievementResource.Category.CAMPAIGN)).is_equal(3)
	assert_array(_won).is_empty()


func test_achievements_best_value_is_kept() -> void:
	_achv._raise(Achievements.HERO_LEVEL, 26)
	_achv._raise(Achievements.HERO_LEVEL, 1)
	assert_int(_achv.get_total(Achievements.HERO_LEVEL)).is_equal(26)
	assert_array(_won).is_equal(["seasoned 0", "seasoned 1"])


func test_achievements_save_round_trips_and_malformed_data_is_refused() -> void:
	_achv._totals[Achievements.BOSS_KILLS] = 30
	_achv.collect_all()
	var copy: Achievements = _make()
	assert_bool(copy.restore_save_data(_achv.get_save_data())).is_true()
	assert_int(copy.get_total(Achievements.BOSS_KILLS)).is_equal(30)
	assert_int(copy.waiting_count()).is_equal(0)
	assert_int(copy.medal_count()).is_equal(2)
	for bad: Dictionary in [{"totals": {}}, {"totals": [], "collected": {}}, {"totals": {"kills": "9"}, "collected": {}},
			{"totals": {"kills": -1}, "collected": {}}]:
		assert_bool(copy.restore_save_data(bad)).is_false()
	copy.reset_to_defaults()
	assert_int(copy.medal_count()).is_equal(0)


# ---------------------------------------------------------------------------
# Records (records spec 2026-12-27)
# ---------------------------------------------------------------------------

func _place(tower_id: int, blueprint_id: StringName) -> void:
	var event := TowerPlacedEvent.new()
	event.tower_id = tower_id
	event.blueprint_id = blueprint_id
	_achv._on_tower_placed(event)


func _tower_kill(tower_id: int, monster_id: StringName = &"goblin_runner") -> void:
	var event: MonsterDiedEvent = _death("tower")
	event.killer_tower_id = tower_id
	event.monster_id = monster_id
	_achv._on_monster_died(event)


func test_records_kills_are_credited_to_the_blueprint_and_the_monster() -> void:
	_place(1, &"storm_turret")
	_place(2, &"archer")
	_place(3, &"archer")
	for tower_id: int in [1, 1, 2, 3, 3]:
		_tower_kill(tower_id)
	_achv._on_monster_died(_death("hero"))
	_tower_kill(2, &"bog_slime")
	assert_int(_achv.get_tally(Achievements.TOWER_KILLS, &"storm_turret")).is_equal(2)
	assert_int(_achv.get_tally(Achievements.TOWER_KILLS, &"archer")).is_equal(4)
	assert_str(String(_achv.favourite(Achievements.TOWER_KILLS))).is_equal("archer")
	assert_str(String(_achv.favourite(Achievements.TOWER_KILLS,
			func(id: StringName) -> bool: return id != &"archer"))).is_equal("storm_turret")
	assert_int(_achv.get_tally(Achievements.FOE_KILLS, &"goblin_runner")).is_equal(6)
	assert_str(String(_achv.favourite(Achievements.MAP_WINS))).is_empty()


func test_records_a_tower_counts_as_built_once_it_stands_when_a_wave_begins() -> void:
	_achv._on_mission_launched("the_gap", PackedStringArray(), 1)
	_place(1, &"archer")
	_place(2, &"archer")
	_achv._on_tower_removed(2, Vector2i.ZERO, "", "")
	assert_int(_achv.get_total(Achievements.TOWERS_BUILT)).is_equal(0)
	_achv._on_wave_started(1, 5, 1.0)
	_achv._on_wave_started(2, 5, 1.0)
	assert_int(_achv.get_total(Achievements.TOWERS_BUILT)).is_equal(1)
	assert_int(_achv.get_tally(Achievements.TOWER_BUILDS, &"archer")).is_equal(1)


func test_records_missions_count_from_their_first_wave_and_tower_ids_are_forgotten() -> void:
	_achv._on_mission_launched("the_gap", PackedStringArray(), 1)
	_place(1, &"archer")
	assert_int(_achv.get_total(Achievements.MISSIONS)).is_equal(0)
	_achv._on_wave_started(1, 5, 1.0)
	_achv._on_wave_started(2, 5, 1.0)
	_achv._on_mission_completion_recorded("the_gap", 1)
	_achv._on_mission_launched("the_mirefen", PackedStringArray(), 1)
	_tower_kill(1)
	assert_int(_achv.get_total(Achievements.MISSIONS)).is_equal(1)
	assert_int(_achv.get_total(Achievements.WINS)).is_equal(1)
	assert_int(_achv.get_tally(Achievements.MAP_MISSIONS, &"the_gap")).is_equal(1)
	assert_int(_achv.get_tally(Achievements.MAP_WINS, &"the_gap")).is_equal(1)
	assert_int(_achv.get_tally(Achievements.TOWER_KILLS, &"archer")).is_equal(0)


func test_records_gold_leaves_out_starting_gold_refunds_and_spending() -> void:
	_achv._on_resources_changed(150, ResourceEconomy.SCOUT_GRANT_SOURCE)
	_achv._on_resources_changed(40, TowerSystem.SOLD_SOURCE)
	_achv._on_resources_changed(15, MonsterManager.THIEF_RECOVERED_SOURCE)
	_achv._on_resources_changed(-60, &"tower_placed")
	_achv._on_resources_changed(25, ResourceEconomy.WAVE_COMPLETION_GRANT_SOURCE)
	_achv._on_resources_changed(10, SupplyCaches.GOLD_SOURCE)
	assert_int(_achv.get_total(Achievements.GOLD_EARNED)).is_equal(35)


func test_records_battle_clock_runs_from_the_first_wave_to_the_end() -> void:
	_achv._on_mission_launched("the_gap", PackedStringArray(), 1)
	assert_bool(_achv.is_processing()).is_false()
	_achv._on_wave_started(1, 5, 1.0)
	assert_bool(_achv.is_processing()).is_true()
	for i: int in 5:
		_achv._process(0.5)
	assert_int(_achv.get_total(Achievements.BATTLE_SECONDS)).is_equal(2)
	_achv._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)
	assert_bool(_achv.is_processing()).is_true()
	_achv._on_mission_phase_changed("WAVE_ACTIVE", "DEFEAT", 0.0)
	assert_bool(_achv.is_processing()).is_false()


func test_records_tallies_survive_a_save() -> void:
	_place(1, &"archer")
	_tower_kill(1)
	var copy: Achievements = _make()
	assert_bool(copy.restore_save_data(_achv.get_save_data())).is_true()
	assert_int(copy.get_tally(Achievements.TOWER_KILLS, &"archer")).is_equal(1)


func test_constellations_count_once_when_a_wave_begins() -> void:
	_achv._on_constellation_activated("triad_line@(1,1)", Vector2i.ZERO, "", 0.1)
	_achv._on_constellation_activated("quad_line@(1,1)", Vector2i.ZERO, "", 0.1)
	_achv._on_constellation_deactivated("quad_line@(1,1)", "tower_removed")
	assert_int(_achv.get_total(Achievements.CONSTELLATIONS)).is_equal(0)
	_achv._on_wave_started(2, 8, 1.0)
	_achv._on_constellation_deactivated("triad_line@(1,1)", "tower_destroyed")
	_achv._on_constellation_activated("triad_line@(1,1)", Vector2i.ZERO, "", 0.1)
	_achv._on_wave_started(3, 8, 1.0)
	assert_int(_achv.get_total(Achievements.CONSTELLATIONS)).is_equal(1)
