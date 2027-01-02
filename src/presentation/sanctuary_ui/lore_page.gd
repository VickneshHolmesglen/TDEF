class_name LorePage
extends HBoxContainer

## The Encyclopedia tab of the Hall of Deeds (map-lore spec 2026-12-28): the
## twelve maps on the left, an open book on the right with the picked map's three
## pages (the place, its boss, the Wardens' log). A page still to be found says
## what finds it. HallOfDeedsPanel owns the page and fills it each time the tab
## is shown.
##
## Example:
##   var page := LorePage.new()
##   column.add_child(page)
##   page.fill()

## An unread page was opened.
signal page_read

const PAGE_HEIGHT: float = 332.0
## As wide as the achievement cards, so the panel keeps its size.
const PAGE_WIDTH: float = HallOfDeedsPanel.CARD_SIZE.x * HallOfDeedsPanel.COLUMNS + 12.0
const COLUMNS: int = 3
const TILE_SIZE: Vector2 = Vector2(76, 78)
const TILE_PICTURE_SIZE: Vector2 = Vector2(60, 46)
const PIP_RADIUS: float = 4.0
const PICTURE_SIZE: Vector2 = Vector2(258, 214)
const PAGE_BUTTON_SIZE: Vector2 = Vector2(82, 34)
const MARCH_SPEED: float = 26.0
const PAPER_EDGE: Color = Color(0.62, 0.5, 0.33)
const NEW_MARK: Color = Color(0.86, 0.27, 0.16)
## A map with no page found yet stays in the shade.
const UNKNOWN_SHADE: Color = Color(0.42, 0.4, 0.46)
const FADE_SECONDS: float = 0.25
const COUNTRY: Texture2D = preload("res://assets/art/campaign_map/campaign_map.png")
## Width of the country shown around a map, as a share of the painting.
const COUNTRY_SHARE: float = 0.27
const TILE_COUNTRY_SHARE: float = 0.15
const TRAIL_DASH: float = 6.0

## Defaults to the GAchievements autoload.
var achievements: Achievements = null
## Defaults to the GEncyclopedia autoload.
var encyclopedia: Encyclopedia = null

var _maps: Dictionary[String, MissionEntry] = {}
var _picked: String = ""
var _page: MapLore.Page = MapLore.Page.PLACE
var _tiles: Dictionary[String, Button] = {}
var _page_buttons: Array[Button] = []
var _map_label: Label = null
var _stage: PanelContainer = null
var _title: Label = null
var _text: Label = null


func _init() -> void:
	name = "LorePage"
	custom_minimum_size = Vector2(PAGE_WIDTH, PAGE_HEIGHT)
	add_theme_constant_override("separation", 12)


func _ready() -> void:
	if achievements == null:
		achievements = GAchievements
	if encyclopedia == null:
		encyclopedia = GEncyclopedia


## Drops everything; the boss's 3D picture stops rendering.
func clear() -> void:
	_tiles.clear()
	_page_buttons.clear()
	_map_label = null
	_stage = null
	_title = null
	_text = null
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()


## Builds the page and opens the first unread story, else the one last read.
func fill() -> void:
	clear()
	_maps.clear()
	var grid := GridContainer.new()
	grid.name = "Shelf"
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	add_child(grid)
	for entry: MissionEntry in MapLore.maps():
		_maps[entry.mission_id] = entry
		grid.add_child(_tile(entry))
	add_child(_book())
	if not _maps.has(_picked):
		_picked = _maps.keys()[0]
	var unread: Array[String] = encyclopedia.get_unread()
	for mission_id: String in _maps:
		for page: int in MapLore.Page.values():
			if unread.has(MapLore.page_id(mission_id, page)):
				show_page(mission_id, page)
				return
	show_page(_picked, _page)


## Turns the book to one page of a map and marks it as read.
func show_page(mission_id: String, page: MapLore.Page) -> void:
	_picked = mission_id
	_page = page
	var entry: MissionEntry = _maps[mission_id]
	var entry_id: String = MapLore.page_id(mission_id, page)
	var found: bool = encyclopedia.is_discovered(MapLore.CATEGORY, entry_id)
	for id: String in _tiles:
		TowerLooksPage._mark(_tiles[id], id == mission_id)
	_map_label.text = entry.display_name
	for child: Node in _stage.get_children():
		_stage.remove_child(child)
		child.queue_free()
	_stage.add_child(_picture(entry, page) if found else _unknown_picture())
	_title.text = MapLore.title(entry_id) if found else tr("LORE_UNKNOWN")
	_text.text = MapLore.text(entry_id) if found else MapLore.how(entry, page)
	_text.modulate.a = 1.0 if found else 0.7
	if not ReduceMotion.enabled():
		for part: Control in [_stage, _title.get_parent()]:
			part.create_tween().tween_property(part, "modulate:a", 1.0, FADE_SECONDS).from(0.0)
	if encyclopedia.get_unread().has(entry_id):
		encyclopedia.mark_read(entry_id)
		page_read.emit()
	for i: int in _page_buttons.size():
		TowerLooksPage._mark(_page_buttons[i], i == page)
		(_page_buttons[i].get_node(^"Mark") as Control).queue_redraw()
	for tile: Button in _tiles.values():
		(tile.get_node(^"Mark") as Control).queue_redraw()


