class_name UltimateComboTable
extends Resource

## Maps a 4-active-skill combo to its resulting Ultimate. TD-hero-002.
## Schema: design/gdd/hero.md Rule 9/10 (Story 007, ADR-0010).
##
## Single-resource table, mirroring TowerPerkRegistry's pattern (one .tres file
## for the whole table, not one file per entry — there is no natural per-entry
## identity the way MonsterResource/SkillResource have monster_id/skill_id).
##
## ADR-0030 correction (Epic 08, Story 003, 2026-07-19): `combos` (below) was
## TD-hero-002's original combo-key-lookup derivation mechanism, read
## directly by Hero itself. ADR-0030 supersedes this — Hero Skill Build
## (Autoload #13) now owns Ultimate derivation entirely via a pure
## category-profile -> shape -> Ultimate-ID pipeline, never reading this
## table's `combos` field. `combos` is retained for schema-completeness/any
## future tooling but is no longer read by any production code path.
## `ultimate_cooldowns` (below) is unaffected — Ultimate cooldown remains
## content data keyed by ultimate_id, unrelated to how the ID is derived.
##
## combos[key] = ultimate_id: StringName
##   key = comma-joined, alphabetically-sorted 4 skill-id Strings — historical
##   format from the now-superseded derivation mechanism (see above).
##
## ultimate_cooldowns[ultimate_id: String] = cooldown: float — GDD Rule 10:
## "The Ultimate has its own cooldown defined by its data entry." Keyed
## separately from combos (not nested inside it) since multiple combo keys
## could in principle resolve to the same ultimate_id, and cooldown is a
## property of the Ultimate itself, not of any one combo. TD-hero-003.
## NOTE (Rule 12 scope): CDR does NOT apply to Ultimate cooldown — Rule 12's
## `effective_cooldown = base x (1 - CDR)` formula is explicitly scoped to
## "active skill cooldowns" only. Hero._on_hero_ultimate_activated() uses this
## raw value directly, unlike activate_skill()'s CDR-adjusted cooldown.
##
## Untyped Dictionary exports (not Dictionary[String, StringName]) — matches
## TowerPerkRegistry's own convention, avoiding the empty-typed-dictionary-literal
## engine quirk documented in hero.gd's own field doc comments.
##
## Usage:
##   var table: UltimateComboTable = GGameDataRegistry.get_ultimate_combo_table()
##   var ultimate_id: StringName = table.get_ultimate_for_combo(key)
##   var cooldown: float = table.get_cooldown_for_ultimate(ultimate_id)

@export var combos: Dictionary = {}
@export var ultimate_cooldowns: Dictionary = {}

## What an Ultimate does (2026-12-23, GDD hero.md Rule 10a). Its ID names its
## shape and its skill categories ("elemental_ascendant", "physical_support_fusion",
## "convergence" = all four), so 5 shapes and 4 riders cover all 19 of them.
## shapes[shape] = {"power": skill power coefficient, "radius_cells": reach,
## "rider_scale": multiplier on the riders' strength}.
@export var shapes: Dictionary = {}
## riders[category]: what each category adds. physical {"stun_s"}, ranged
## {"mark_bonus", "mark_s"}, elemental {"burn_share", "burn_s"}, support {"heal_share"}.
@export var riders: Dictionary = {}

const CATEGORIES: Array[String] = ["physical", "ranged", "elemental", "support"]
const CONVERGENCE: String = "convergence"
## Damage type of the blast, by the Ultimate's first category.
const DAMAGE_TYPES: Dictionary = {
	"physical": "physical", "ranged": "physical", "elemental": "fire", "support": "arcane",
}


## The skill categories an Ultimate ID is made of, in ID order.
## Example: categories_of(&"physical_support_fusion") -> ["physical", "support"]
static func categories_of(ultimate_id: StringName) -> Array[String]:
	if String(ultimate_id) == CONVERGENCE:
		return CATEGORIES.duplicate()
	var found: Array[String] = []
	for part: String in String(ultimate_id).split("_"):
		if CATEGORIES.has(part):
			found.append(part)
	return found


## The player-facing name of an Ultimate.
## Example: display_name(&"elemental_ascendant") -> "Worldfire"
static func display_name(ultimate_id: StringName) -> String:
	var key: String = "ULTIMATE_%s" % String(ultimate_id).to_upper()
	var text: String = TranslationServer.translate(key)
	return String(ultimate_id).capitalize() if text == key else text


## The resolved effect of an Ultimate, or {} for an unknown ID:
## {"power", "radius_cells", "rider_scale", "damage_type", "categories"}.
## Example: get_effect(&"convergence")["radius_cells"] -> 4.5
func get_effect(ultimate_id: StringName) -> Dictionary:
	var shape: Variant = shapes.get(String(ultimate_id).get_slice("_", String(ultimate_id).get_slice_count("_") - 1))
	var categories: Array[String] = categories_of(ultimate_id)
	if not shape is Dictionary or categories.is_empty():
		return {}
	var effect: Dictionary = (shape as Dictionary).duplicate()
	effect["categories"] = categories
	effect["damage_type"] = "arcane" if String(ultimate_id) == CONVERGENCE else DAMAGE_TYPES[categories[0]]
	return effect


