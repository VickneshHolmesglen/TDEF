class_name AchievementCatalog
extends Resource

## Every achievement in the game (achievements spec 2026-12-26), read from
## assets/data/achievements/achievement_catalog.tres.

@export var achievements: Array[AchievementResource] = []
## Sanctuary gold paid for a bronze, a silver and a gold medal.
@export var medal_gold: PackedInt32Array = PackedInt32Array()


## The achievement called `achievement_id`, or null.
func find(achievement_id: StringName) -> AchievementResource:
	for achievement: AchievementResource in achievements:
		if achievement.achievement_id == achievement_id:
			return achievement
	return null


## The achievements of one tab, in catalog order.
func in_category(category: AchievementResource.Category) -> Array[AchievementResource]:
	return achievements.filter(func(achievement: AchievementResource) -> bool: return achievement.category == category)
