class_name RecordsPage
extends VBoxContainer

## The Records tab of the Hall of Deeds (records spec 2026-12-27): the player's
## favourite tower, most hunted monster and favourite map as pictures, over a
## ledger of lifetime numbers. HallOfDeedsPanel owns it and fills it each time
## the tab is shown.
##
## Example:
##   var page := RecordsPage.new()
##   page.achievements = GAchievements
##   column.add_child(page)
##   page.fill()

const PLATE_SIZE: Vector2 = Vector2(262, 238)
const PICTURE_PX: float = 132.0
## Medallion art is flat, so it reads well a little smaller.
const MAP_PICTURE_PX: float = 118.0
## The 3D pictures: tighter than the default, smooth at this small size.
const TOWER_MARGIN: float = 1.04
const MARCH_SPEED: float = 26.0
const TOWER_TURN_SECONDS: float = 14.0
const LEDGER_COLUMNS: int = 8
## Each entry's caption is RECORDS_STAT_<key>.
const LEDGER: Array[Array] = [
	["TIME", Achievements.BATTLE_SECONDS], ["MISSIONS", Achievements.MISSIONS], ["WINS", Achievements.WINS],
	["WAVES", Achievements.WAVES], ["GOLD", Achievements.GOLD_EARNED], ["KILLS", Achievements.KILLS],
	["HERO_KILLS", Achievements.HERO_KILLS], ["BOSSES", Achievements.BOSS_KILLS], ["LEAKS", Achievements.LEAKS],
	["TOWERS", Achievements.TOWERS_BUILT], ["DARES", Achievements.DARES_WON], ["GREAT_DARES", Achievements.GREAT_DARES_WON],
	["CONSTELLATIONS", Achievements.CONSTELLATIONS], ["TOTEMS", Achievements.TOTEMS_BROKEN],
	["CAPTIVES", Achievements.CAPTIVES_FREED],
]
## Wins shown with their share of the tries.
const SHARE_OF: Dictionary[StringName, StringName] = {
	Achievements.WINS: Achievements.MISSIONS, Achievements.DARES_WON: Achievements.DARES_FOUGHT,
}

## Defaults to the GAchievements autoload.
var achievements: Achievements = null


func _init() -> void:
	name = "RecordsPage"
	add_theme_constant_override("separation", 10)


func _ready() -> void:
	if achievements == null:
		achievements = GAchievements


## Drops everything; the 3D pictures stop rendering.
func clear() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()


## Builds the page from the totals as they are now.
func fill() -> void:
	clear()
	var plates := HBoxContainer.new()
	plates.add_theme_constant_override("separation", 13)
	add_child(plates)
	plates.add_child(_tower_plate())
	plates.add_child(_foe_plate())
	plates.add_child(_map_plate())
	add_child(_ledger())


## 1234567 -> "1,234,567".
static func grouped(number: int) -> String:
	var text: String = str(absi(number))
	for at: int in range(text.length() - 3, 0, -3):
		text = text.insert(at, ",")
	return "-" + text if number < 0 else text


## Whole minutes, or hours and minutes. Example: play_time(7500) == "2h 05m"
static func play_time(seconds: int) -> String:
	var minutes: int = floori(seconds / 60.0)
	if minutes < 60:
		return TranslationServer.translate("RECORDS_MINUTES") % minutes
	return TranslationServer.translate("RECORDS_HOURS") % [floori(minutes / 60.0), minutes % 60]


func _tower_plate() -> Control:
	var id: StringName = achievements.favourite(Achievements.TOWER_KILLS,
			func(tower_id: StringName) -> bool: return GGameDataRegistry.get_tower_blueprint(tower_id) != null)
	if id == &"":
		return _plate("TOWER", null, "", "")
	var blueprint: TowerBlueprintData = GGameDataRegistry.get_tower_blueprint(id)
	return _plate("TOWER", _tower_picture(blueprint), blueprint.display_name, tr("RECORDS_TOWER") % [
			grouped(achievements.get_tally(Achievements.TOWER_KILLS, id)),
			grouped(achievements.get_tally(Achievements.TOWER_BUILDS, id))])


func _foe_plate() -> Control:
	var id: StringName = achievements.favourite(Achievements.FOE_KILLS,
			func(monster_id: StringName) -> bool: return GGameDataRegistry.get_monster_resource(monster_id) != null)
	if id == &"":
		return _plate("FOE", null, "", "")
	var monster: MonsterResource = GGameDataRegistry.get_monster_resource(id)
	var picture: Control = null
	if UnitModel3D.has_model(id):
		picture = UnitViewport3D.make_marching_figure(id, Vector2(PLATE_SIZE.x - 40.0, PICTURE_PX), MARCH_SPEED,
				monster.movement_type == "flying")
		_smooth(picture as SubViewportContainer)
	return _plate("FOE", picture, monster.display_name,
			tr("RECORDS_FOE") % grouped(achievements.get_tally(Achievements.FOE_KILLS, id)))


