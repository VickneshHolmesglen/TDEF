class_name RuneSocketRow
extends Control

## The rune sockets of one item as a row of small cut stones: a glowing amber
## one per imbued rune, a dark empty setting per free socket. Counting the
## stones is the message (equipment-forge.md: marks are added, never made
## brighter), so it reads without colour. Hidden for items without sockets.
##
## Example:
##     var row := RuneSocketRow.new()
##     tile.add_child(row)
##     row.show_contents(GInventory.get_equipped_item("helmet"))

const STONE_SIZE: Vector2 = Vector2(9.0, 11.0)
const GAP: float = 3.0
const AMBER: Color = Color(0.96, 0.62, 0.16)
const LIT: Color = Color(1.0, 0.90, 0.62)
const SHADE: Color = Color(0.62, 0.32, 0.05)
const SETTING: Color = Color(0.05, 0.05, 0.08, 0.92)
const EMPTY_RIM: Color = Color(0.60, 0.62, 0.70, 0.85)
const HALO_RADIUS: float = 9.0
const BREATH_SPEED: float = 2.2

## Sockets on the item, and how many of them hold a rune.
var total: int = 0
var filled: int = 0


func _init() -> void:
	name = "RuneSockets"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = STONE_SIZE.y + 2.0
	set_sockets(0, 0)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


## Shows the sockets of an item (Inventory.get_slot_contents() shape); an
## empty Dictionary hides the row.
func show_contents(contents: Dictionary) -> void:
	set_sockets((contents.get("imbued_runes", []) as Array).size(), int(contents.get("rune_slot_count", 0)))


## Shows `runes` glowing stones in `sockets` settings.
## Example: `row.set_sockets(1, 2)`  # one rune, one free socket
func set_sockets(runes: int, sockets: int) -> void:
	filled = runes
	total = maxi(sockets, runes)
	visible = total > 0
	set_process(filled > 0 and not ReduceMotion.enabled())
	queue_redraw()


## Width the row needs for its stones.
func row_width() -> float:
	return float(total) * STONE_SIZE.x + float(maxi(total - 1, 0)) * GAP


func _draw() -> void:
	var x: float = (size.x - row_width() + STONE_SIZE.x) / 2.0
	var time: float = float(Time.get_ticks_msec()) / 1000.0 if is_processing() else 0.0
	for i: int in total:
		var centre := Vector2(x + float(i) * (STONE_SIZE.x + GAP), size.y / 2.0)
		if i < filled:
			_draw_rune(centre, 0.5 + 0.5 * sin(time * BREATH_SPEED + float(i) * 1.3))
		else:
			_draw_setting(centre)


func _draw_rune(centre: Vector2, breath: float) -> void:
	for ring: int in 3:
		draw_circle(centre, HALO_RADIUS - float(ring) * 1.8, Color(AMBER, 0.13 + 0.10 * breath))
	draw_colored_polygon(_stone(centre, 1.0), Color(0.05, 0.03, 0.02))
	var half: Vector2 = STONE_SIZE / 2.0 - Vector2.ONE
	var top := centre + Vector2(0.0, -half.y)
	var bottom := centre + Vector2(0.0, half.y)
	var left := centre + Vector2(-half.x, 0.0)
	var right := centre + Vector2(half.x, 0.0)
	draw_colored_polygon(PackedVector2Array([top, centre, left]), LIT)
	draw_colored_polygon(PackedVector2Array([top, right, centre]), AMBER.lerp(LIT, 0.25 + 0.35 * breath))
	draw_colored_polygon(PackedVector2Array([left, centre, bottom]), AMBER)
	draw_colored_polygon(PackedVector2Array([centre, right, bottom]), SHADE)


func _draw_setting(centre: Vector2) -> void:
	var points: PackedVector2Array = _stone(centre, 0.0)
	draw_colored_polygon(points, SETTING)
	points.append(points[0])
	draw_polyline(points, EMPTY_RIM, 1.0, true)


## Corners of a stone's diamond, `grow` px larger on every side.
func _stone(centre: Vector2, grow: float) -> PackedVector2Array:
	var half: Vector2 = STONE_SIZE / 2.0 + Vector2(grow, grow) - Vector2(0.5, 0.5)
	return PackedVector2Array([centre + Vector2(0.0, -half.y), centre + Vector2(half.x, 0.0),
			centre + Vector2(0.0, half.y), centre + Vector2(-half.x, 0.0)])
