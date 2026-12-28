class_name SkillEffectText
extends RefCounted

## Player-facing text for a hero skill (skill effect UI, 2026-10-07): its
## secondary effect as one sentence, and a one-line stats summary. Shared by
## the Skill Build screen's detail panel and the Skill Tree's choice buttons
## so both always describe a skill the same way. Static; uses
## TranslationServer (strings.csv SKILL_EFFECT_* / SKILL_DETAIL_* keys).
##
## Example: `SkillEffectText.describe_effect(skill.effect_data)`
##   -> "Slows the target by 30% for 2s."


## One sentence for `data.secondary_effect`, or "" when the skill has none.
static func describe_effect(data: HeroSkillEffectResource) -> String:
	if data == null:
		return ""
	var v: float = data.secondary_value
	var d: float = data.secondary_duration
	match data.secondary_effect:
		"dot_burn":
			return _t("SKILL_EFFECT_DOT_BURN") % [_pct(v), _secs(d)]
		"dot_poison":
			return _t("SKILL_EFFECT_DOT_POISON") % [_pct(v), _secs(d)]
		"dot_bleed":
			return _t("SKILL_EFFECT_DOT_BLEED") % [data.bleed_stacks, _pct(data.bleed_value),
				_secs(data.bleed_duration), MonsterManager.BLEED_MAX_STACKS]
		"dot_haemorrhage":
			return _t("SKILL_EFFECT_DOT_HAEMORRHAGE") % [data.bleed_stacks, _pct(data.bleed_value),
				_secs(data.bleed_duration), MonsterManager.BLEED_MAX_STACKS, _num(MonsterManager.HAEMORRHAGE_RUPTURE_MULTIPLIER)]
		"slow":
			return _t("SKILL_EFFECT_SLOW") % [_pct(v), _secs(d)]
		"stun":
			return _t("SKILL_EFFECT_STUN") % _secs(d)
		"armor_shred":
			return _t("SKILL_EFFECT_ARMOR_SHRED") % [_pct(v), _secs(d)]
		"knockback":
			return _t("SKILL_EFFECT_KNOCKBACK") % _num(v)
		"chain":
			return _t("SKILL_EFFECT_CHAIN") % [data.secondary_count, _num(Hero.CHAIN_RADIUS_CELLS), _pct(v)]
		"lifesteal_bonus":
			return _t("SKILL_EFFECT_LIFESTEAL_BONUS") % [_pct(v), _secs(d)]
	return ""


## One sentence for what the skill strikes, or for skills that strike nothing
## what its cast gives (heal, shield, power, towers). "" when neither applies.
## Example: `SkillEffectText.describe_delivery(dash_data)`
##   -> "Dashes up to 4 cells at the target, striking everything on the way."
static func describe_delivery(data: HeroSkillEffectResource) -> String:
	if data == null:
		return ""
	if not HeroSkillShape.strikes(data):
		return _describe_buffs(data)
	match data.delivery:
		"melee_arc":
			return _t("SKILL_DELIVERY_ARC") % _num(data.reach_cells)
		"projectile_pierce":
			return _t("SKILL_DELIVERY_PIERCE") % _num(data.reach_cells)
		"projectile_spread":
			return _t("SKILL_DELIVERY_SPREAD") % _num(data.reach_cells)
		"beam":
			return _t("SKILL_DELIVERY_BEAM") % _num(data.reach_cells)
		"aoe_zone":
			return _t("SKILL_DELIVERY_ZONE_TARGET" if data.zone_at_target else "SKILL_DELIVERY_ZONE") % _num(data.reach_cells)
		"totem":
			return _t("SKILL_DELIVERY_TOTEM") % [_secs(data.zone_duration), _num(data.reach_cells), _secs(data.zone_pulse_interval)]
		"channel":
			return _t("SKILL_DELIVERY_CHANNEL") % [_num(data.reach_cells), _secs(data.zone_pulse_interval), _secs(data.zone_duration)]
		"dash":
			return _t("SKILL_DELIVERY_DASH") % _num(data.reach_cells)
		"ward":
			return _t("SKILL_DELIVERY_WARD") % [_secs(data.zone_duration), _num(data.reach_cells), _secs(data.zone_pulse_interval)]
	return ""


static func _describe_buffs(data: HeroSkillEffectResource) -> String:
	var parts: Array[String] = []
	if data.cast_heal > 0.0:
		parts.append(_t("SKILL_BUFF_HEAL") % _pct(data.cast_heal))
	if data.cast_shield > 0.0:
		parts.append(_t("SKILL_BUFF_SHIELD") % [_pct(data.cast_shield), _secs(data.buff_duration)])
	if data.hero_power > 0.0:
		parts.append(_t("SKILL_BUFF_POWER") % [_pct(data.hero_power), _secs(data.buff_duration)])
	if data.tower_haste > 0.0:
		parts.append(_t("SKILL_BUFF_TOWER_HASTE") % [_num(data.reach_cells), _pct(data.tower_haste), _secs(data.buff_duration)])
	if data.tower_damage > 0.0:
		parts.append(_t("SKILL_BUFF_TOWER_DAMAGE") % [_num(data.reach_cells), _pct(data.tower_damage), _secs(data.buff_duration)])
	return " ".join(parts)


