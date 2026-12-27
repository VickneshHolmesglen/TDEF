class_name AttackStyle
extends RefCounted

## Attack effects per weapon type (2026-12-08). Sorts a tower's shot into one
## of four looks that ProjectileVisual and AttackBurstVfx draw differently:
##   * arrow:  a thin shaft with a pale streak, a small twang flash, splinters
##   * cannon: a dark iron ball lobbed in an arc, a smoke-ring muzzle blast,
##             a dust burst with flying grit
##   * magic:  a glowing orb in the element colour, a rune ring that opens at
##             the crown, a bright flare with sparks
##   * siege:  a big shot on a high arc, a heavy blast, a shockwave and debris
## Purely cosmetic: nothing here touches damage or flight timing.

const ARROW: StringName = &"arrow"
const CANNON: StringName = &"cannon"
const MAGIC: StringName = &"magic"
const SIEGE: StringName = &"siege"
## Boss towers (2026-12-27): a thrown, spinning axe, and a blow on the ground
## (TowerQuakeEffect draws that one; it has no shot).
const AXE: StringName = &"axe"
const QUAKE: StringName = &"quake"
## A boulder that rolls (TowerBoulderVisual; no shot either), and pale wisps.
const ROLL: StringName = &"roll"
const SPIRIT: StringName = &"spirit"
## An ember moth on the hunt (TowerMothVisual), and a slimy tongue
## (TowerTongueVisual). Neither has a shot.
const MOTH: StringName = &"moth"
const TONGUE: StringName = &"tongue"
## Hatchlings on the run (TowerHatchlingVisual, no shot), and a dark beam that
## ties shadows (ShadowBondVisual).
const BROOD: StringName = &"brood"
const SHADOW: StringName = &"shadow"
## A wall across the road (RoadWallVisual, no shot), and a glowing spore whose
## victims leave toadstools (ToadstoolVisual).
const WALL: StringName = &"wall"
const SPORE: StringName = &"spore"
## A steady ray that heats up (PrismRayVisual), and a stone blade out of a rift
## (RiftStrikeVisual). Neither has a shot.
const RAY: StringName = &"ray"
const RIFT: StringName = &"rift"
const BOSS_FAMILIES: Dictionary[String, StringName] = {
	"headsman": AXE, "maul": QUAKE, "rockslide": ROLL, "wraithwood": SPIRIT, "emberwing": MOTH, "miremaw": TONGUE,
	"broodnest": BROOD, "gloamhart": SHADOW,
	"wardenwall": WALL, "sporecap": SPORE,
	"prismhorn": RAY, "riftsentinel": RIFT,
}

## Physical weapon families that loose arrows rather than shot. Weapon ids
## look like "weap_<family>_t<tier>" (e.g. "weap_archer_t1").
const ARROW_FAMILIES: PackedStringArray = ["archer"]

