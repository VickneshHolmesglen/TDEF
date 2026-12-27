class_name TowerLooksPage
extends HBoxContainer

## The Towers tab of the Hall of Deeds (tower-looks spec 2026-12-28): every tower
## the player can build with its mastery, and the looks that opens. The picked
## tower turns on the right; pressing a look it has earned makes it wear it from
## the next mission on, pressing another only shows it. HallOfDeedsPanel owns the
## page and fills it each time the tab is shown.
##
## Example:
##   var page := TowerLooksPage.new()
##   column.add_child(page)
##   page.fill()

const PAGE_HEIGHT: float = 328.0
const COLUMNS: int = 5
const TILE_SIZE: Vector2 = Vector2(72, 92)
const TILE_PICTURE_PX: int = 64
const PIP_RADIUS: float = 4.5
const STAGE_PX: int = 196
const DETAIL_WIDTH: float = 400.0
const LOOK_SIZE: Vector2 = Vector2(94, 112)
const LOOK_PICTURE_PX: int = 70
const TURN_SECONDS: float = 14.0
## A look that is not earned yet is shown in the shade.
const LOCKED_SHADE: Color = Color(0.42, 0.4, 0.46)
const NO_PIP: Color = Color(0.0, 0.0, 0.0, 0.35)

## Default to the autoloads; tests inject their own.
var skins: TowerSkins = null
var achievements: Achievements = null

var _picked: StringName = &""
var _tiles: Dictionary[StringName, Button] = {}
## Look id (&"" = its own colours) -> its button.
var _looks: Dictionary[StringName, Button] = {}
var _detail: VBoxContainer = null
var _stage: TowerViewport3D = null
var _hint: Label = null


func _init() -> void:
	name = "TowerLooksPage"
	custom_minimum_size.y = PAGE_HEIGHT
	add_theme_constant_override("separation", 10)


func _ready() -> void:
	if skins == null:
		skins = GTowerSkins
	if achievements == null:
		achievements = GAchievements


## Drops everything; the 3D pictures stop rendering.
func clear() -> void:
	_tiles.clear()
	_looks.clear()
	_detail = null
	_stage = null
	_hint = null
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()


## Builds the page from the mastery as it is now, the tower with the most first.
func fill() -> void:
	clear()
	var towers: Array[TowerBlueprintData] = _buildable_towers()
	var scroll := ScrollContainer.new()
	scroll.name = "Shelf"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)
	for blueprint: TowerBlueprintData in towers:
		grid.add_child(_tile(blueprint))
	_detail = VBoxContainer.new()
	_detail.name = "Detail"
	_detail.custom_minimum_size.x = DETAIL_WIDTH
	_detail.add_theme_constant_override("separation", 8)
	add_child(_detail)
	if not _tiles.has(_picked) and not towers.is_empty():
		_picked = towers[0].tower_id
	pick(_picked)


## Shows one tower and its looks on the right.
func pick(blueprint_id: StringName) -> void:
	_picked = blueprint_id
	for id: StringName in _tiles:
		_mark(_tiles[id], id == blueprint_id)
	for child: Node in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	_looks.clear()
	var blueprint: TowerBlueprintData = GGameDataRegistry.get_all_tower_blueprints().get(blueprint_id)
	if blueprint == null:
		return
	_detail.add_child(_portrait(blueprint))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_detail.add_child(row)
	row.add_child(_look_button(blueprint, null))
	for skin: TowerSkinResource in skins.get_catalog().skins:
		row.add_child(_look_button(blueprint, skin))
	_mark_worn()


## The button of a look, &"" for the tower's own colours (for tests and live checks).
func get_look_button(skin_id: StringName) -> Button:
	return _looks.get(skin_id)


## Towers the player may build, most mastery first, then the cheapest.
func _buildable_towers() -> Array[TowerBlueprintData]:
	var towers: Array[TowerBlueprintData] = []
	for blueprint: TowerBlueprintData in GGameDataRegistry.get_all_tower_blueprints().values():
		if BossBlueprints.is_owned(blueprint, achievements, GMissionSelect):
			towers.append(blueprint)
	towers.sort_custom(func(a: TowerBlueprintData, b: TowerBlueprintData) -> bool:
			var mastery_a: int = skins.mastery(a.tower_id)
			var mastery_b: int = skins.mastery(b.tower_id)
			if mastery_a != mastery_b:
				return mastery_a > mastery_b
			if a.placement_cost != b.placement_cost:
				return a.placement_cost < b.placement_cost
			return String(a.tower_id) < String(b.tower_id))
	return towers


