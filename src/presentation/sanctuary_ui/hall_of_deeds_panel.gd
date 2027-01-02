class_name HallOfDeedsPanel
extends TownPanel

## The achievements, shown in the Castle's hall (achievements spec 2026-12-26):
## four tabs of six to eight, each with its medal, what the next one asks for and how far
## along it is. One button pays every medal that waits. A fifth tab holds the
## lifetime numbers (RecordsPage, records spec 2026-12-27), a sixth the looks
## towers have earned (TowerLooksPage, tower-looks spec 2026-12-28), a seventh
## the maps' stories (LorePage, map-lore spec 2026-12-28), an eighth the monsters
## met so far (BestiaryPage, 2027-01-02), a ninth the runes, recipes, creatures and skills
## found (DiscoveriesPage, 2027-01-02).
##
## Example:
##   var panel := HallOfDeedsPanel.new()
##   diorama.add_child(panel)
##   panel.open()

const STONE: Color = Color(0.2, 0.2, 0.32)
const STONE_EDGE: Color = Color(0.72, 0.56, 0.28)
const CARD_SIZE: Vector2 = Vector2(400, 104)
## A tab with more than ROOMY_CARDS gets these, four rows in the space of three.
const SLIM_CARD_SIZE: Vector2 = Vector2(400, 80)
const SLIM_MEDAL_ZOOM: float = 0.84
const SLIM_ROW_GAP: int = 4
const ROW_GAP: int = 10
const ROOMY_CARDS: int = 6
const FAINT_PAPER: Color = Color(0.76, 0.72, 0.65)
const METAL_TEXT: Color = Color(1.0, 0.86, 0.5)
const BAR_FILL: Color = Color(0.93, 0.7, 0.3)
const BAR_FULL: Color = Color(0.55, 0.76, 0.38)
const COLUMNS: int = 2
const BOTTOM_HEIGHT: float = 34.0
const STRIKE_GAP_SECONDS: float = 0.08
const TAB_FONT_SIZE: int = 14
const TAB_KEYS: Array[String] = ["ACHV_TAB_BATTLE", "ACHV_TAB_HERO", "ACHV_TAB_CAMPAIGN", "ACHV_TAB_SANCTUARY"]
## The tabs after the categories.
const RECORDS_TAB: int = 4
const TOWERS_TAB: int = 5
const LORE_TAB: int = 6
const BESTIARY_TAB: int = 7
const DISCOVERIES_TAB: int = 8
const PAGE_KEYS: Dictionary[int, String] = {RECORDS_TAB: "RECORDS_TAB", TOWERS_TAB: "TOWER_SKIN_TAB", LORE_TAB: "LORE_TAB",
		BESTIARY_TAB: "BESTIARY_TAB", DISCOVERIES_TAB: "DISCOVERY_TAB"}

## Defaults to the GAchievements autoload.
var achievements: Achievements = null

var _category: int = AchievementResource.Category.BATTLE
var _tabs: Array[Button] = []
var _grid: GridContainer = null
var _records: RecordsPage = null
var _looks: TowerLooksPage = null
var _lore: LorePage = null
var _bestiary: BestiaryPage = null
var _discoveries: DiscoveriesPage = null
var _count_label: Label = null
var _hint: Label = null
var _collect_button: Button = null


func _ready() -> void:
	name = "HallOfDeedsPanel"
	if achievements == null:
		achievements = GAchievements
	super._ready()


## Opens at the first tab with a medal to collect, else at an unread story.
func open() -> void:
	if not GEncyclopedia.get_unread().is_empty():
		_category = LORE_TAB
	for category: int in TAB_KEYS.size():
		if achievements.waiting_count(category) > 0:
			_category = category
			break
	super.open()