func _map_plate() -> Control:
	var id: StringName = achievements.favourite(Achievements.MAP_MISSIONS,
			func(mission_id: StringName) -> bool: return GGameDataRegistry.get_mission_entry(String(mission_id)) != null)
	if id == &"":
		return _plate("MAP", null, "", "")
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(String(id))
	var picture: Control = null
	if entry.icon != null:
		var medallion := AtlasTexture.new()
		medallion.atlas = entry.icon
		medallion.region = MedallionRim.medallion_rect(entry.icon)
		picture = TownPanel._icon(medallion, MAP_PICTURE_PX)
	return _plate("MAP", picture, entry.display_name, tr("RECORDS_MAP") % [
			grouped(achievements.get_tally(Achievements.MAP_MISSIONS, id)),
			grouped(achievements.get_tally(Achievements.MAP_WINS, id))])


## One favourite: heading, picture, name and numbers. Without a name it says
## what would fill it.
func _plate(key: String, picture: Control, title: String, detail: String) -> Control:
	var known: bool = not title.is_empty()
	var plate := PanelContainer.new()
	plate.name = "Plate_%s" % key
	plate.custom_minimum_size = PLATE_SIZE
	plate.add_theme_stylebox_override("panel", TownPanel._box(
			TownPanel.PAPER if known else HallOfDeedsPanel.FAINT_PAPER, TownPanel.PAPER_DARK.darkened(0.25), 2, 10))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	plate.add_child(column)
	column.add_child(TownPanel._label(tr("RECORDS_FAVOURITE_%s" % key), 15, TownPanel.INK.lightened(0.15), TownPanel.HEADING_FONT))
	var stage := CenterContainer.new()
	stage.custom_minimum_size.y = PICTURE_PX
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(stage)
	if not known:
		picture = TownPanel._label("?", 72, Color(TownPanel.INK, 0.25), TownPanel.HEADING_FONT)
		(picture as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
	if picture != null:
		stage.add_child(picture)
	var name_label: Label = TownPanel._label(title if known else tr("RECORDS_NONE"), 19, TownPanel.INK)
	name_label.name = "Title"
	column.add_child(name_label)
	var detail_label: Label = TownPanel._label(detail if known else tr("RECORDS_NONE_%s" % key), 14, TownPanel.INK)
	detail_label.name = "Detail"
	column.add_child(detail_label)
	return plate


## The tower as missions show it, turning slowly; null when it has no model.
func _tower_picture(blueprint: TowerBlueprintData) -> Control:
	var keys: Array[StringName] = TowerInstance.model_keys(blueprint.foundation.archetype,
			blueprint.foundation.component_id, blueprint.weapon.component_id)
	if keys.is_empty():
		var art: Texture2D = TowerInstance.ARCHETYPE_TEXTURES.get(blueprint.foundation.archetype)
		return TownPanel._icon(art, PICTURE_PX) if art != null else null
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2.ONE * PICTURE_PX
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := TowerViewport3D.new()
	view.size = Vector2i.ONE * int(PICTURE_PX)
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	view.frame_margin = TOWER_MARGIN
	holder.add_child(view)
	_smooth(holder)
	holder.ready.connect(func() -> void:  # framing needs the model in the tree
			view.show_tower(keys[0], keys[0], keys[1], blueprint.foundation.tier, true, GTowerSkins.worn(blueprint.tower_id))
			if not ReduceMotion.enabled():
				holder.create_tween().set_loops().tween_property(view.turntable, "rotation:y", TAU, TOWER_TURN_SECONDS).from(0.0))
	return holder


## The project draws textures unfiltered, which leaves small 3D views jagged.
static func _smooth(holder: SubViewportContainer) -> void:
	holder.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	(holder.get_child(0) as SubViewport).msaa_3d = Viewport.MSAA_4X


func _ledger() -> Control:
	var sheet := PanelContainer.new()
	sheet.name = "Ledger"
	sheet.add_theme_stylebox_override("panel", TownPanel._box(TownPanel.PAPER, TownPanel.PAPER_DARK.darkened(0.25), 2, 8))
	var grid := GridContainer.new()
	grid.columns = LEDGER_COLUMNS
	grid.add_theme_constant_override("v_separation", 4)
	sheet.add_child(grid)
	for entry: Array in LEDGER:
		var cell := VBoxContainer.new()
		cell.name = "Stat_%s" % entry[0]
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", -4)
		var number: Label = TownPanel._label(_ledger_value(entry[1]), 21, TownPanel.INK)
		number.name = "Value"
		number.autowrap_mode = TextServer.AUTOWRAP_OFF
		cell.add_child(number)
		var caption: Label = TownPanel._label(tr("RECORDS_STAT_%s" % entry[0]), 13, TownPanel.INK.lightened(0.15))
		caption.autowrap_mode = TextServer.AUTOWRAP_OFF
		cell.add_child(caption)
		grid.add_child(cell)
	return sheet


func _ledger_value(stat: StringName) -> String:
	var total: int = achievements.get_total(stat)
	if stat == Achievements.BATTLE_SECONDS:
		return play_time(total)
	var tries: int = achievements.get_total(SHARE_OF[stat]) if SHARE_OF.has(stat) else 0
	if tries > 0:
		return tr("RECORDS_WINS_SHARE") % [grouped(total), roundi(100.0 * minf(1.0, float(total) / tries))]
	return grouped(total)
