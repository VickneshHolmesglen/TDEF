class_name AchievementResource
extends Resource

## One achievement (achievements spec 2026-12-26): a lifetime total and the
## bronze, silver and gold marks along it. Texts are ACHV_<ID>_TITLE and
## ACHV_<ID>_TASK in strings.csv; the task holds one %d for the mark.

## The tabs of the Hall of Deeds.
enum Category { BATTLE, HERO, CAMPAIGN, SANCTUARY }

@export var achievement_id: StringName = &""
@export var category: Category = Category.BATTLE
## The total it follows: one of the stat names in Achievements.
@export var counts: StringName = &""
## What bronze, silver and gold ask for, rising.
@export var targets: PackedInt32Array = PackedInt32Array()
## Picture on the medal. A path, so nothing loads until the Hall is opened.
@export_file("*.png") var icon_path: String = ""


## How many medals a total is worth, 0 to 3.
## Example: targets [3, 25, 100]: medals_for(30) == 2
func medals_for(total: int) -> int:
	var medals: int = 0
	for target: int in targets:
		if total >= target:
			medals += 1
	return medals


func title() -> String:
	return TranslationServer.translate("ACHV_%s_TITLE" % String(achievement_id).to_upper())


## What the next medal asks for; the gold mark once all three are won.
## Example: "Defeat 2500 monsters"
func task(medals: int) -> String:
	return TranslationServer.translate("ACHV_%s_TASK" % String(achievement_id).to_upper()) % targets[mini(medals, targets.size() - 1)]


## Problems with the data, empty when it is fine.
func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if achievement_id == &"" or counts == &"":
		errors.append("achievement '%s' needs an id and something to count" % achievement_id)
	if targets.size() != Achievements.MEDAL_COUNT:
		errors.append("%s: needs %d targets" % [achievement_id, Achievements.MEDAL_COUNT])
	for i: int in targets.size():
		if targets[i] <= (targets[i - 1] if i > 0 else 0):
			errors.append("%s: targets must rise from above 0" % achievement_id)
	if not ResourceLoader.exists(icon_path):
		errors.append("%s: no icon at '%s'" % [achievement_id, icon_path])
	return errors
