extends Node
## Runs only in a disposable project. Drive the production phase machine with
## normal ready, placement and casting calls. Never synthesize damage or money.

var jobs: Array
var output: FileAccess
var arena: Node2D
var hero: Hero
var towers: TowerSystem
var grid: GridConfig
var sites: Array[Vector2i] = []
var run: Dictionary = {}
var wave: Dictionary = {}
var active: Dictionary[int, String] = {}
var timings: Array[int] = []
var last_tick: int = 0
var phase: String = ""
var elapsed: float = 0.0
var wait_frames: int = 2
var bought: int = 0
var drain_seconds: float = 0.0


func _ready() -> void:
	var config: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string(OS.get_environment("TDEF_PLAYTEST_QUEUE")))
	jobs = config.jobs
	output = FileAccess.open(config.out, FileAccess.WRITE)
	if output == null or not str(ProjectSettings.get_setting("application/config/name")).begins_with("TDef-Playtest-"):
		_fail("Missing output or unsafe user directory")
		return
	process_priority = 1000
	# Suppress audio and the menu transition after death in this process only.
	GAudioSystem.queue_free()
	GEventBus.hero_died.disconnect(GSceneManager._on_hero_died)
	GEventBus.mission_phase_changed.connect(_phase_changed)
	GEventBus.resources_changed.connect(_gold)
	GEventBus.wave_started.connect(_start_wave)
	GEventBus.wave_completed.connect(_complete_wave)
	GEventBus.monster_spawned.connect(_spawn)
	GEventBus.monster_breached.connect(_breach)
	GEventBus.monster_died.connect(_death)
	GEventBus.monsters_died_batch.connect(_batch)
	GEventBus.hero_damage_taken.connect(_damage)
	GEventBus.hero_skill_activated.connect(_cast)


func _fail(message: String) -> void:
	set_process(false)
	push_error("%s in %s / %s" % [message, run.get("mission", "-"), phase])
	get_tree().quit(2)


func _process(delta: float) -> void:
	if wait_frames > 0:
		wait_frames -= 1
		return
	if arena == null:
		if jobs.is_empty():
			# A boss can end the mission before the last scheduled spawn.
			# Let the cancelled coroutine wake and release its wave resources.
			if drain_seconds > 0.0:
				drain_seconds -= delta
				return
			output.close()
			GEventBus.hero_died.connect(GSceneManager._on_hero_died)
			set_process(false)
			get_tree().quit()
		else:
			_launch(jobs.pop_front())
		return

	elapsed += delta
	if elapsed > 240.0:
		_fail("Phase timed out")
		return
	match phase:
		"SCOUT", "INTERMISSION":
			_finish_samples()
			_buy()
			GEventBus.player_ready.emit()
		"PRE_WAVE":
			if not GPathfindingSystem.is_rebuild_pending():
				GEventBus.player_ready.emit()
		"WAVE_ACTIVE":
			var now: int = Time.get_ticks_usec()
			if last_tick > 0:
				timings.append(now - last_tick)
			last_tick = now
			wave.steps += 1
			wave.seconds = elapsed
			if run.skill != "" and wave.steps % 15 == 0 and hero._select_target() >= 0:
				hero.activate_skill(0)
		"MISSION_COMPLETE", "DEFEAT":
			_finish_samples()
			run.outcome = phase
			run.hero_hp = hero.get_current_hp()
			run.hero_max = hero.get_max_hp()
			run.balance = GMissionEconomy.get_gold_balance()
			output.store_line(JSON.stringify(run))
			output.flush()
			arena.queue_free()
			arena = null
			wait_frames = 3
			run = {}
			wave = {}


func _launch(job: Dictionary) -> void:
	run = job
	run.merge({"earned": 0, "spent": 0, "waves": [], "purchases": {}})
	bought = 0
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(run.mission)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(run.seed)
	grid = MapGenerator.generate(entry.grid_config.cols, entry.grid_config.rows,
			entry.grid_config.cell_size, rng, entry.spawn_count, entry.path_winding, entry.terrain_profile)
	run.map = hash([grid.cells, grid.heights, grid.water])
	GGrid.initialize(grid)

	# Mirror MissionScene's combat wiring and child order without rendering or UI.
	arena = Node2D.new()
	add_child(arena)
	var monsters := MonsterManager.new()
	towers = TowerSystem.new()
	var damage := DamageStatus.new()
	hero = Hero.new()
	for child: Node in [monsters, towers, damage, ResourceEconomy.new(), hero]:
		arena.add_child(child)
	hero.apply_placeholder_base_stats()
	hero.combat_registry = monsters.combat_registry
	towers.combat_registry = monsters.combat_registry
	monsters.tower_threat_source = towers.threat_value
	monsters.tower_element_source = towers.attack_element
	damage.set_hero_stats(hero)
	towers.monster_position_source = monsters.get_monster_world_position
	towers.hero_position_source = _hero_position
	monsters.hero_position_source = _hero_position
	hero.monster_position_source = monsters.get_monster_world_position
	towers.monster_targetable_source = monsters.is_monster_targetable
	hero.monster_targetable_source = monsters.is_monster_targetable
	monsters.tower_sabotage_sink = towers.sabotage_nearest_tower
	monsters.tower_siege_sink = towers.siege_tower
	monsters.tower_smash_sink = towers.smash_towers
	monsters.hero_invulnerable_source = hero.is_invulnerable
	monsters.stealth_detection_source = towers.is_detected
	monsters.finish_below_source = towers.finish_below
	towers.monster_lead_source = monsters.predict_monster_world_position
	towers.monster_health_source = monsters.get_monster_health_share
	towers.monster_trail_source = monsters.get_monster_trail
	towers.monster_swallow_sink = monsters.swallow
	towers.shadow_bind_sink = monsters.bind_shadows
	towers.road_wall_sink = monsters.raise_wall
	monsters.affix_rng.seed = int(run.seed)
	seed(int(run.seed))
	GEventBus.mission_launched.emit(entry.mission_id, PackedStringArray(), 1)
	if phase != "SCOUT":
		_fail("Missing scout phase")
		return
	if run.skill != "":
		hero._on_active_skill_equipped(0, run.skill)
	_rank_sites()