func _build() -> void:
	var column: VBoxContainer = _build_frame(tr("ACHV_HALL_NAME"), STONE, STONE_EDGE)
	_count_label = _label("", 18, METAL_TEXT, HEADING_FONT)
	_count_label.name = "MedalCount"
	_count_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	column.get_node(^"Top").add_child(_count_label)
	column.get_node(^"Top").move_child(_count_label, 1)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 5)
	column.add_child(tabs)
	for category: int in TAB_KEYS.size() + PAGE_KEYS.size():
		var tab := Button.new()
		tab.name = "Tab%d" % category
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", TAB_FONT_SIZE)
		tab.pressed.connect(show_category.bind(category))
		tabs.add_child(tab)
		_tabs.append(tab)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 12)
	column.add_child(_grid)
	_records = RecordsPage.new()
	_records.achievements = achievements
	column.add_child(_records)
	_looks = TowerLooksPage.new()
	_looks.achievements = achievements
	column.add_child(_looks)
	_lore = LorePage.new()
	_lore.achievements = achievements
	_lore.page_read.connect(_refresh_tabs)
	column.add_child(_lore)
	_bestiary = BestiaryPage.new()
	_bestiary.achievements = achievements
	column.add_child(_bestiary)
	_discoveries = DiscoveriesPage.new()
	column.add_child(_discoveries)
	var bottom := HBoxContainer.new()
	bottom.custom_minimum_size.y = BOTTOM_HEIGHT  # the panel keeps its place when Collect goes
	bottom.add_theme_constant_override("separation", 16)
	column.add_child(bottom)
	_hint = _label("", 14, PAPER)
	_hint.name = "Hint"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_hint)
	_collect_button = Button.new()
	_collect_button.name = "CollectButton"
	_collect_button.icon = BountyPanel.GOLD_ICON
	_collect_button.add_theme_constant_override("icon_max_width", 24)
	_collect_button.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button(&"active"))
	_collect_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_NONE)  # achievements_collected has its own
	_collect_button.pressed.connect(_on_collect_pressed)
	bottom.add_child(_collect_button)


## Switches to one of the tabs (an AchievementResource.Category, or a key of PAGE_KEYS).
func show_category(category: int) -> void:
	if _tabs[_category].has_focus():  # the frame goes along
		_tabs[category].grab_focus()
	_category = category
	_refresh()


func _refresh() -> void:
	_clear()
	var catalog: AchievementCatalog = achievements.get_catalog()
	_count_label.text = tr("ACHV_MEDAL_TOTAL") % [achievements.medal_count(), catalog.achievements.size() * Achievements.MEDAL_COUNT]
	_grid.visible = not PAGE_KEYS.has(_category)
	_records.visible = _category == RECORDS_TAB
	_looks.visible = _category == TOWERS_TAB
	_lore.visible = _category == LORE_TAB
	_bestiary.visible = _category == BESTIARY_TAB
	_discoveries.visible = _category == DISCOVERIES_TAB
	if _category == RECORDS_TAB:
		_records.fill()
		_hint.text = tr("RECORDS_HINT")
	elif _category == TOWERS_TAB:
		_looks.fill()
		_hint.text = tr("TOWER_SKIN_HINT")
	elif _category == LORE_TAB:
		_lore.fill()
		_hint.text = tr("LORE_HINT")
	elif _category == BESTIARY_TAB:
		_bestiary.fill()
		_hint.text = tr("BESTIARY_HINT")
	elif _category == DISCOVERIES_TAB:
		_discoveries.fill()
		_hint.text = tr("DISCOVERY_HINT")
	else:
		var shown: Array[AchievementResource] = catalog.in_category(_category as AchievementResource.Category)
		var slim: bool = shown.size() > ROOMY_CARDS
		_grid.add_theme_constant_override("v_separation", SLIM_ROW_GAP if slim else ROW_GAP)
		for achievement: AchievementResource in shown:
			_grid.add_child(_card(achievement, slim))
		_hint.text = tr("ACHV_MEDAL_PAY") % Array(catalog.medal_gold)
	var gold: int = achievements.waiting_gold()
	_collect_button.visible = gold > 0
	_collect_button.text = tr("ACHV_COLLECT") % gold
	_refresh_tabs()


## Marks the open tab and counts what waits behind each.
func _refresh_tabs() -> void:
	for category: int in _tabs.size():
		var waiting: int = GEncyclopedia.get_unread().size() if category == LORE_TAB else achievements.waiting_count(category)
		_tabs[category].text = tr(PAGE_KEYS[category] if PAGE_KEYS.has(category) else TAB_KEYS[category]) + (" (%d)" % waiting if waiting > 0 else "")
		for state: String in ["normal", "hover"]:
			if category == _category:
				_tabs[category].add_theme_stylebox_override(state, ShellChromeStyle.skin_button(&"active"))
			else:
				_tabs[category].remove_theme_stylebox_override(state)