## The button of a map (for tests and live checks).
func get_map_button(mission_id: String) -> Button:
	return _tiles.get(mission_id)


## The button of a page of the open map (for tests and live checks).
func get_page_button(page: MapLore.Page) -> Button:
	return _page_buttons[page]


## Opens the first unread page of the map, else its first.
func _on_map_pressed(mission_id: String) -> void:
	for page: int in MapLore.Page.values():
		if encyclopedia.get_unread().has(MapLore.page_id(mission_id, page)):
			show_page(mission_id, page)
			return
	show_page(mission_id, MapLore.Page.PLACE)


func _tile(entry: MissionEntry) -> Button:
	var tile := Button.new()
	tile.name = "Map_%s" % entry.mission_id
	tile.custom_minimum_size = TILE_SIZE
	tile.tooltip_text = entry.display_name
	tile.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_PAGE)
	tile.pressed.connect(_on_map_pressed.bind(entry.mission_id))
	var icon: TextureRect = _country(_country_region(entry, TILE_COUNTRY_SHARE, TILE_PICTURE_SIZE))
	tile.add_child(icon)
	icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	icon.offset_left = -TILE_PICTURE_SIZE.x * 0.5
	icon.offset_right = TILE_PICTURE_SIZE.x * 0.5
	icon.offset_top = 8.0
	icon.offset_bottom = 8.0 + TILE_PICTURE_SIZE.y
	if not MapLore.Page.values().any(func(page: int) -> bool: return _is_found(entry.mission_id, page)):
		icon.modulate = UNKNOWN_SHADE
	var mark: Control = _mark_layer(tile)
	mark.draw.connect(_draw_tile_marks.bind(mark, entry.mission_id))
	_tiles[entry.mission_id] = tile
	return tile


func _is_found(mission_id: String, page: MapLore.Page) -> bool:
	return encyclopedia.is_discovered(MapLore.CATEGORY, MapLore.page_id(mission_id, page))


## A dot per page: dark while it is missing, gold once found, red while unread.
func _draw_tile_marks(mark: Control, mission_id: String) -> void:
	var unread: Array[String] = encyclopedia.get_unread()
	for page: int in MapLore.Page.values():
		var at := Vector2(mark.size.x * 0.5 + (page - 1) * PIP_RADIUS * 3.2, mark.size.y - 13.0)
		var color: Color = TowerLooksPage.NO_PIP
		if unread.has(MapLore.page_id(mission_id, page)):
			color = NEW_MARK
		elif _is_found(mission_id, page):
			color = HallOfDeedsPanel.METAL_TEXT
		mark.draw_circle(at, PIP_RADIUS + 1.0, TownPanel.INK)
		mark.draw_circle(at, PIP_RADIUS, color, true)


## An overlay for marks that lets the mouse through.
func _mark_layer(button: Button) -> Control:
	var mark := Control.new()
	mark.name = "Mark"
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return mark


## Two paper pages: picture and page buttons left, the story right.
func _book() -> Control:
	var book := PanelContainer.new()
	book.name = "Book"
	book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	book.add_theme_stylebox_override("panel", TownPanel._box(TownPanel.PAPER, PAPER_EDGE, 3, 12))
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override("separation", 26)
	book.add_child(spread)
	spread.draw.connect(func() -> void:  # the fold between the pages
			for i: int in 5:
				spread.draw_rect(Rect2(PICTURE_SIZE.x + 13.0 - (5 - i) * 2.0, -9.0, (5 - i) * 4.0, spread.size.y + 18.0),
						Color(PAPER_EDGE, 0.09)))
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	spread.add_child(left)
	_map_label = TownPanel._label("", 18, TownPanel.INK, TownPanel.HEADING_FONT)
	_map_label.name = "MapName"
	left.add_child(_map_label)
	_stage = PanelContainer.new()
	_stage.name = "Picture"
	_stage.custom_minimum_size = PICTURE_SIZE
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.add_theme_stylebox_override("panel", TownPanel._box(TownPanel.PAPER_DARK, PAPER_EDGE, 2, 2))
	left.add_child(_stage)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	left.add_child(row)
	for page: int in MapLore.Page.values():
		row.add_child(_page_button(page))
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	spread.add_child(right)
	_title = TownPanel._label("", 20, TownPanel.INK, TownPanel.HEADING_FONT)
	_title.name = "Title"
	right.add_child(_title)
	_text = TownPanel._label("", 18, TownPanel.INK)
	_text.name = "Text"
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_text)
	return book


