class_name Splinters
extends Node2D

## Bursts of wooden splinters (and stone chips, see stone_share) that fly up, bounce once or twice and fade. Used
## by the caravan (EscortCaravanVisual) and the gates (GateVisual).
##
## Example:
##   var splinters := Splinters.new()
##   add_child(splinters)
##   splinters.scatter(5, 0.6)

const CHIP_SECONDS: float = 0.8
const GRAVITY: float = 620.0
const WOOD: Color = Color(0.55, 0.36, 0.2)
const WOOD_DARK: Color = Color(0.22, 0.13, 0.07)
const STONE: Color = Color(0.74, 0.69, 0.6)
const STONE_DARK: Color = Color(0.3, 0.27, 0.25)

## How much of each burst is stone chips, 0 (all wood) to 1.
var stone_share: float = 0.0

## {"at", "velocity": Vector2, "ground", "size", "spin", "age": float}
var _chips: Array[Dictionary] = []


## Throws `count` splinters in all directions; `strength` 1 is a full burst.
func scatter(count: int, strength: float) -> void:
	for i: int in count:
		var out := Vector2.from_angle(TAU * (i + randf()) / count)
		_chips.append({
			"at": out * 14.0 - Vector2(0.0, 26.0),
			"velocity": (out * randf_range(60.0, 170.0) - Vector2(0.0, randf_range(110.0, 260.0))) * strength,
			"ground": out.y * 26.0 + 6.0,
			"size": randf_range(6.0, 13.0) * maxf(strength, 0.8),
			"spin": randf_range(-11.0, 11.0),
			"age": 0.0,
			"stone": float(i) < count * stone_share,
		})


func _process(delta: float) -> void:
	if _chips.is_empty():
		return
	for i: int in range(_chips.size() - 1, -1, -1):
		var chip: Dictionary = _chips[i]
		chip["age"] += delta
		chip["velocity"].y += GRAVITY * delta
		chip["at"] += chip["velocity"] * delta
		if chip["at"].y > chip["ground"] and chip["velocity"].y > 0.0:
			chip["at"].y = chip["ground"]
			chip["velocity"] *= Vector2(0.5, -0.35)
		if chip["age"] >= CHIP_SECONDS:
			_chips.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for chip: Dictionary in _chips:
		var along: Vector2 = Vector2.from_angle(chip["spin"] * chip["age"]) * chip["size"]
		var fade: float = clampf((CHIP_SECONDS - chip["age"]) / 0.25, 0.0, 1.0)
		if chip["stone"]:
			draw_circle(chip["at"], chip["size"] * 0.5 + 1.5, Color(STONE_DARK, fade))
			draw_circle(chip["at"] - Vector2(0.0, 1.0), chip["size"] * 0.5, Color(STONE, fade))
			continue
		draw_line(chip["at"] - along, chip["at"] + along, Color(WOOD_DARK, fade), 6.0)
		draw_line(chip["at"] - along * 0.85, chip["at"] + along * 0.85, Color(WOOD, fade), 3.5)