func _clear() -> void:
	for card: Node in _grid.get_children():
		_grid.remove_child(card)
		card.queue_free()
	_records.clear()
	_looks.clear()
	_lore.clear()
	_bestiary.clear()
	_discoveries.clear()


func _card(achievement: AchievementResource, slim: bool) -> Control:
	var medals: int = achievements.get_medals(achievement)
	var waiting: bool = medals > achievements.get_collected(achievement)
	var complete: bool = medals == Achievements.MEDAL_COUNT
	var card := PanelContainer.new()
	card.name = "Card_%s" % achievement.achievement_id
	card.custom_minimum_size = SLIM_CARD_SIZE if slim else CARD_SIZE
	var box: StyleBoxFlat = _box(PAPER if medals > 0 else FAINT_PAPER,
			METAL_TEXT if waiting else PAPER_DARK.darkened(0.25), 4 if waiting else 2, 8)
	if slim:
		box.content_margin_top = 4
		box.content_margin_bottom = 4
	card.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var medal := AchievementMedal.new()
	medal.name = "Medal"
	medal.setup(load(achievement.icon_path) as Texture2D, medals, SLIM_MEDAL_ZOOM if slim else 1.0)
	row.add_child(medal)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 2)
	row.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	var title: Label = _left_label(achievement.title(), 18)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	heading.add_child(_pips(medals))
	var task: Label = _left_label(achievement.task(medals), 14)
	task.name = "Task"
	task.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(task)
	column.add_child(_progress_bar(achievement, medals, complete))
	return card


func _left_label(text: String, font_size: int) -> Label:
	var label: Label = _label(text, font_size, INK)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


## Three small discs: which medals are won.
func _pips(medals: int) -> Control:
	var pips := Control.new()
	pips.custom_minimum_size = Vector2(52, 20)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pips.draw.connect(func() -> void:
			for i: int in Achievements.MEDAL_COUNT:
				var at := Vector2(10.0 + 16.0 * i, 12.0)
				pips.draw_circle(at, 6.5, INK.lightened(0.15))
				pips.draw_circle(at, 5.0, AchievementMedal.metal(i + 1) if i < medals else FAINT_PAPER.darkened(0.2)))
	return pips


func _progress_bar(achievement: AchievementResource, medals: int, complete: bool) -> ProgressBar:
	var total: int = achievements.get_total(achievement.counts)
	var target: int = achievement.targets[mini(medals, Achievements.MEDAL_COUNT - 1)]
	var bar := ProgressBar.new()
	bar.name = "Progress"
	bar.max_value = target
	bar.value = target if complete else total
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 20)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", _box(PAPER_DARK.darkened(0.08), INK.lightened(0.25), 1, 0))
	bar.add_theme_stylebox_override("fill", _box(BAR_FULL if complete else BAR_FILL, INK.lightened(0.25), 1, 0))
	var count: Label = _label(tr("ACHV_COMPLETE") if complete else tr("BOUNTY_PROGRESS") % [total, target], 13, INK)
	count.name = "Count"
	bar.add_child(count)
	count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return bar


## Pays everything; the medals of the open tab that were just paid drop in one
## after the other.
func _on_collect_pressed() -> void:
	var fresh: Array[String] = []
	for achievement: AchievementResource in achievements.get_catalog().in_category(_category as AchievementResource.Category):
		if achievements.get_medals(achievement) > achievements.get_collected(achievement):
			fresh.append("Card_%s" % achievement.achievement_id)
	achievements.collect_all()
	_refresh()
	_focus_first()
	for i: int in fresh.size():
		(_grid.get_node(fresh[i]).find_child("Medal", true, false) as AchievementMedal).strike(i * STRIKE_GAP_SECONDS)


## Keyboard and gamepad start at Collect while something waits, else at the
## open tab.
func _focus_first() -> void:
	(_collect_button if _collect_button.visible else _tabs[_category]).grab_focus()


## The Collect button (for tests and live checks).
func get_collect_button() -> Button:
	return _collect_button