## Per-style look, in world px and seconds. Burst radii are sized to read at
## the default mission zoom (about 0.6 screen px per world px).
## lob: arc height at mid-flight (BALLISTIC only). head: projectile head size.
## trail_width / trail_color: the flight tail (magic keeps its element colour,
## so its trail_color is unused). muzzle / impact: burst radius.
## debris: chunks thrown by the impact. smoke: puffs in the muzzle/impact.
## life: burst lifetime. flash: burst core colour (magic uses the element).
const PARAMS: Dictionary[StringName, Dictionary] = {
	ARROW: {
		"lob": 6.0, "head": 16.0, "trail_width": 2.0, "trail_color": Color(0.95, 0.92, 0.8, 0.7),
		"muzzle": 10.0, "impact": 14.0, "debris": 4, "smoke": 0, "life": 0.22,
		"flash": Color(1.0, 0.97, 0.85),
	},
	CANNON: {
		"lob": 30.0, "head": 6.0, "trail_width": 3.0, "trail_color": Color(0.55, 0.53, 0.5, 0.55),
		"muzzle": 19.0, "impact": 24.0, "debris": 6, "smoke": 3, "life": 0.4,
		"flash": Color(1.0, 0.78, 0.35),
	},
	MAGIC: {
		"lob": 0.0, "head": 7.5, "trail_width": 3.0, "trail_color": Color.WHITE,
		"muzzle": 16.0, "impact": 22.0, "debris": 6, "smoke": 0, "life": 0.32,
		"flash": Color.WHITE,
	},
	SIEGE: {
		"lob": 55.0, "head": 9.5, "trail_width": 5.0, "trail_color": Color(0.45, 0.42, 0.4, 0.6),
		"muzzle": 28.0, "impact": 38.0, "debris": 9, "smoke": 5, "life": 0.55,
		"flash": Color(1.0, 0.7, 0.3),
	},
	AXE: {
		"lob": 0.0, "head": 17.0, "trail_width": 4.0, "trail_color": Color(0.92, 0.9, 0.85, 0.45),
		"muzzle": 12.0, "impact": 24.0, "debris": 5, "smoke": 0, "life": 0.3,
		"flash": Color(1.0, 0.86, 0.74),
	},
	QUAKE: {
		"lob": 0.0, "head": 0.0, "trail_width": 0.0, "trail_color": Color.WHITE,
		"muzzle": 0.0, "impact": 0.0, "debris": 0, "smoke": 0, "life": 0.3,
		"flash": Color(0.93, 0.85, 0.68),
	},
	ROLL: {
		"lob": 0.0, "head": 0.0, "trail_width": 0.0, "trail_color": Color.WHITE,
		"muzzle": 0.0, "impact": 30.0, "debris": 7, "smoke": 3, "life": 0.4,
		"flash": Color(0.86, 0.78, 0.64),
	},
	SPIRIT: {
		"lob": 0.0, "head": 8.0, "trail_width": 7.0, "trail_color": Color(0.5, 0.95, 0.68, 0.4),
		"muzzle": 12.0, "impact": 18.0, "debris": 4, "smoke": 0, "life": 0.3,
		"flash": Color(0.6, 1.0, 0.76),
	},
	MOTH: {
		"lob": 0.0, "head": 0.0, "trail_width": 0.0, "trail_color": Color.WHITE,
		"muzzle": 0.0, "impact": 22.0, "debris": 6, "smoke": 1, "life": 0.3,
		"flash": Color(1.0, 0.62, 0.24),
	},
	TONGUE: {
		"lob": 0.0, "head": 0.0, "trail_width": 0.0, "trail_color": Color.WHITE,
		"muzzle": 0.0, "impact": 28.0, "debris": 9, "smoke": 0, "life": 0.4,
		"flash": Color(0.62, 0.82, 0.34),
	},
	BROOD: {
		"lob": 0.0, "head": 0.0, "trail_width": 0.0, "trail_color": Color.WHITE,
		"muzzle": 0.0, "impact": 24.0, "debris": 8, "smoke": 0, "life": 0.35,
		"flash": Color(1.0, 0.66, 0.58),
	},
	SHADOW: {
		"lob": 0.0, "head": 0.0, "trail_width": 6.0, "trail_color": Color(0.3, 0.24, 0.55, 0.9),
		"muzzle": 16.0, "impact": 24.0, "debris": 5, "smoke": 2, "life": 0.4,
		"flash": Color(0.62, 0.98, 0.88),
	},
	WALL: {
		"lob": 0.0, "head": 0.0, "trail_width": 0.0, "trail_color": Color.WHITE,
		"muzzle": 0.0, "impact": 30.0, "debris": 9, "smoke": 3, "life": 0.4,
		"flash": Color(0.62, 0.78, 1.0),
	},
	SPORE: {
		"lob": 0.0, "head": 6.0, "trail_width": 4.0, "trail_color": Color(0.7, 0.92, 0.36, 0.6),
		"muzzle": 14.0, "impact": 20.0, "debris": 5, "smoke": 2, "life": 0.35,
		"flash": Color(0.82, 1.0, 0.42),
	},
	RAY: {
		"lob": 0.0, "head": 0.0, "trail_width": 0.0, "trail_color": Color.WHITE,
		"muzzle": 0.0, "impact": 20.0, "debris": 5, "smoke": 0, "life": 0.3,
		"flash": Color(0.6, 0.95, 1.0),
	},
	RIFT: {
		"lob": 0.0, "head": 0.0, "trail_width": 0.0, "trail_color": Color.WHITE,
		"muzzle": 0.0, "impact": 32.0, "debris": 9, "smoke": 3, "life": 0.4,
		"flash": Color(0.66, 0.6, 1.0),
	},
}


## Returns the look for a tower's shot. Elemental weapons are always magic;
## any other tier-4 weapon is siege (matching TowerSystem's is_siege); ranged
## weapons and the arrow families are arrows; every other physical weapon
## fires cannon shot.
## Example: AttackStyle.resolve("physical", 2, "weap_bulwark_t2") -> &"cannon"
static func resolve(archetype: String, tier: int, weapon_id: String = "") -> StringName:
	if BOSS_FAMILIES.has(_family(weapon_id)):
		return BOSS_FAMILIES[_family(weapon_id)]
	if archetype == "elemental":
		return MAGIC
	if tier >= 4 or _family(weapon_id) == "siege":
		return SIEGE
	if archetype == "ranged" or ARROW_FAMILIES.has(_family(weapon_id)):
		return ARROW
	return CANNON


## The PARAMS entry for a style; unknown styles fall back to cannon.
## Example: AttackStyle.params(AttackStyle.SIEGE)["lob"] -> 55.0
static func params(style: StringName) -> Dictionary:
	return PARAMS.get(style, PARAMS[CANNON])


## "weap_archer_t1" -> "archer"; anything else -> "".
static func _family(weapon_id: String) -> String:
	var parts: PackedStringArray = weapon_id.split("_")
	return parts[1] if parts.size() >= 3 and parts[0] == "weap" else ""