func _tile(blueprint: TowerBlueprintData) -> Button:
	var tile := Button.new()
	tile.name = "Tile_%s" % blueprint.tower_id
	tile.custom_minimum_size = TILE_SIZE
	tile.tooltip_text = "%s\n%s" % [blueprint.display_name, tr("TOWER_SKIN_MASTERY") % RecordsPage.grouped(skins.mastery(blueprint.tower_id))]
	tile.pressed.connect(pick.bind(blueprint.tower_id))
	_put_picture(tile, blueprint, skins.worn(blueprint.tower_id), TILE_PICTURE_PX, 3.0)
	var pips := Control.new()
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(pips)
	pips.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pips.draw.connect(_draw_pips.bind(pips, skins.earned_count(blueprint.tower_id)))
	_tiles[blueprint.tower_id] = tile
	return tile


## A dot per look, in its colour once it is earned.
func _draw_pips(pips: Control, earned: int) -> void:
	var catalog: Array[TowerSkinResource] = skins.get_catalog().skins
	for i: int in catalog.size():
		var at := Vector2(pips.size.x * 0.5 + (i - (catalog.size() - 1) * 0.5) * PIP_RADIUS * 3.2, pips.size.y - 14.0)
		pips.draw_circle(at, PIP_RADIUS + 1.0, TownPanel.INK)
		pips.draw_circle(at, PIP_RADIUS, catalog[i].swatch() if i < earned else NO_PIP, true)


func _portrait(blueprint: TowerBlueprintData) -> Control:
	var plate := PanelContainer.new()
	plate.name = "Portrait"
	plate.add_theme_stylebox_override("panel", TownPanel._box(TownPanel.PAPER, TownPanel.PAPER_DARK.darkened(0.25), 2, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	plate.add_child(row)
	var holder: SubViewportContainer = _view(STAGE_PX)
	_stage = holder.get_child(0) as TowerViewport3D
	_stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	row.add_child(holder)
	_show(_stage, blueprint, skins.worn(blueprint.tower_id))
	if not ReduceMotion.enabled():
		holder.create_tween().set_loops().tween_property(_stage.turntable, "rotation:y", TAU, TURN_SECONDS).from(0.0)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 6)
	row.add_child(column)
	var title: Label = TownPanel._label(blueprint.display_name, 20, TownPanel.INK)
	title.name = "Title"
	column.add_child(title)
	column.add_child(_mastery_bar(blueprint.tower_id))
	var catalog: TowerSkinCatalog = skins.get_catalog()
	column.add_child(TownPanel._label(tr("TOWER_SKIN_HOW") % [catalog.points_per_kill, skins.build_points(blueprint.tower_id)],
			13, TownPanel.INK.lightened(0.15)))
	_hint = TownPanel._label("", 14, TownPanel.INK)
	_hint.name = "Hint"
	_hint.custom_minimum_size.y = 40.0
	column.add_child(_hint)
	return plate


## How far it is to the next look; full once every look is earned.
func _mastery_bar(blueprint_id: StringName) -> ProgressBar:
	var points: int = skins.mastery(blueprint_id)
	var target: int = 0
	for skin: TowerSkinResource in skins.get_catalog().skins:
		target = skin.mastery
		if points < target:
			break
	var complete: bool = points >= target
	var bar := ProgressBar.new()
	bar.name = "Mastery"
	bar.max_value = target
	bar.value = mini(points, target)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 22)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", TownPanel._box(TownPanel.PAPER_DARK.darkened(0.08), TownPanel.INK.lightened(0.25), 1, 0))
	bar.add_theme_stylebox_override("fill", TownPanel._box(HallOfDeedsPanel.BAR_FULL if complete else HallOfDeedsPanel.BAR_FILL, TownPanel.INK.lightened(0.25), 1, 0))
	var count: Label = TownPanel._label(tr("TOWER_SKIN_MASTERY") % (RecordsPage.grouped(points) if complete
			else tr("BOUNTY_PROGRESS") % [points, target]), 13, TownPanel.INK)
	count.name = "Count"
	bar.add_child(count)
	count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return bar