## One rider number with the shape's scale applied, 0.0 if this Ultimate's
## categories do not include `category`. Durations of marks and burns are
## passed through get_rider_seconds() instead: they never scale.
## Example: get_rider(&"physical_ascendant", "physical", "stun_s") -> 2.25
func get_rider(ultimate_id: StringName, category: String, field: String) -> float:
	var effect: Dictionary = get_effect(ultimate_id)
	if effect.is_empty() or not (effect["categories"] as Array).has(category):
		return 0.0
	return float((riders.get(category, {}) as Dictionary).get(field, 0.0)) * float(effect["rider_scale"])


## A rider's fixed duration in seconds. Example: get_rider_seconds("ranged", "mark_s") -> 6.0
func get_rider_seconds(category: String, field: String) -> float:
	return float((riders.get(category, {}) as Dictionary).get(field, 0.0))


## One sentence on what an Ultimate does, for tooltips. "" for an unknown ID.
func describe(ultimate_id: StringName) -> String:
	var effect: Dictionary = get_effect(ultimate_id)
	if effect.is_empty():
		return ""
	var parts: Array[String] = [TranslationServer.translate("ULTIMATE_DESC_BLAST") % [
			roundi(float(effect["power"]) * 100.0), float(effect["radius_cells"])]]
	for category: String in effect["categories"]:
		match category:
			"physical":
				parts.append(TranslationServer.translate("ULTIMATE_DESC_PHYSICAL") % get_rider(ultimate_id, category, "stun_s"))
			"ranged":
				parts.append(TranslationServer.translate("ULTIMATE_DESC_RANGED") % [
						roundi(get_rider(ultimate_id, category, "mark_bonus") * 100.0), get_rider_seconds(category, "mark_s")])
			"elemental":
				parts.append(TranslationServer.translate("ULTIMATE_DESC_ELEMENTAL") % [
						roundi(get_rider(ultimate_id, category, "burn_share") * 100.0), get_rider_seconds(category, "burn_s")])
			"support":
				parts.append(TranslationServer.translate("ULTIMATE_DESC_SUPPORT") % roundi(get_rider(ultimate_id, category, "heal_share") * 100.0))
	return " ".join(parts)


## Returns the Ultimate StringName for the given combo key, or &"" if no combo
## entry matches (i.e. the 4 equipped skills don't form a recognized Ultimate).
func get_ultimate_for_combo(key: String) -> StringName:
	return combos.get(key, &"")


## Returns the cooldown (seconds) for the given ultimate_id, or 0.0 if no entry
## exists. A 0.0 result means "no cooldown data" — callers should treat this as
## a content-authoring gap, not a legitimate zero-cooldown Ultimate.
func get_cooldown_for_ultimate(ultimate_id: StringName) -> float:
	return ultimate_cooldowns.get(String(ultimate_id), 0.0)


## Load-time validation. Called by GameDataRegistry at boot (ADR-0009).
## Returns [] when valid; one string per invalid/malformed entry otherwise.
func validate() -> Array[String]:
	var errors: Array[String] = []
	for key: Variant in combos.keys():
		if typeof(key) != TYPE_STRING:
			errors.append("combo key is not a String (got %s)" % type_string(typeof(key)))
			continue
		if String(key) == "":
			errors.append("combo key must not be empty")
		var value: Variant = combos[key]
		if typeof(value) != TYPE_STRING_NAME and typeof(value) != TYPE_STRING:
			errors.append("%s: ultimate_id must be a StringName/String (got %s)" % [key, type_string(typeof(value))])
		elif String(value) == "":
			errors.append("%s: ultimate_id must not be empty" % key)
	for ult_key: Variant in ultimate_cooldowns.keys():
		if typeof(ult_key) != TYPE_STRING:
			errors.append("ultimate_cooldowns key is not a String (got %s)" % type_string(typeof(ult_key)))
			continue
		var cd: Variant = ultimate_cooldowns[ult_key]
		if typeof(cd) != TYPE_FLOAT and typeof(cd) != TYPE_INT:
			errors.append("%s: cooldown must be a number (got %s)" % [ult_key, type_string(typeof(cd))])
		elif float(cd) <= 0.0:
			errors.append("%s: cooldown must be > 0.0" % ult_key)
	for shape: Variant in shapes:
		for field: String in ["power", "radius_cells", "rider_scale"]:
			if float((shapes[shape] as Dictionary).get(field, 0.0)) <= 0.0:
				errors.append("shape %s: %s must be > 0.0" % [shape, field])
	return errors
