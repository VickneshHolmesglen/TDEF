class_name TowerSkinResource
extends Resource

## One look a tower can wear (tower-looks spec 2026-12-28): new colours for its
## stone, wood, metal and cloth, and something lying on top of it. Glowing parts
## and the rank flourishes keep their own colours. Its name is
## TOWER_SKIN_<ID> in strings.csv.

@export var skin_id: StringName = &""
## Mastery points the tower needs before it may wear this.
@export var mastery: int = 0

@export_group("Colours (alpha = how much of the old colour goes)")
@export var stone: Color = Color.TRANSPARENT
@export var wood: Color = Color.TRANSPARENT
@export var metal: Color = Color.TRANSPARENT
@export var cloth: Color = Color.TRANSPARENT

@export_group("On top")
## What lies on every part that faces the sky: moss, snow. Alpha = how much of it.
@export var cover: Color = Color.TRANSPARENT
## Strength of the light that runs up the metal now and then; 0 = none.
@export_range(0.0, 2.0) var glint: float = 0.0


func title() -> String:
	return TranslationServer.translate("TOWER_SKIN_%s" % String(skin_id).to_upper())


## The colour that stands for this look in a small mark.
func swatch() -> Color:
	return Color(cover if cover.a > 0.0 else metal, 1.0)


## The colour for a kit material, by its surface ("rock", "wood", "metal",
## "cloth"); transparent for every other part.
func tint_for(surface: String) -> Color:
	match surface:
		"rock":
			return stone
		"wood":
			return wood
		"metal":
			return metal
		"cloth":
			return cloth
	return Color.TRANSPARENT


## Problems with the data, empty when it is fine.
func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if skin_id == &"":
		errors.append("a tower skin needs an id")
	if mastery <= 0:
		errors.append("%s: mastery must be above 0" % skin_id)
	return errors
