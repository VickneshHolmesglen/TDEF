class_name WaveReport
extends Control

## Post-wave tower breakdown (design/quick-specs/wave-report-2026-11-05.md):
## the "Endless Theorist" feedback surface tower.md Rule 23 assigns to the
## Mission HUD. After each wave it lists every tower's damage share, kills and
## idle share, so the intermission build decision has evidence behind it.
## Each row is numbered and the same number floats over that tower in the
## world while the report is open, so identical tower names can be told apart.
##
## Pure presentation: subscribes to EventBus itself, emits nothing, never takes
## input (MOUSE_FILTER_IGNORE on the whole subtree). Mounted by MissionHud._ready(),
## same as WaveCallout.
##
## Layout: a short report sits in the HUD's right-hand column, right-aligned with
## the side cards, directly above the Next Wave card and below the status
## column, so it never covers the lane's spawn end on the left (approved by
## the user 2026-12-06). When it is too tall for that slot (long loot list, many
## towers) it moves just left of the column, above the boon choice, so it covers
## none of the cards (2027-01-01).
##
## Usage:
## [codeblock]
## var report := WaveReport.new()
## report.right_column = status_column  # optional: the panel stays below it
## hud.add_child(report)
## [/codeblock]

const MAX_ROWS: int = 8
## Idle share at or above this is shown in the warning colour.
const IDLE_WARN_RATIO: float = 0.5
const PANEL_WIDTH: float = 340.0
const BAR_WIDTH: float = 70.0
const COLOR_IDLE_WARN: Color = Color(1.0, 0.55, 0.35)
const COLOR_MUTED: Color = Color(0.75, 0.75, 0.75)
const COLOR_BAR_BG: Color = Color(1, 1, 1, 0.12)
const COLOR_BEST: Color = Color(1.0, 0.85, 0.45)
## Gap between the panel and its neighbours, and from the screen's right edge
## (MissionHud.CARD_GAP / PANEL_INSET).
const STACK_GAP: float = 8.0
const RIGHT_MARGIN: float = 8.0
## Bottom of the stack when no Next Wave card is on screen.
const FALLBACK_BOTTOM: float = PlanningCluster.COMPOSITION_CARD_BOTTOM
## World-space offset of a tower's number marker from the tower centre (above
## the sprite).
const MARKER_WORLD_OFFSET: Vector2 = Vector2(0.0, -44.0)
const MARKER_RADIUS: float = 11.0
const MARKER_FILL: Color = Color(0.06, 0.06, 0.08, 0.95)

## tower_id -> {&"name": String, &"archetype": String, &"rank": int, &"pos": Vector2},
## from tower_placed / tower_ranked_up; erased on tower_removed / tower_destroyed.
var _towers: Dictionary[int, Dictionary] = {}
## tower_id -> kills credited this wave.
var _kills: Dictionary[int, int] = {}
## tower_id -> damage dealt over the whole mission so far (cleared on SCOUT).
## Kept after a tower is sold, so the mission best stays honest.
var _mission_damage: Dictionary[int, float] = {}
## tower_id -> kills credited over the whole mission so far (cleared on SCOUT).
var _mission_kills: Dictionary[int, int] = {}
## Summaries received since the current wave started.
var _summaries: Array[TowerWaveSummary] = []
var _wave_number: int = 0
## The HUD's right-hand status column; the panel's top never rises above its
## bottom edge. Optional (null: the screen top is the limit).
var right_column: Control = null
## The boon choice at the bottom centre, kept clear while it is open. Optional.
var boon_panel: BoonPickPanel = null
## Cached Next Wave card (PlanningCluster.NEXT_WAVE_CARD_GROUP); the planning
## cluster is rebuilt each phase, so this is re-looked-up once it goes stale.
var _next_wave_card: Control = null

var _panel: PanelContainer
var _title: Label
var _rows: VBoxContainer
## "Mission best" footer: the tower with the most damage so far this mission.
var _best: Label
## Holds the in-world number markers (screen space, repositioned each frame).
var _markers: Control
## [Label, world position, ring colour] per marker shown.
var _marker_items: Array[Array] = []
## [Control, colour, filled share of its width] per swatch and damage bar. _rows paints
## them all under its text in one draw (ADR-0050).
var _paints: Array[Array] = []