## One look to press. `skin` null: the tower's own colours.
func _look_button(blueprint: TowerBlueprintData, skin: TowerSkinResource) -> Button:
	var skin_id: StringName = skin.skin_id if skin != null else &""
	var earned: bool = skin == null or skins.is_earned(blueprint.tower_id, skin)
	var button := Button.new()
	button.name = "Look_%s" % (skin_id if skin != null else &"own")
	button.custom_minimum_size = LOOK_SIZE
	button.pressed.connect(_on_look_pressed.bind(blueprint, skin))
	_put_picture(button, blueprint, skin, LOOK_PICTURE_PX, 6.0)
	if not earned:
		(button.get_child(0) as Control).modulate = LOCKED_SHADE
	var caption: Label = TownPanel._label(skin.title() if skin != null else tr("TOWER_SKIN_OWN"), 13, TownPanel.PAPER)
	button.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -30.0
	caption.offset_bottom = -8.0
	if not earned:
		var price: Label = TownPanel._label(str(skin.mastery), 20, HallOfDeedsPanel.METAL_TEXT, TownPanel.HEADING_FONT)
		price.name = "Price"
		price.add_theme_constant_override("outline_size", 6)
		price.add_theme_color_override("font_outline_color", TownPanel.INK)
		button.add_child(price)
		price.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		price.offset_bottom = -30.0
	_looks[skin_id] = button
	return button


## Wears an earned look; shows any other on the turning tower only.
func _on_look_pressed(blueprint: TowerBlueprintData, skin: TowerSkinResource) -> void:
	_show(_stage, blueprint, skin)
	if not skins.wear(blueprint.tower_id, skin.skin_id if skin != null else &""):
		_hint.text = tr("TOWER_SKIN_LOCKED") % (skin.mastery - skins.mastery(blueprint.tower_id))
		return
	_mark_worn()
	var tile: Button = _tiles[blueprint.tower_id]
	var view: TowerViewport3D = tile.find_child("View", true, false) as TowerViewport3D
	_show(view, blueprint, skin)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _mark_worn() -> void:
	var skin: TowerSkinResource = skins.worn(_picked)
	for id: StringName in _looks:
		_mark(_looks[id], id == (skin.skin_id if skin != null else &""))
	_hint.text = tr("TOWER_SKIN_WORN") % (skin.title() if skin != null else tr("TOWER_SKIN_OWN"))


static func _mark(button: Button, active: bool) -> void:
	for state: String in ["normal", "hover"]:
		if active:
			button.add_theme_stylebox_override(state, ShellChromeStyle.skin_button(&"active"))
		else:
			button.remove_theme_stylebox_override(state)


## A still of the tower at the top of a button, drawn once.
func _put_picture(button: Button, blueprint: TowerBlueprintData, skin: TowerSkinResource, pixels: int, top: float) -> void:
	var holder: SubViewportContainer = _view(pixels)
	button.add_child(holder)
	holder.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	holder.offset_left = -pixels * 0.5
	holder.offset_right = pixels * 0.5
	holder.offset_top = top
	holder.offset_bottom = top + pixels
	_show(holder.get_child(0) as TowerViewport3D, blueprint, skin)


func _view(pixels: int) -> SubViewportContainer:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2.ONE * pixels
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := TowerViewport3D.new()
	view.name = "View"
	view.size = Vector2i.ONE * pixels
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.frame_margin = RecordsPage.TOWER_MARGIN
	holder.add_child(view)
	RecordsPage._smooth(holder)
	return holder


## Framing needs the model in the tree, so a view still outside it waits.
func _show(view: TowerViewport3D, blueprint: TowerBlueprintData, skin: TowerSkinResource) -> void:
	if view.is_inside_tree():
		view.show_blueprint(blueprint, skin)
	else:
		view.ready.connect(view.show_blueprint.bind(blueprint, skin), CONNECT_ONE_SHOT)