func _page_button(page: MapLore.Page) -> Button:
	var button := Button.new()
	button.name = "Page_%s" % MapLore.PAGE_NAMES[page]
	button.text = tr("LORE_PAGE_%s" % MapLore.PAGE_NAMES[page].to_upper())
	button.custom_minimum_size = PAGE_BUTTON_SIZE
	button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_PAGE)
	button.pressed.connect(func() -> void: show_page(_picked, page))
	var mark: Control = _mark_layer(button)
	mark.draw.connect(func() -> void:
			if encyclopedia.get_unread().has(MapLore.page_id(_picked, page)):
				mark.draw_circle(Vector2(mark.size.x - 8.0, 8.0), 6.0, TownPanel.INK)
				mark.draw_circle(Vector2(mark.size.x - 8.0, 8.0), 5.0, NEW_MARK, true))
	_page_buttons.append(button)
	return button


func _picture(entry: MissionEntry, page: MapLore.Page) -> Control:
	match page:
		MapLore.Page.PLACE:
			return _place_picture(entry)
		MapLore.Page.LOG:
			return _retreat_picture(entry)
	var boss: StringName = BossTrophies.new(achievements, encyclopedia.mission_select).boss_of(entry.mission_id)
	if not UnitModel3D.has_model(boss):
		return _unknown_picture()
	var flying: bool = GGameDataRegistry.get_monster_resource(boss).movement_type == "flying"
	var figure: SubViewportContainer = UnitViewport3D.make_marching_figure(boss, PICTURE_SIZE - Vector2.ONE * 4.0, MARCH_SPEED, flying)
	RecordsPage._smooth(figure)
	return figure


## The painted country around the map, with a cross on the spot.
func _place_picture(entry: MissionEntry) -> Control:
	var region: Rect2 = _country_region(entry, COUNTRY_SHARE, PICTURE_SIZE)
	var view: TextureRect = _country(region)
	var spot: Vector2 = (entry.map_position * COUNTRY.get_size() - region.position) / region.size
	view.draw.connect(func() -> void: _draw_cross(view, spot * view.size, 9.0))
	return view


## The whole valley, with the way the Wardens had come by the day of this log:
## from the last map, the gate, back to this one.
func _retreat_picture(entry: MissionEntry) -> Control:
	var view: TextureRect = _country(Rect2(Vector2.ZERO, COUNTRY.get_size()))
	var posts: Array[MissionEntry] = MapLore.maps()
	view.draw.connect(func() -> void:
			for i: int in range(posts.size() - 1, 0, -1):
				if posts[i].campaign_order <= entry.campaign_order:
					break
				var from: Vector2 = posts[i].map_position * view.size
				var to: Vector2 = posts[i - 1].map_position * view.size
				view.draw_dashed_line(from, to, TownPanel.INK, 5.0, TRAIL_DASH, true, true)
				view.draw_dashed_line(from, to, TownPanel.PAPER, 2.5, TRAIL_DASH, true, true)
				view.draw_circle(from, 4.5, TownPanel.INK, true, -1.0, true)
				view.draw_circle(from, 3.0, TownPanel.PAPER, true, -1.0, true)
			_draw_cross(view, entry.map_position * view.size, 6.0))
	return view


func _draw_cross(view: Control, at: Vector2, reach: float) -> void:
	for stroke: Array in [[TownPanel.INK, reach], [NEW_MARK, reach * 0.55]]:
		view.draw_line(at - Vector2(reach, reach), at + Vector2(reach, reach), stroke[0], stroke[1], true)
		view.draw_line(at - Vector2(reach, -reach), at + Vector2(reach, -reach), stroke[0], stroke[1], true)


## The part of the painting around a map: `share` of its width, shaped like `shape`.
func _country_region(entry: MissionEntry, share: float, shape: Vector2) -> Rect2:
	var art_size: Vector2 = COUNTRY.get_size()
	var region_size: Vector2 = shape * (art_size.x * share / shape.x)
	return Rect2((entry.map_position * art_size - region_size * 0.5).clamp(Vector2.ZERO, art_size - region_size), region_size)


func _country(region: Rect2) -> TextureRect:
	var crop := AtlasTexture.new()
	crop.atlas = COUNTRY
	crop.region = region
	var view := TextureRect.new()
	view.texture = crop
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return view


func _unknown_picture() -> Control:
	var mark: Label = TownPanel._label("?", 96, Color(TownPanel.INK, 0.25), TownPanel.HEADING_FONT)
	mark.autowrap_mode = TextServer.AUTOWRAP_OFF
	return mark