## "Ice · Cooldown 4s · Power x1.2" (damage type, cooldown, power coefficient).
## `data` = the skill with its modifiers (HeroSkillBuild.get_effect), or null.
static func describe_stats(skill: SkillDefinitionResource, data: HeroSkillEffectResource = null) -> String:
	if skill == null or skill.effect_data == null:
		return ""
	if data == null:
		data = skill.effect_data
	var type_key: String = "SKILL_DAMAGE_TYPE_%s" % (data.damage_type.to_upper() if not data.damage_type.is_empty() else "SUPPORT")
	var cooldown: String = _secs(skill.base_cooldown * data.cooldown_scale)
	if not HeroSkillShape.strikes(data):
		return _t("SKILL_DETAIL_STATS_BUFF") % [_t(type_key), cooldown]
	return _t("SKILL_DETAIL_STATS") % [_t(type_key), cooldown, _num(data.skill_power_coefficient)]


## The full multi-line detail for a skill: name, stats line, and effect line
## (the effect line is omitted for skills without a secondary effect), then what
## its modifiers add. `data` as in describe_stats().
static func describe_skill(skill: SkillDefinitionResource, data: HeroSkillEffectResource = null) -> String:
	if skill == null:
		return ""
	if data == null:
		data = skill.effect_data
	var lines: Array[String] = [skill.display_name if not skill.display_name.is_empty() else String(skill.skill_id),
		describe_stats(skill, data)]
	var delivery: String = describe_delivery(data)
	if not delivery.is_empty():
		lines.append(delivery)
	var effect: String = describe_effect(data)
	if not effect.is_empty():
		lines.append(_t("SKILL_EFFECT_LINE") % effect)
	if data != null:
		lines.append_array(_extras(data))
	return "\n".join(lines)


## What a skill modifier item does, in one or two sentences.
## Example: describe_modifier(concentrated_effect) -> "+50% power, -30% reach."
static func describe_modifier(item: ItemDefinitionResource) -> String:
	var modifier: SkillModifierResource = item.skill_modifier
	if modifier == null:
		return ""
	var changes: Array[String] = []
	for change: Array in [["POWER", modifier.power], ["REACH", modifier.reach], ["COOLDOWN", modifier.cooldown],
			["LASTING", modifier.lasting], ["SIDE_POWER", modifier.side_effect_power], ["SIDE_TIME", modifier.side_effect_time]]:
		var by: int = roundi((float(change[1]) - 1.0) * 100.0)
		if by != 0:
			changes.append(_t("SKILL_MOD_%s" % change[0]) % ("%+d" % by))
	if modifier.removes_side_effect:
		changes.append(_t("SKILL_MOD_NO_SIDE_EFFECT"))
	var sentences: Array[String] = []
	if not changes.is_empty():
		sentences.append(", ".join(changes) + ".")
	sentences.append_array(_extras(modifier))
	if modifier.extra_shots > 0:
		sentences.append(_t("SKILL_MOD_VOLLEY") % roundi((modifier.volley_reach - 1.0) * 100.0))
	return " ".join(sentences)


## Which skills a modifier item can be fitted to. Example: "Fits melee skills."
static func describe_fit(item: ItemDefinitionResource) -> String:
	if item.requires_tag != "":
		return _t("SKILL_MOD_FITS_%s" % item.requires_tag.to_upper())
	if not item.requires_secondary_effect.is_empty():
		return _t("SKILL_MOD_FITS_DOT")
	var types: PackedStringArray = PackedStringArray()
	for damage_type: String in item.requires_damage_type:
		types.append(_t("SKILL_DAMAGE_TYPE_%s" % damage_type.to_upper()).to_lower())
	return _t("SKILL_MOD_FITS_TYPES") % ", ".join(types)


## The behaviours only modifiers give, one sentence each. `source` is a
## SkillModifierResource or a modified HeroSkillEffectResource: both name them alike.
static func _extras(source: Resource) -> Array[String]:
	var out: Array[String] = []
	if source.get(&"extra_shots") > 0:
		out.append(_t("SKILL_EXTRA_SHOTS") % source.get(&"extra_shots"))
	if source.get(&"bonus_chain_jumps") > 0:
		out.append(_t("SKILL_EXTRA_CHAIN") % [source.get(&"bonus_chain_jumps"), _pct(source.get(&"bonus_chain_power"))])
	if source.get(&"fortify_shield") > 0.0:
		out.append(_t("SKILL_EXTRA_FORTIFY") % [_pct(source.get(&"fortify_shield")), _secs(Hero.FORTIFY_SECONDS), _pct(Hero.FORTIFY_CAP)])
	if source.get(&"nth_cast") > 0:
		out.append(_t("SKILL_EXTRA_NTH") % [source.get(&"nth_cast"), _num(source.get(&"nth_cast_scale"))])
	if source.get(&"surge") > 0.0:
		out.append(_t("SKILL_EXTRA_SURGE") % [_pct(source.get(&"surge")), _secs(Hero.SURGE_SECONDS), _pct(Hero.SURGE_CAP)])
	return out


static func _t(key: String) -> String:
	return TranslationServer.translate(key)


## 0.3 -> "30", 0.015 -> "1.5"
static func _pct(fraction: float) -> String:
	return _num(snappedf(fraction * 100.0, 0.1))


## 2.0 -> "2s", 0.75 -> "0.75s"
static func _secs(seconds: float) -> String:
	return "%ss" % _num(seconds)


## Drops a trailing ".0": 2.0 -> "2", 1.5 -> "1.5".
static func _num(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return String.num(value, 2).rstrip("0").rstrip(".")