func _hero_position() -> Vector2:
	return hero.global_position


func _rank_sites() -> void:
	# Fixed, build-independent coverage. A tile shared by two lanes counts twice.
	var routes: Array[Vector2i] = []
	for spawn: Vector2i in GGrid.get_spawn_cells():
		var path: Array[Vector2i] = GPathfindingSystem.find_path(spawn, 0)
		if path.is_empty():
			_fail("Unreachable goal")
			return
		if routes.is_empty():
			hero.global_position = GGrid.cell_to_world(path[int(path.size() * 0.6)])
		routes.append_array(path)
	sites.clear()
	var scores: Dictionary[Vector2i, int] = {}
	for y: int in grid.rows:
		for x: int in grid.cols:
			var cell := Vector2i(x, y)
			if not GGrid.is_placeable(cell):
				continue
			var score: int = 0
			for tile: Vector2i in routes:
				score += maxi(0, 10 - cell.distance_squared_to(tile))
			if score > 0:
				scores[cell] = score
				sites.append(cell)
	sites.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return scores[a] > scores[b] if scores[a] != scores[b] else a < b)


func _buy() -> void:
	while not run.build.is_empty() and not sites.is_empty():
		var id: StringName = run.build[bought % run.build.size()]
		var data: TowerBlueprintData = GGameDataRegistry.get_tower_blueprint(id)
		if not GMissionEconomy.can_afford(data.placement_cost):
			return
		var placed: bool = false
		for cell: Vector2i in sites:
			if towers.place_tower(id, cell):
				sites.erase(cell)
				bought += 1
				run.purchases[id] = int(run.purchases.get(id, 0)) + 1
				placed = true
				break
		if not placed:
			return


func _phase_changed(_previous: String, current: String, _time: float) -> void:
	phase = current
	elapsed = 0.0


func _gold(amount: int, _source: StringName) -> void:
	if not run.is_empty():
		run.earned += maxi(0, amount)
		run.spent += maxi(0, -amount)


func _start_wave(number: int, total: int, _difficulty: float) -> void:
	run.expected = total
	if GWaveManager._wave_config != null:
		var script: WaveScript = GWaveManager._wave_config.wave_scripts[number - 1]
		for entry: WaveSpawnEntry in script.entries:
			drain_seconds = maxf(drain_seconds, entry.pre_delay + 0.25)
	wave = {"wave": number, "spawn": 0, "leaks": 0, "boss_leaks": 0, "kills": 0,
			"forced": false, "seconds": 0.0, "peak": 0, "hero_damage": 0, "casts": {},
			"steps": 0, "escaped": {}, "composition": {}, "gold": GMissionEconomy.get_gold_balance()}
	run.waves.append(wave)
	active.clear()
	last_tick = 0


## Only the watchdog completes a wave with monsters left and no boss outcome.
func _complete_wave(_number: int, remaining: int, boss: bool) -> void:
	wave.forced = remaining > 0 and not boss


func _finish_samples() -> void:
	if wave.is_empty():
		return
	timings.sort()
	wave.p95_us = timings[ceili(timings.size() * 0.95) - 1] if not timings.is_empty() else 0
	wave.max_us = timings.back() if not timings.is_empty() else 0
	timings.clear()


func _spawn(event: MonsterSpawnedEvent) -> void:
	active[event.entity_id] = String(event.monster_id)
	wave.spawn += 1
	wave.peak = maxi(wave.peak, active.size())
	wave.composition[event.monster_id] = int(wave.composition.get(event.monster_id, 0)) + 1


func _breach(id: int, monster: StringName, tier: int) -> void:
	active.erase(id)
	wave.leaks += 1
	wave.boss_leaks += int(tier == 2)
	wave.escaped[monster] = int(wave.escaped.get(monster, 0)) + 1


func _death(event: MonsterDiedEvent) -> void:
	# Batch and single notifications can overlap. Cleanup is never a kill.
	if event.kill_source != "wave_end" and active.erase(event.entity_id):
		wave.kills += 1


func _batch(events: Array[MonsterDiedEvent]) -> void:
	for event: MonsterDiedEvent in events:
		_death(event)


func _damage(amount: int, _source: int) -> void:
	if not wave.is_empty():
		wave.hero_damage += amount


func _cast(id: String, _position: Vector2) -> void:
	wave.casts[id] = int(wave.casts.get(id, 0)) + 1