func _ready() -> void:
	name = &"WaveReport"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	visible = false
	set_process(false)
	for pair: Array in _subscriptions():
		(pair[0] as Signal).connect(pair[1])


func _exit_tree() -> void:
	for pair: Array in _subscriptions():
		if (pair[0] as Signal).is_connected(pair[1]):
			(pair[0] as Signal).disconnect(pair[1])


func _subscriptions() -> Array:
	return [
		[GEventBus.tower_placed, _on_tower_placed],
		[GEventBus.tower_ranked_up, _on_tower_ranked_up],
		[GEventBus.tower_removed, _on_tower_removed],
		[GEventBus.tower_destroyed, _on_tower_destroyed],
		[GEventBus.tower_wave_summary, _on_tower_wave_summary],
		[GEventBus.monster_died, _on_monster_died],
		[GEventBus.monsters_died_batch, _on_monsters_died_batch],
		[GEventBus.wave_started, _on_wave_started],
		[GEventBus.wave_completed, _on_wave_completed],
		[GEventBus.mission_phase_changed, _on_mission_phase_changed],
		[GEventBus.tower_holds_shown, _on_tower_holds_shown],
	]


## The part of the screen the report takes.
func get_panel() -> Control:
	return _panel


func _build() -> void:
	_markers = Control.new()
	_markers.name = &"Markers"
	_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_markers.draw.connect(_draw_markers)
	add_child(_markers)
	_panel = PanelContainer.new()
	_panel.name = &"Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.06, 0.08, 0.82)
	style.border_color = Color(0.85, 0.7, 0.3, 0.8)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 4)
	_panel.add_child(body)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 16)
	body.add_child(_title)
	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override("separation", 3)
	_rows.draw.connect(_draw_row_shapes)
	body.add_child(_rows)
	_best = Label.new()
	_best.name = &"MissionBest"
	_best.add_theme_font_size_override("font_size", 12)
	_best.add_theme_color_override("font_color", COLOR_BEST)
	body.add_child(_best)


# ---------------------------------------------------------------------------
# Event intake
# ---------------------------------------------------------------------------

func _on_tower_placed(payload: TowerPlacedEvent) -> void:
	_towers[payload.tower_id] = {
		&"name": payload.display_name if not payload.display_name.is_empty() else weapon_display_name(payload.weapon_component_id),
		&"archetype": payload.archetype,
		&"rank": 0,
		&"pos": payload.world_position,
	}


func _on_tower_ranked_up(tower_id: int, rank: int) -> void:
	if _towers.has(tower_id):
		_towers[tower_id][&"rank"] = rank


func _on_tower_removed(tower_id: int, _grid_position: Vector2i, _archetype: String, _tag: String) -> void:
	_towers.erase(tower_id)


func _on_tower_destroyed(tower_id: int, _grid_position: Vector2i, _archetype: String, _footprint: Array, _tag: String) -> void:
	_towers.erase(tower_id)


func _on_tower_wave_summary(payload: TowerWaveSummary) -> void:
	_summaries.append(payload)
	_mission_damage[payload.tower_id] = float(_mission_damage.get(payload.tower_id, 0.0)) + payload.damage_dealt


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	_credit_kill(payload)


## ADR-0001 Rule 5: busy frames arrive batched; count each entry.
func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	for payload: MonsterDiedEvent in payloads:
		_credit_kill(payload)


func _credit_kill(payload: MonsterDiedEvent) -> void:
	if payload.killer_tower_id >= 0:
		_kills[payload.killer_tower_id] = int(_kills.get(payload.killer_tower_id, 0)) + 1
		_mission_kills[payload.killer_tower_id] = int(_mission_kills.get(payload.killer_tower_id, 0)) + 1


func _on_wave_started(wave_number: int, _total_waves: int, _difficulty: float) -> void:
	_wave_number = wave_number
	_summaries.clear()
	_kills.clear()
	_set_shown(false)


