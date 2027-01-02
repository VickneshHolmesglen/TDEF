class_name BestiaryPage
extends HBoxContainer

## The Bestiary tab of the Hall of Deeds (2027-01-02): every kind of monster on the
## left, the picked one on the right with its picture, its weaknesses and how to beat
## it. A kind is known once one was defeated (Achievements.FOE_KILLS); the rest stay
## nameless. HallOfDeedsPanel owns the page and fills it each time the tab is shown.
##
## Example:
##   var page := BestiaryPage.new()
##   column.add_child(page)
##   page.fill()

const LIST_WIDTH: float = 232.0
const ROW_HEIGHT: float = 32.0
const PICTURE_SIZE: Vector2 = Vector2(258, 236)

## Defaults to the GAchievements autoload.
var achievements: Achievements = null

var _picked: StringName = &""
var _rows: Dictionary[StringName, Button] = {}
var _count: Label = null
var _stage: PanelContainer = null
var _title: Label = null
var _kind: Label = null
var _resists: VBoxContainer = null
var _text: Label = null


func _init() -> void:
	name = "BestiaryPage"
	custom_minimum_size = Vector2(LorePage.PAGE_WIDTH, LorePage.PAGE_HEIGHT)
	add_theme_constant_override("separation", 12)


func _ready() -> void:
	if achievements == null:
		achievements = GAchievements


## Every monster, ordinary ones first and bosses last, by name.
static func monsters() -> Array[MonsterResource]:
	var all: Array[MonsterResource] = []
	all.assign(GGameDataRegistry.get_all_monster_resources().values())
	all.sort_custom(func(a: MonsterResource, b: MonsterResource) -> bool:
			return a.tier < b.tier or (a.tier == b.tier and a.display_name.naturalnocasecmp_to(b.display_name) < 0))
	return all


func is_known(monster_id: StringName) -> bool:
	return achievements.get_tally(Achievements.FOE_KILLS, monster_id) > 0


## Drops everything; the 3D picture stops rendering.
func clear() -> void:
	_rows.clear()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()


## Builds the page and opens the monster last read, else the first known one.
func fill() -> void:
	clear()
	var all: Array[MonsterResource] = monsters()
	add_child(_shelf(all))
	add_child(_book())
	var known: Array[MonsterResource] = all.filter(func(monster: MonsterResource) -> bool: return is_known(monster.monster_id))
	_count.text = tr("BESTIARY_COUNT") % [known.size(), all.size()]
	if _picked == &"" or not is_known(_picked):
		_picked = known[0].monster_id if not known.is_empty() else all[0].monster_id
	show_monster(_picked)


## Turns the book to one monster.
func show_monster(monster_id: StringName) -> void:
	_picked = monster_id
	var monster: MonsterResource = GGameDataRegistry.get_monster_resource(monster_id)
	var known: bool = is_known(monster_id)
	for id: StringName in _rows:
		TowerLooksPage._mark(_rows[id], id == monster_id)
	for host: Node in [_stage, _resists]:
		for child: Node in host.get_children():
			host.remove_child(child)
			child.queue_free()
	_stage.add_child(_picture(monster) if known else _unknown_picture())
	_title.text = monster.display_name if known else tr("BESTIARY_UNKNOWN")
	_kind.visible = known
	_text.modulate.a = 1.0 if known else 0.7
	if not known:
		_text.text = tr("BESTIARY_UNKNOWN_HOW")
		return
	var kind: PackedStringArray = [tr("HUD_TIER_%s" % PlanningCluster.TIER_NAMES[monster.tier])]
	if monster.is_flying():
		kind.append(tr("BESTIARY_FLIES"))
	kind.append(tr("BESTIARY_DEFEATED") % RecordsPage.grouped(achievements.get_tally(Achievements.FOE_KILLS, monster_id)))
	_kind.text = ", ".join(kind)
	for line: Dictionary in PlanningCluster.resist_lines(monster):
		# The card's light colours fade on paper.
		_resists.add_child(_left(line["text"], 16, (line["color"] as Color).darkened(0.55)))
	var hint: String = monster.hint()
	_text.text = hint if hint != "" else tr("BESTIARY_PLAIN")


## The row of a monster (for tests and live checks).
func get_row(monster_id: StringName) -> Button:
	return _rows.get(monster_id)


func get_title() -> String:
	return _title.text


func get_text() -> String:
	return _text.text


func _shelf(all: Array[MonsterResource]) -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = LIST_WIDTH
	_count = TownPanel._label("", 15, TownPanel.PAPER)
	_count.name = "Count"
	column.add_child(_count)
	var scroll := ScrollContainer.new()
	scroll.name = "Shelf"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)
	for monster: MonsterResource in all:
		var row := Button.new()
		row.name = "Monster_%s" % monster.monster_id
		row.custom_minimum_size.y = ROW_HEIGHT
		row.text = monster.display_name if is_known(monster.monster_id) else "?"
		row.add_theme_font_size_override("font_size", 14)
		row.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_PAGE)
		row.pressed.connect(show_monster.bind(monster.monster_id))
		list.add_child(row)
		_rows[monster.monster_id] = row
	return column


func _book() -> Control:
	var book := PanelContainer.new()
	book.name = "Book"
	book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	book.add_theme_stylebox_override("panel", TownPanel._box(TownPanel.PAPER, LorePage.PAPER_EDGE, 3, 12))
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override("separation", 20)
	book.add_child(spread)
	_stage = PanelContainer.new()
	_stage.name = "Picture"
	_stage.custom_minimum_size = PICTURE_SIZE
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.add_theme_stylebox_override("panel", TownPanel._box(TownPanel.PAPER_DARK, LorePage.PAPER_EDGE, 2, 2))
	spread.add_child(_stage)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	spread.add_child(right)
	_title = TownPanel._label("", 20, TownPanel.INK, TownPanel.HEADING_FONT)
	right.add_child(_title)
	_kind = _left("", 14, TownPanel.INK.lightened(0.15))
	right.add_child(_kind)
	_resists = VBoxContainer.new()
	_resists.name = "Resists"
	_resists.add_theme_constant_override("separation", 0)
	right.add_child(_resists)
	_text = _left("", 18, TownPanel.INK)
	_text.name = "Text"
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_text)
	return book


func _left(text: String, font_size: int, color: Color) -> Label:
	var label: Label = TownPanel._label(text, font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


func _picture(monster: MonsterResource) -> Control:
	if UnitModel3D.has_model(monster.monster_id):
		var figure: SubViewportContainer = UnitViewport3D.make_marching_figure(monster.monster_id,
				PICTURE_SIZE - Vector2.ONE * 4.0, LorePage.MARCH_SPEED, monster.is_flying())
		RecordsPage._smooth(figure)
		return figure
	var art: Texture2D = MonsterInstance.MONSTER_TEXTURES.get(monster.monster_id)
	return TownPanel._icon(art, PICTURE_SIZE.y * 0.7) if art != null else _unknown_picture()


func _unknown_picture() -> Control:
	var mark: Label = TownPanel._label("?", 96, Color(TownPanel.INK, 0.25), TownPanel.HEADING_FONT)
	mark.autowrap_mode = TextServer.AUTOWRAP_OFF
	return mark
