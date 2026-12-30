class_name BuildTileBadge
extends Control

## Small role mark in the corner of a build-palette tile: the tower's element, or
## its archetype when it has none. Many towers share a similar silhouette at tile
## size, so this is what tells Firebolt from Archer. Every role has its own shape
## as well as its own colour, so colour is never the only cue.
##
## Usage: `button.add_child(BuildTileBadge.make(BuildTileBadge.role_of(data)))`

const RADIUS: float = 7.5
const BACK_COLOR: Color = Color(0.05, 0.06, 0.09, 0.92)

var role: String = ""


## Example: role_of(firebolt_turret) -> "fire"; role_of(rally_banner) -> "support".
static func role_of(data: TowerBlueprintData) -> String:
	return data.weapon.element if data.weapon.element != "" else data.foundation.archetype


static func color_of(for_role: String) -> Color:
	return ProjectileVisual.ELEMENT_COLORS.get(for_role, ProjectileVisual.ARCHETYPE_COLORS.get(for_role, Color.WHITE))


static func make(for_role: String) -> BuildTileBadge:
	var badge := BuildTileBadge.new()
	badge.name = "RoleBadge"
	badge.role = for_role
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size = Vector2.ONE * RADIUS * 2.0
	return badge


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var ink: Color = color_of(role).lightened(0.25)
	var batch := ShapeBatch.new()
	batch.circle(c, RADIUS, BACK_COLOR)
	match role:
		"fire":  # flame
			batch.polygon(_points(c, [0, -6, 4, 0, 3, 4, 0, 5, -3, 4, -4, 0, -2, -1]), ink)
		"frost":  # snowflake
			for i: int in 3:
				var arm: Vector2 = Vector2.UP.rotated(PI * i / 3.0) * 5.5
				batch.line(c - arm, c + arm, ink, 1.6)
		"lightning":  # bolt
			batch.polygon(_points(c, [2, -6, -4, 1, -1, 1]), ink)
			batch.polygon(_points(c, [-2, 6, 4, -1, 1, -1]), ink)
		"poison":  # bubbles
			batch.circle(c + Vector2(-2.2, 1.8), 2.9, ink)
			batch.circle(c + Vector2(3.0, 0.4), 2.0, ink)
			batch.circle(c + Vector2(-0.2, -3.8), 1.6, ink)
		"arcane":  # four-point star
			batch.polygon(_points(c, [0, -6, 1.5, -1.5, 6, 0, 1.5, 1.5, 0, 6, -1.5, 1.5, -6, 0, -1.5, -1.5]), ink)
		"support":  # plus
			batch.line(c - Vector2(0.0, 5.0), c + Vector2(0.0, 5.0), ink, 3.0)
			batch.line(c - Vector2(5.0, 0.0), c + Vector2(5.0, 0.0), ink, 3.0)
		"ranged":  # target
			batch.circle(c, 5.2, ink)
			batch.circle(c, 3.7, BACK_COLOR.blend(Color(BACK_COLOR, 1.0)))
			batch.circle(c, 1.6, ink)
		"physical":  # crossed blades
			batch.line(c + Vector2(-4, -4), c + Vector2(4, 4), ink, 2.0)
			batch.line(c + Vector2(4, -4), c + Vector2(-4, 4), ink, 2.0)
		_:  # elemental with no fixed element
			batch.polygon(_points(c, [0, -5, 5, 0, 0, 5, -5, 0]), ink)
	batch.flush(self)


## Flat x, y pairs around `c`.
static func _points(c: Vector2, pairs: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in range(0, pairs.size(), 2):
		points.append(c + Vector2(pairs[i], pairs[i + 1]))
	return points