## TowerSystem emits its summaries from its own wave_completed handler, which
## may run after this one: build the report at the end of the frame.
func _on_wave_completed(wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	_wave_number = wave_number
	show_report.call_deferred()


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	match new_phase:
		"SCOUT":
			_towers.clear()
			_summaries.clear()
			_kills.clear()
			_mission_damage.clear()
			_mission_kills.clear()
			_set_shown(false)
		"WAVE_ACTIVE", "MISSION_COMPLETE", "DEFEAT":
			_set_shown(false)


## The line on a selected tower's card stands where the panel does: the card goes first.
func _on_tower_holds_shown(line: String) -> void:
	_panel.visible = line.is_empty()


# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------

## Rebuilds and shows the panel from what this wave delivered. Hidden when no
## tower reported (nothing to say).
func show_report() -> void:
	for child: Node in _rows.get_children():
		child.queue_free()
	for child: Node in _markers.get_children():
		child.queue_free()
	_marker_items.clear()
	_paints.clear()
	_rows.queue_redraw()
	var rows: Array[Dictionary] = build_rows(_summaries, _towers, _kills, _mission_damage, _mission_kills)
	if rows.is_empty():
		_set_shown(false)
		return
	_title.text = tr("HUD_WAVE_REPORT_TITLE") % _wave_number
	for i: int in mini(rows.size(), MAX_ROWS):
		_rows.add_child(_make_row(rows[i], i + 1))
		var pos: Vector2 = rows[i][&"pos"]
		if pos != Vector2.ZERO:
			var marker: Label = _make_marker(i + 1)
			_markers.add_child(marker)
			_marker_items.append([marker, pos, _archetype_color(rows[i])])
	if rows.size() > MAX_ROWS:
		var more := Label.new()
		more.text = tr("HUD_WAVE_REPORT_MORE") % (rows.size() - MAX_ROWS)
		more.add_theme_color_override("font_color", COLOR_MUTED)
		more.add_theme_font_size_override("font_size", 12)
		_rows.add_child(more)
	var best: Dictionary = mission_best(_mission_damage, _mission_kills, _towers)
	_best.visible = _wave_number >= 2 and not best.is_empty()
	if _best.visible:
		_best.text = tr("HUD_WAVE_REPORT_BEST") % [
			String(best[&"name"]), roundi(float(best[&"damage"])), int(best[&"kills"])]
	_set_shown(true)


func _set_shown(shown: bool) -> void:
	visible = shown
	set_process(shown)
	if shown:
		_place_markers()
		layout_panel()


func _process(_delta: float) -> void:
	_place_markers()
	layout_panel()


## Places the panel in or beside the right-hand column (see the class doc). Re-run every frame while shown, since the Next Wave card and
## the status column can change height.
func layout_panel() -> void:
	if not is_instance_valid(_next_wave_card) or not _next_wave_card.is_inside_tree():
		_next_wave_card = get_tree().get_first_node_in_group(PlanningCluster.NEXT_WAVE_CARD_GROUP) as Control
	var bottom: float = FALLBACK_BOTTOM
	if _next_wave_card != null and _next_wave_card.is_visible_in_tree():
		bottom = _next_wave_card.get_global_rect().position.y - STACK_GAP
	var top_limit: float = STACK_GAP
	if is_instance_valid(right_column) and right_column.is_visible_in_tree():
		top_limit = right_column.get_global_rect().end.y + STACK_GAP
	_panel.reset_size()
	if _panel.size.y > bottom - top_limit:
		bottom = FALLBACK_BOTTOM
		if is_instance_valid(boon_panel) and boon_panel.is_visible_in_tree():
			bottom = minf(bottom, boon_panel.get_top() - STACK_GAP)
		_panel.position = panel_position(_panel.size, PlanningCluster.COMPOSITION_CARD_LEFT, STACK_GAP, bottom)
		return
	_panel.position = panel_position(_panel.size, size.x, top_limit, bottom)


## Top-left corner for a panel of [param panel_size] right-aligned in an area
## [param area_width] wide, its bottom at [param bottom], but never above
## [param top_limit].
## Example: panel_position(Vector2(400, 140), 1280, 262, 517) -> (872, 377).
static func panel_position(panel_size: Vector2, area_width: float, top_limit: float, bottom: float) -> Vector2:
	return Vector2(area_width - RIGHT_MARGIN - panel_size.x, maxf(top_limit, bottom - panel_size.y))


## Keeps each number over its tower as the camera pans/zooms.
func _place_markers() -> void:
	var canvas: Transform2D = get_viewport().get_canvas_transform()
	for item: Array in _marker_items:
		var marker: Label = item[0]
		marker.position = canvas * ((item[1] as Vector2) + MARKER_WORLD_OFFSET) - marker.size * 0.5
	_markers.queue_redraw()


## The dark discs behind the numbers, ringed in the tower's colour.
func _draw_markers() -> void:
	var batch := ShapeBatch.new()
	for item: Array in _marker_items:
		var marker: Label = item[0]
		var center: Vector2 = marker.position + marker.size * 0.5
		batch.ellipse(center, Vector2(MARKER_RADIUS, MARKER_RADIUS), item[2], 32)
		batch.ellipse(center, Vector2.ONE * (MARKER_RADIUS - 2.0), MARKER_FILL, 32)
	batch.flush(_markers)


func _draw_row_shapes() -> void:
	var batch := ShapeBatch.new()
	for paint: Array in _paints:
		var box: Control = paint[0]
		if not is_instance_valid(box) or not box.is_inside_tree():
			continue
		var at: Vector2 = (box.get_parent() as Control).position + box.position
		var middle: float = at.y + box.size.y * 0.5
		if float(paint[2]) < 1.0:
			batch.line(Vector2(at.x, middle), Vector2(at.x + box.size.x, middle), COLOR_BAR_BG, box.size.y)
		if float(paint[2]) > 0.0:
			batch.line(Vector2(at.x, middle), Vector2(at.x + box.size.x * float(paint[2]), middle), paint[1], box.size.y)
	batch.flush(_rows)


static func _archetype_color(row: Dictionary) -> Color:
	return ProjectileVisual.ARCHETYPE_COLORS.get(String(row[&"archetype"]), COLOR_MUTED)


## Room in a row for a shape that _draw_row_shapes() paints.
func _painted_box(min_size: Vector2, color: Color, share: float) -> Control:
	var box := Control.new()
	box.custom_minimum_size = min_size
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.item_rect_changed.connect(_rows.queue_redraw)
	_paints.append([box, color, share])
	return box


func _make_marker(number: int) -> Label:
	var marker := Label.new()
	marker.text = str(number)
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	marker.custom_minimum_size = Vector2.ONE * MARKER_RADIUS * 2.0
	marker.add_theme_font_size_override("font_size", 14)
	marker.size = marker.get_combined_minimum_size()
	return marker


## One row per summary, highest damage first: {&"tower_id", &"name",
## &"archetype", &"rank", &"damage", &"share", &"kills", &"idle_ratio",
## &"pulses", &"support", &"pos", &"total_damage", &"total_kills"}. `pos` is
## the tower's world centre (zero when unknown). `share` is of the wave's total
## tower damage; `support` rows (no damage, some aura pulses) report pulses
## instead. `total_*` are the mission-so-far figures from [param mission_damage]
## / [param mission_kills] (falling back to this wave's when absent).
static func build_rows(summaries: Array[TowerWaveSummary], towers: Dictionary, kills: Dictionary,
		mission_damage: Dictionary = {}, mission_kills: Dictionary = {}) -> Array[Dictionary]:
	var total: float = 0.0
	for summary: TowerWaveSummary in summaries:
		total += summary.damage_dealt
	var rows: Array[Dictionary] = []
	for summary: TowerWaveSummary in summaries:
		var info: Dictionary = towers.get(summary.tower_id, {})
		var attempts: int = summary.shots_fired + summary.idle_ticks
		rows.append({
			&"tower_id": summary.tower_id,
			&"name": String(info.get(&"name", "#%d" % summary.tower_id)),
			&"archetype": String(info.get(&"archetype", "")),
			&"rank": int(info.get(&"rank", 0)),
			&"pos": info.get(&"pos", Vector2.ZERO),
			&"damage": summary.damage_dealt,
			&"share": summary.damage_dealt / total if total > 0.0 else 0.0,
			&"kills": int(kills.get(summary.tower_id, 0)),
			&"total_damage": float(mission_damage.get(summary.tower_id, summary.damage_dealt)),
			&"total_kills": int(mission_kills.get(summary.tower_id, kills.get(summary.tower_id, 0))),
			&"idle_ratio": float(summary.idle_ticks) / float(attempts) if attempts > 0 else 0.0,
			&"pulses": summary.aura_applications_this_wave,
			&"support": is_zero_approx(summary.damage_dealt) and summary.aura_applications_this_wave > 0,
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a[&"damage"]), float(b[&"damage"])):
			return float(a[&"damage"]) > float(b[&"damage"])
		return int(a[&"tower_id"]) < int(b[&"tower_id"]))
	return rows


## The tower that dealt the most damage this mission so far: {&"tower_id",
## &"name", &"damage", &"kills"}, or {} when no tower has dealt damage. Ties go
## to the lower tower id. Sold towers still count (named "#id" once their
## placement record is gone).
## Example: mission_best({1: 50.0, 2: 80.0}, {2: 6}, {}) -> {tower_id 2, "#2", 80.0, 6}.
static func mission_best(mission_damage: Dictionary, mission_kills: Dictionary, towers: Dictionary) -> Dictionary:
	var best_id: int = -1
	var best_damage: float = 0.0
	for tower_id: int in mission_damage:
		var damage: float = float(mission_damage[tower_id])
		if damage > best_damage or (is_equal_approx(damage, best_damage) and damage > 0.0 and tower_id < best_id):
			best_id = tower_id
			best_damage = damage
	if best_id < 0:
		return {}
	var info: Dictionary = towers.get(best_id, {})
	return {
		&"tower_id": best_id,
		&"name": String(info.get(&"name", "#%d" % best_id)),
		&"damage": best_damage,
		&"kills": int(mission_kills.get(best_id, 0)),
	}


## Kills cell text: "4 kills" on the first wave a tower fights, then
## "4 kills (23)" with the mission-so-far total once it differs.
static func kills_text(wave_kills: int, total_kills: int) -> String:
	if total_kills > wave_kills:
		return TranslationServer.translate("HUD_WAVE_REPORT_KILLS_TOTAL") % [wave_kills, total_kills]
	return TranslationServer.translate("HUD_WAVE_REPORT_KILLS") % wave_kills


## Fallback name when the placement payload has no display_name:
## "weap_frost_bolt" -> "Frost Bolt".
static func weapon_display_name(weapon_component_id: String) -> String:
	var bare: String = weapon_component_id.trim_prefix("weap_")
	if bare.is_empty():
		return "?"
	return bare.replace("_", " ").capitalize()


func _make_row(row: Dictionary, number: int) -> Control:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 6)

	var number_label := _small_label(str(number), COLOR_MUTED)
	number_label.custom_minimum_size.x = 14.0
	line.add_child(number_label)

	var color: Color = _archetype_color(row)
	line.add_child(_painted_box(Vector2(6.0, 18.0), color, 1.0))

	var name_label := Label.new()
	name_label.text = String(row[&"name"]) + ("  " + "^".repeat(int(row[&"rank"])) if int(row[&"rank"]) > 0 else "")
	name_label.custom_minimum_size.x = 110.0
	name_label.clip_text = true
	name_label.add_theme_font_size_override("font_size", 12)  # one size for the whole row: shares a draw call
	line.add_child(name_label)

	if bool(row[&"support"]):
		line.add_child(_small_label(tr("HUD_WAVE_REPORT_PULSES") % int(row[&"pulses"]), COLOR_MUTED))
		return line

	line.add_child(_painted_box(Vector2(BAR_WIDTH, 10.0), color, clampf(float(row[&"share"]), 0.0, 1.0)))

	line.add_child(_small_label(tr("HUD_WAVE_REPORT_DAMAGE") % [roundi(float(row[&"damage"])), roundi(float(row[&"share"]) * 100.0)], Color.WHITE))
	line.add_child(_small_label(kills_text(int(row[&"kills"]), int(row[&"total_kills"])), Color.WHITE))
	var idle: float = float(row[&"idle_ratio"])
	line.add_child(_small_label(tr("HUD_WAVE_REPORT_IDLE") % roundi(idle * 100.0),
		COLOR_IDLE_WARN if idle >= IDLE_WARN_RATIO else COLOR_MUTED))
	return line


func _small_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", color)
	return label
