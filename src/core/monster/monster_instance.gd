class_name MonsterInstance
extends Node2D

## Minimal visual presentation for a spawned monster. Displays a static
## texture keyed by the monster's `monster_id` (per design/gdd/monster.md
## Group 1 — one authored art asset per monster_id, not per-archetype/tier
## like TowerInstance's Foundation-archetype keying).
##
## Mirrors TowerInstance's pattern (src/core/tower/tower_instance.gd):
## presentation only, no simulation logic. Unlike TowerInstance, this IS
## wired into its owning system's spawn path — MonsterManager._spawn_entity()
## already parents every MonsterEntity into the real scene tree (TD-monster-003),
## so no separate placement-triggered-instantiation gap exists here.

## monster_id -> single-pose art (HUD/Mission Select previews, death ghost, and
## the in-mission sprite for a monster without an animation sheet). Every
## monster in assets/data/monsters has an entry. iron_colossus_elite's only
## painted art is its walk strip, so its still is that strip's idle frame
## (pixelate_sprites.py DERIVED_STILLS, 2026-10-25).
const MONSTER_TEXTURES: Dictionary[StringName, Texture2D] = {
	&"goblin_runner": preload("res://assets/art/monsters/goblin_runner.png"),
	&"spore_skitterling": preload("res://assets/art/monsters/spore_skitterling.png"),
	&"armored_brute": preload("res://assets/art/monsters/armored_brute.png"),
	&"forest_troll_elite": preload("res://assets/art/monsters/forest_troll_elite.png"),
	&"bog_lurker_elite": preload("res://assets/art/monsters/bog_lurker_elite.png"),
	&"goblin_warlord_boss": preload("res://assets/art/monsters/goblin_warlord_boss.png"),
	&"rift_sentinel_boss": preload("res://assets/art/monsters/rift_sentinel_boss.png"),
	&"iron_colossus_elite": preload("res://assets/art/monsters/iron_colossus_elite_idle.png"),
	&"ashwing_moth": preload("res://assets/art/monsters/ashwing_moth.png"),
	&"goblin_mender": preload("res://assets/art/monsters/goblin_mender.png"),
	&"brood_sac": preload("res://assets/art/monsters/brood_sac.png"),
	&"shade_stalker": preload("res://assets/art/monsters/shade_stalker.png"),
	&"rift_hound": preload("res://assets/art/monsters/rift_hound.png"),
	&"goblin_drummer": preload("res://assets/art/monsters/goblin_drummer.png"),
	# Sapper and Saboteur (2026-12-07): 2D fallback reuses the runner sprite; missions draw the 3D model.
	&"goblin_sapper": preload("res://assets/art/monsters/goblin_runner.png"),
	&"goblin_saboteur": preload("res://assets/art/monsters/goblin_runner.png"),
	&"goblin_shieldbearer": preload("res://assets/art/monsters/armored_brute.png"),
	# Cutpurse (thief, 2026-12-16): same borrowed runner sprite as the fallback.
	&"goblin_cutpurse": preload("res://assets/art/monsters/goblin_runner.png"),
	# Necromancer (2026-12-16): borrows the Mender's sprite as its 2D fallback.
	&"goblin_necromancer": preload("res://assets/art/monsters/goblin_mender.png"),
	# Bog slime family (2026-12-16): borrows the Brood Sac's blob as its 2D fallback.
	&"bog_slime_great": preload("res://assets/art/monsters/brood_sac.png"),
	&"bog_slime": preload("res://assets/art/monsters/brood_sac.png"),
	&"bog_slimelet": preload("res://assets/art/monsters/brood_sac.png"),
	# Broodmother (flying carrier, 2026-12-18): borrows the moth sprite as its 2D fallback.
	&"ashwing_broodmother": preload("res://assets/art/monsters/ashwing_moth.png"),
	# Mire Matriarch (The Mirefen boss, 2026-12-21): borrows the Brood Sac's blob as its 2D fallback.
	&"mire_matriarch_boss": preload("res://assets/art/monsters/brood_sac.png"),
	# Cairn Ogre (The Foothills boss, 2026-12-21): borrows the Forest Troll as its 2D fallback.
	&"cairn_ogre_boss": preload("res://assets/art/monsters/forest_troll_elite.png"),
	# Boulderback (The Narrows boss, 2026-12-22): borrows the Armored Brute as its 2D fallback.
	&"boulderback_boss": preload("res://assets/art/monsters/armored_brute.png"),
	# Gloamhart (The Duskwood boss, 2026-12-22): borrows the Shade Stalker as its 2D fallback.
	&"gloamhart_boss": preload("res://assets/art/monsters/shade_stalker.png"),
	# Sporemaw (The Coilmarsh boss, 2026-12-22): borrows the Bog Lurker as its 2D fallback.
	&"sporemaw_boss": preload("res://assets/art/monsters/bog_lurker_elite.png"),
	# Hollowbark Elder (The Hollow boss, 2026-12-22): borrows the Forest Troll as its 2D fallback.
	&"hollowbark_elder_boss": preload("res://assets/art/monsters/forest_troll_elite.png"),
	# Pyrewing (The Ashfields boss, 2026-12-22): borrows the moth sprite as its 2D fallback.
	&"pyrewing_boss": preload("res://assets/art/monsters/ashwing_moth.png"),
	# Warren Queen (The Broodwarrens boss, 2026-12-22): borrows the Brood Sac as its 2D fallback.
	&"warren_queen_boss": preload("res://assets/art/monsters/brood_sac.png"),
	# Prismhorn (The Shardplain boss, 2026-12-22): borrows the Armored Brute as its 2D fallback.
	&"prismhorn_boss": preload("res://assets/art/monsters/armored_brute.png"),
	# Twinhead Warden (The Twinpass boss, 2026-12-23): borrows the Forest Troll as its 2D fallback.
	&"twinhead_warden_boss": preload("res://assets/art/monsters/forest_troll_elite.png"),
}
## Ids whose 2D fallback deliberately borrows another monster's sprite (they
## only ever show as their 3D model in missions with a scenery profile).
const BORROWED_SPRITE_IDS: Array[StringName] = [&"goblin_sapper", &"goblin_saboteur", &"goblin_shieldbearer",
		&"goblin_cutpurse", &"goblin_necromancer", &"bog_slime_great", &"bog_slime", &"bog_slimelet",
		&"ashwing_broodmother", &"mire_matriarch_boss", &"cairn_ogre_boss",
		&"boulderback_boss", &"gloamhart_boss", &"sporemaw_boss",
		&"hollowbark_elder_boss", &"pyrewing_boss", &"warren_queen_boss",
		&"prismhorn_boss", &"twinhead_warden_boss"]

## Target on-screen size (world units, matches MonsterManager.CELL_SIZE=64) for
## a sprite's longest edge, by MonsterResource.tier (0=STANDARD/1=ELITE fit one
## cell; 2=BOSS reads deliberately larger). Source art is authored at native
## ChatGPT-generation resolution (~900-1200px) with no downscale baked in —
## found live via Godot MCP screenshot (an undersized boss filled the whole
## viewport) rather than assumed; TowerInstance shares this same unscaled
## pattern but was never live-verified against a real placement to catch it.
const TARGET_LONG_EDGE_BY_TIER: Dictionary[int, float] = {
	0: 64.0,
	1: 64.0,
	2: 112.0,
}

## design/gdd/monster.md "Tier Badge / Icon": "STANDARD: None. ELITE: 12x12px
## world-space icon, top-right of sprite bounding box, single downward
## chevron or elite-mark glyph — follows same spec pattern as tower
## pre-placement perk badge. BOSS: 16x16px world-space icon, top-right,
## skull or crown glyph (art bible to define)." No art bible glyph asset
## exists yet, so both are drawn procedurally via _draw() — the same
## _draw()-based approach TowerInstance's own perk badge already uses.
## Crown chosen over skull for BOSS (simpler to read as a clean silhouette
## at this size without dedicated art); GDD explicitly leaves this open.
const ELITE_BADGE_SIZE: float = 12.0
const BOSS_BADGE_SIZE: float = 16.0
## Elite affix rings: colour plus a distinct stroke per affix, so the cue
## is not colour-only (swift dashed, fortified thick, regenerating thin,
## vengeful double).
const AFFIX_COLORS: Dictionary[StringName, Color] = {
	&"swift": Color(0.4, 0.85, 1.0),
	&"fortified": Color(0.75, 0.8, 0.9),
	&"regenerating": Color(0.45, 0.95, 0.45),
	&"vengeful": Color(1.0, 0.35, 0.3),
	&"shielded": Color(0.45, 0.65, 1.0),
	&"splitting": Color(0.95, 0.55, 0.95),
	&"vampiric": Color(0.85, 0.1, 0.25),
	&"risen": Color(0.55, 1.0, 0.75),
	&"golden": Color(1.0, 0.82, 0.25),
}
## Localised adjective for each affix, shown on the elite's name tag.
const AFFIX_NAME_KEYS: Dictionary[StringName, String] = {
	&"swift": "MONSTER_AFFIX_SWIFT",
	&"fortified": "MONSTER_AFFIX_FORTIFIED",
	&"regenerating": "MONSTER_AFFIX_REGENERATING",
	&"vengeful": "MONSTER_AFFIX_VENGEFUL",
	&"shielded": "MONSTER_AFFIX_SHIELDED",
	&"splitting": "MONSTER_AFFIX_SPLITTING",
	&"vampiric": "MONSTER_AFFIX_VAMPIRIC",
	&"risen": "MONSTER_AFFIX_RISEN",
	&"golden": "MONSTER_AFFIX_GOLDEN",
}
const AFFIX_TAG_FONT_SIZE: int = 13
## Dark plate behind the tags of affixed monsters and captains.
const TAG_PLATE: Color = Color(0.05, 0.05, 0.08, 0.62)
## A captain's pennant: pole height and cloth size in px.
const PENNANT_POLE: float = 46.0
const PENNANT_CLOTH: Vector2 = Vector2(22.0, 15.0)
## Captains (2026-12-23): the gold of a mini-boss's name, crown and foot ring,
## its larger name tag, and how far outside the first affix ring the second
## wind's ring is drawn.
const CAPTAIN_COLOR: Color = Color(1.0, 0.8, 0.35)
const CAPTAIN_TAG_FONT_SIZE: int = 17
## Lifts a captain's two-line tag clear of its 3D model's head.
const CAPTAIN_TAG_LIFT: float = 16.0
const CAPTAIN_FLASH_SECONDS: float = 0.5
const SECOND_AFFIX_RING_SCALE: float = 1.28
## Necromancer (2026-12-16): the lasting wash on a risen body and the flash
## when one rises or a necromancer casts.
const RISEN_TINT: Color = Color(0.72, 1.0, 0.8)
const RISEN_MODEL_TINT_ALPHA: float = 0.35
## Golden monster (2026-12-20): a warm gold wash on sprite and model, and a
## ring of glints that circle the feet (GOLDEN_GLINT_SPEED rad/s).
const GOLDEN_TINT: Color = Color(0.98, 0.7, 0.1)
const GOLDEN_MODEL_TINT_ALPHA: float = 0.5
const GOLDEN_GLINTS: int = 6
const GOLDEN_GLINT_SPEED: float = 1.6
const RAISE_FLASH_SECONDS: float = 0.6
## Shield bubble: radius as a share of the sprite's larger half-extent; the
## bright arc shrinks with the ward that is left (a meter, not just a tint).
const SHIELD_BUBBLE_RADIUS_SCALE: float = 1.15
const SHIELD_BREAK_SECONDS: float = 0.3
## Splitting brood: springs from this share of its body scale to full size.
const SPLIT_POP_START: float = 0.3
const SPLIT_POP_SECONDS: float = 0.22
const AFFIX_RING_Y_SQUASH: float = 0.45
## Vampiric drain: crimson drops spiral from a wide ring into the body when a
## hit on the Hero heals the elite.
const VAMPIRIC_DRAIN_SECONDS: float = 0.45
const VAMPIRIC_DRAIN_DROPS: int = 8
const ELITE_BADGE_COLOR: Color = Color(0.784, 0.847, 0.909)  ## Silver / cold-white — GDD's own #C8D8E8 provisional value
const BOSS_BADGE_COLOR: Color = Color(0.9, 0.75, 0.2)  ## gold crown

## Wind-up telegraph (wind-up presentation spec §4.1). Mirrors MonsterManager.CELL_SIZE (a direct
## reference would make the two scripts depend on each other at parse time).
## Assumes GridConfig.cell_size == 64 (same assumption as MonsterManager.CELL_SIZE).
const CELL_SIZE: float = 64.0
const TELEGRAPH_COLOR: Color = Color(0.878, 0.267, 0.18)
const TELEGRAPH_PULSE_HZ: float = 2.0  ## at most 2 flashes per second (flash-safety limit is 3)
const TELEGRAPH_TINT_STRENGTH: float = 0.55
const TELEGRAPH_OUTLINE_WIDTH: float = 3.0
const TELEGRAPH_DASH: float = 10.0
const TELEGRAPH_BAR_SIZE: Vector2 = Vector2(40.0, 6.0)
const TELEGRAPH_BAR_GAP: float = 6.0
const RESOLVE_HIT_DURATION: float = 0.15
const RESOLVE_WHIFF_DURATION: float = 0.3
const RESOLVE_WHIFF_COLOR: Color = Color(0.72, 0.72, 0.72)

## design/gdd/monster.md: "Plus: floating display_name nameplate above
## sprite, Y-offset above bounding box top, using HUD font." No dedicated
## HUD font/theme resource exists yet anywhere in this project (checked —
## Mission HUD's own screens use Godot's default theme throughout), so the
## nameplate Label uses the default font rather than a fabricated one.
const NAMEPLATE_Y_OFFSET: float = 10.0  ## world units above the sprite's own top edge

## Status pips (2026-11-03, design/quick-specs/status-pips-2026-11-03.md): one
## small glyph per active status, left to right along the sprite's top-left.
## Each status has its own SHAPE as well as colour (readable without colour).
## 2026-12-15 (Queue "Status icons over monsters"): the row sits centred over
## the monster's head (above a healer's cross), pips are bigger to read at the
## default zoom, armour shred reads as a "marked" crosshair, and a frost chill
## (the slow that Shatter/Scald react to) shows as a snowflake while a path-trap
## slow keeps the chevron.
const STATUS_ORDER: Array[StringName] = [&"burn", &"poison", &"bleed", &"slow", &"stun", &"shred", &"haste", &"guard", &"chill", &"taunt"]
## Curler plates under a rolled-up monster: slate with a pale rim.
const CURL_PLATE_COLOR := Color(0.55, 0.52, 0.47, 0.85)
const CURL_PLATE_EDGE := Color(0.9, 0.86, 0.76, 0.7)
## Shardback crystals round its feet: pale aqua with a white glint.
const SHARD_CRYSTAL_COLOR := Color(0.56, 0.92, 0.9, 0.9)
const SHARD_CRYSTAL_EDGE := Color(0.95, 1.0, 1.0, 0.85)
const SHARD_SHATTER_SECONDS: float = 0.35
## Warded (Runeling): an amber rune ring with three glyph marks while the ward
## holds; on a hit the ring bursts into shards that fly out and fade.
const WARD_COLOR := Color(1.0, 0.74, 0.3, 0.85)
const WARD_GLOW := Color(1.0, 0.88, 0.55, 0.35)
const WARD_POP_SECONDS: float = 0.4
## Blinker: the rift tear left behind and the ring at the arrival point.
const BLINK_COLOR := Color(0.72, 0.42, 1.0, 0.9)
const BLINK_CORE_COLOR := Color(0.95, 0.85, 1.0, 0.95)
const BLINK_SECONDS: float = 0.45
## Seconds before a blink that the body starts to shimmer.
const BLINK_TELL_SECONDS: float = 0.8
const REGROW_COLOR := Color(0.45, 0.95, 0.45)
const REGROW_SECONDS: float = 1.1
const STATUS_COLORS: Dictionary[StringName, Color] = {
	&"burn": Color(1.0, 0.55, 0.15),    # flame triangle
	&"poison": Color(0.45, 0.85, 0.3),  # drop
	&"bleed": Color(0.85, 0.15, 0.2),   # diamond
	&"slow": Color(0.4, 0.7, 1.0),      # down chevron (path-trap slow: tar pit)
	&"stun": Color(1.0, 0.9, 0.3),      # star
	&"shred": Color(0.75, 0.5, 1.0),    # crosshair: marked, takes extra damage
	&"haste": Color(1.0, 0.45, 0.75),   # up double chevron (2026-11-04, drummer haste)
	&"guard": Color(0.62, 0.8, 1.0),    # kite shield (2026-12-07, behind a shield-bearer)
	&"chill": Color(0.8, 0.97, 1.0),    # snowflake: frost slow, primed for Shatter/Scald
	&"taunt": Color(1.0, 0.36, 0.2),    # exclamation mark: taunted, goes for the hero
}
## Shield-bearer guard on the map (2026-12-09, Queue "Shield-bearer guard
## reads only as small pips"): a bearer draws a curved shield wall in front of
## it along its heading; each monster it guards draws a dashed link back to
## it. Levels for set_guard_wall: off (dead/buried), down (stunned, dim and
## broken), idle (no one behind it), guarding (bright, gently pulsing).
const GUARD_WALL_OFF: int = 0
const GUARD_WALL_DOWN: int = 1
const GUARD_WALL_IDLE: int = 2
const GUARD_WALL_GUARDING: int = 3
## Wall radius as a share of the sprite's half-width, and its half-span.
const GUARD_WALL_RADIUS_SCALE: float = 1.3
const GUARD_WALL_HALF_SPAN: float = deg_to_rad(62.0)
const GUARD_WALL_WIDTH: float = 7.0
const GUARD_LINK_WIDTH: float = 2.5
const GUARD_LINK_DASH: float = 7.0
## Healer aura (2026-12-15, Queue "Goblin Mender's heal shows as a visible
## aura and a priority-target marker"): a healer draws its heal circle on the
## ground (faint fill, dashed rim) with an arc that fills toward the next
## pulse, a bright wave that sweeps out to the rim on each pulse, and a green
## cross marker bobbing over its head that says "kill me first".
const HEAL_AURA_COLOR: Color = Color(0.45, 1.0, 0.55)
const HEAL_WAVE_SECONDS: float = 0.55
const HEAL_MARK_RADIUS: float = 9.0
const HEAL_MARK_GAP: float = 14.0
## Thief loot sack over the head (2026-12-16): sack radius, coin gold and the
## sack's burlap brown.
const LOOT_SACK_RADIUS: float = 13.0
const LOOT_GOLD_COLOR := Color(1.0, 0.82, 0.25)
const LOOT_SACK_COLOR := Color(0.55, 0.38, 0.2)
const HEAL_RIM_DASH: float = 10.0
const STATUS_PIP_SIZE: float = 14.0
const STATUS_PIP_GAP: float = 3.0
const STATUS_ROW_GAP: float = 10.0  ## head top to the row's centre line


## Collects the markers of one _draw().
var _ink := ShapeBatch.new()
var _tier: int = 0
## Half-extent of the actual rendered sprite (texture size x uniform_scale),
## computed fresh in configure() — badges/nameplate position relative to
## this, not TARGET_LONG_EDGE_BY_TIER, since source art aspect ratios vary
## per monster (see this file's own unscaled-sprite doc comment above).
var _sprite_half_size: Vector2 = Vector2(32.0, 32.0)

## Art & Animation Pipeline Upgrade, vertical slice (design/art/animation-
## pipeline.md §2 "Monsters: procedural first"). This file had zero Tween
## usage anywhere before this — the highest on-screen-frequency entity in
## the game had no self-driven feedback of any kind. Mirrors TowerInstance's
## identical hit-flash pattern (src/core/tower/tower_instance.gd) so both
## entity types share one visual vocabulary for "just took damage."
const HIT_FLASH_SHADER: Shader = preload("res://src/shaders/hit_flash.gdshader")
const HIT_FLASH_DURATION: float = 0.18
var _hit_flash_material: ShaderMaterial = null
var _hit_flash_tween: Tween = null
var _telegraph_active: bool = false
var _statuses: Array[StringName] = []
var _guard_wall: int = GUARD_WALL_OFF
var _guard_link: Vector2 = Vector2.ZERO
var _guard_time: float = 0.0
## Healer aura: radius in cells (0 = off), 0..1 charge toward the next pulse,
## stunned flag, the pulse wave (1 -> 0) and a clock for the marker bob.
var _heal_radius_cells: int = 0
var _heal_charge: float = 0.0
var _heal_down: bool = false
var _heal_wave_t: float = 0.0
var _heal_time: float = 0.0
## Thief loot sack (2026-12-16): stolen gold carried (0 = no sack) and the
## bob clock.
## Charger telegraph (2026-12-16): chevrons ahead of a winding-up Charger.
const CHARGE_CHEVRONS: int = 3
const CHARGE_CHEVRON_STEP: float = 16.0
const CHARGE_CHEVRON_DEPTH: float = 10.0
const CHARGE_CHEVRON_HALF_WIDTH: float = 13.0
const CHARGE_CHEVRON_WIDTH: float = 4.5
const CHARGE_IDLE_COLOR: Color = Color(1.0, 0.85, 0.45)
const CHARGE_HOT_COLOR: Color = Color(1.0, 0.22, 0.12)
const CHARGE_STREAK_COLOR: Color = Color(1.0, 0.95, 0.85, 0.55)
const RUSH_STREAK_COLOR: Color = Color(1.0, 0.3, 0.2, 0.8)
const CHARGE_TREMBLE_PX: float = 2.5
const CHARGE_STREAK_LENGTH: float = 30.0
var _carried_gold: int = 0
## Charger (2026-12-16): wind-up progress 0..1 (-1 = not winding) and
## whether a dash burst is live (any dasher), set by MonsterManager.
var _windup_t: float = -1.0
var _sprinting: bool = false
var _charge_time: float = 0.0
var _sack_time: float = 0.0
## Elite affix ring at the feet (elite-affixes-2026-11-04.md). &"" = none.
var _affix: StringName = &""
## Captains: the mini-boss's own name ("" = not a captain) and the affix its
## second wind added.
var _captain_name: String = ""
## Height of the name tag over the body where there is room for it.
var _tag_y: float = 0.0
var _tag_covered: bool = false
const TAG_FADE_SECONDS: float = 0.15
## Names of bosses and captains stay below this screen height, clear of the boss bar.
const TAG_SCREEN_TOP: float = 80.0
var _second_affix: StringName = &""
## Golden monster: seconds since spawn, drives the circling glints.
var _golden_time: float = 0.0
## Shielded affix: ward left, 0..1 (0 hides the bubble).
var _shield_fraction: float = 0.0
var _body_scale: float = 1.0
var _enraged: bool = false
var _rushing: bool = false
## Curler (2026-12-20): rolled up into a stone ball (stone plates ring its feet).
var _curled: bool = false
## Shardback (2026-12-20): crystals grown on its back, and the shatter burst
## (1 -> 0 while the shards fly out and fade) with how many there were.
var _shard_stacks: int = 0
var _shard_shatter_t: float = 0.0
var _shard_shatter_count: int = 0
## Warded: hits the ward still swallows (0 hides the ring) and the life of
## the last pop (1 -> 0 while its shards fly out).
var _ward_charges: int = 0
var _ward_pop_t: float = 0.0
## Blinker: where the last blink started (world) and the tear's life (1 -> 0).
var _blink_from: Vector2 = Vector2.ZERO
var _blink_t: float = 0.0
## How near the next blink is, 0 (not yet) to 1 (now).
var _blink_tell: float = 0.0
var _regrowing: bool = false
var _regrow_time: float = 0.0
## Break burst: 1 -> 0 while the ring expands and fades.
var _shield_break_t: float = 0.0
## Vampiric drain progress, 1 at the start of the drain down to 0.
var _drain_t: float = 0.0
var _display_name: String = ""
var _telegraph_progress: float = 0.0
var _telegraph_range_cells: int = 0
var _telegraph_center_offset: Vector2 = Vector2.ZERO
var _telegraph_time: float = 0.0
## Boss attack warnings (2026-12-23): marking under the threatened tower
## (-1 = none), its outcome fade, and the route a boss's charge will cover.
const TOWER_MARK_FADE_SECONDS: float = 0.4
var _tower_mark_t: float = -1.0
var _tower_mark_time: float = 0.0
var _tower_mark_offset: Vector2 = Vector2.ZERO
var _tower_mark_landed: bool = false
var _tower_mark_fade: float = 0.0
var _tower_mark_tween: Tween = null
var _charge_lane: PackedVector2Array = PackedVector2Array()
## Boss Wrath (2026-12-23): progress of the cracking circle (-1 = none), its
## radius, and how it ended while that fades.
const WRATH_FADE_SECONDS: float = 0.8
const WRATH_TREMBLE_PX: float = 3.5
var _wrath_t: float = -1.0
var _wrath_time: float = 0.0
var _wrath_radius: float = 0.0
var _wrath_landed: bool = false
var _wrath_fade: float = 0.0
var _resolve_alpha: float = 0.0
var _resolve_hit: bool = false
var _resolve_tween: Tween = null

## Walk animation (2026-10-07, player-reported "no movement animation";
## animation-pipeline.md §2 allows per-monster frame animation where the walk
## tell is worth the asset cost -- these sheets already exist). The visible 2D
## sprite plays the monster's CreatureAtlasMapping clips from its sprite sheet:
## "walk" while it is actually moving, "idle" when it stands still (stunned,
## attacking, waiting), "attack_prepare" during a boss wind-up when the sheet
## has one. Sheets face right, so the sprite flips while walking left. A
## monster without a usable sheet keeps its static image (MONSTER_TEXTURES).
## Driven by MonsterManager (advance_animation), never a per-monster _process.
var _clips: Dictionary[StringName, CreatureAnimationClip] = {}
var _anim_clip: StringName = &""
var _anim_time: float = 0.0
var _last_position: Vector2 = Vector2.ZERO
var _has_last_position: bool = false
## Below this many world units of travel per frame the monster counts as standing still.
const WALK_MOVE_EPSILON: float = 0.05

## 3D creature (ADR-0045 creatures amendment): with a mission scenery and a
## model for this monster id, the monster renders as a rigged 3D model in the
## scenery and the 2D sprite and contact shadow hide. Badges, rings, pips and
## telegraphs stay 2D on this node.
var _scenery: Hd2dScenery = null
var _model: UnitModel3D = null
var _flying: bool = false

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _nameplate: Label = $Nameplate


## ADR-0042 unit pass: contact shadow at the sprite's feet, sized from the
## fitted sprite so it tracks every tier/size.
func _update_ground_shadow() -> void:
	GroundShadow.attach(self, _sprite_half_size.x * 1.3, _sprite_half_size.y * 0.85)


func _ready() -> void:
	_hit_flash_material = ShaderMaterial.new()
	_hit_flash_material.shader = HIT_FLASH_SHADER
	_sprite.material = _hit_flash_material


## See HIT_FLASH_SHADER's own doc comment. Independent of any other visual
## channel on this sprite (there are none yet) — a shader parameter flash
## rather than a modulate tween so a future addition (e.g. a status-effect
## tint) can't fight this over the same property, matching the reasoning
## TowerInstance.play_hit_flash() already established.
func play_hit_flash() -> void:
	if _model != null:
		_model.play_hit_flash()
		_model.play_flinch()
	if _hit_flash_tween != null and _hit_flash_tween.is_valid():
		_hit_flash_tween.kill()
	_hit_flash_material.set_shader_parameter("flash_amount", 1.0)
	_hit_flash_tween = create_tween()
	_hit_flash_tween.tween_method(
		func(v: float) -> void: _hit_flash_material.set_shader_parameter("flash_amount", v),
		1.0, 0.0, HIT_FLASH_DURATION
	)


# --- Archetype tells (2026-11-02, enemy-variety pass) -------------------------
# Each uses its own channel so none fights the hit flash (shader parameter) or
# the elite/boss wind-up telegraph (_sprite.modulate): flying lifts the sprite,
# stealth fades this whole node, the heal glow tints _sprite.self_modulate.

## Height (world units) a flyer's sprite floats above its ground shadow.
const FLY_HEIGHT_PX: float = 14.0
## flyer_top() of the model, used while _flying; 0 without a 3D model.
var _flyer_top: float = 0.0
## head_top() of a boss's model, for its nameplate; 0 otherwise.
var _boss_top: float = 0.0
## Node alpha while a stealthed monster is hidden from towers.
const STEALTH_HIDDEN_ALPHA: float = 0.35
const HEAL_GLOW_COLOR: Color = Color(0.55, 1.0, 0.55)
## Boss phase 2: the body swells by this much, flashes red, and keeps a jagged
## red ring at its feet for the rest of the fight.
const ENRAGE_SCALE: float = 1.15
const ENRAGE_SWELL_SECONDS: float = 0.35
const ENRAGE_COLOR: Color = Color(1.0, 0.3, 0.2)
const ENRAGE_FLASH_SECONDS: float = 0.8
const ENRAGE_RING_SPIKES: int = 14
const HEAL_GLOW_SECONDS: float = 0.45
var _heal_tween: Tween = null


## Lifts the sprite off its shadow so a flyer reads as airborne at a glance.
func set_flying(flying: bool) -> void:
	_flying = flying
	_apply_sprite_position()
	if _model != null:
		_model.set_flying(flying)


# --- Heavy-hit knockback (Impact pass slice 3, 2026-12-06) --------------------
# Presentation only: the monster's path position never changes. The sprite and
# the 3D model are shoved back along the lane (against the way it last walked)
# and spring back to their true spot. Uses its own channel (_knock_offset), so
# it never fights the flyer lift or the hit flash. ReduceMotion skips it.

## Shove distance (world units) for the lightest and the heaviest heavy hit.
const KNOCKBACK_MIN_PX: float = 8.0
const KNOCKBACK_MAX_PX: float = 14.0
## Share of the shove per tier (0 STANDARD, 1 ELITE, 2 BOSS): big bodies barely budge.
const KNOCKBACK_TIER_SCALE: Array[float] = [1.0, 0.6, 0.3]
const KNOCKBACK_OUT_SECONDS: float = 0.06
const KNOCKBACK_BACK_SECONDS: float = 0.2
var _knock_offset: Vector2 = Vector2.ZERO
## Flying carrier (2026-12-18): height (world units) a dropped monster still
## has to fall, and its landing dust ring (1 at touchdown down to 0).
var _drop_lift: float = 0.0
var _land_t: float = 0.0
var _knock_tween: Tween = null
## Siege slam lunge (2026-12-18): pixels it rears back, then lunges forward.
const SIEGE_REAR_PX: float = 6.0
const SIEGE_LUNGE_PX: float = 12.0
var _siege_slams: int = 0
## Last non-zero walking direction (unit vector); ZERO until the monster has moved.
var _heading: Vector2 = Vector2.ZERO
## Where it looks while standing still (look_toward); ZERO keeps its heading.
var _look: Vector2 = Vector2.ZERO


## Shove distance for a hit with ImpactFeedback trauma `trauma` on a monster of
## `tier`: 0 for an ordinary hit, KNOCKBACK_MIN_PX..MAX_PX for heavy ones, scaled by tier.
## Example: MonsterInstance.knockback_distance(0.45, 0) -> about 12.
static func knockback_distance(trauma: float, tier: int) -> float:
	if trauma <= 0.0:
		return 0.0
	var t: float = clampf(inverse_lerp(ImpactFeedback.HEAVY_HIT_TRAUMA_MIN,
			ImpactFeedback.HEAVY_HIT_TRAUMA_MAX + ImpactFeedback.CRIT_TRAUMA_BONUS, trauma), 0.0, 1.0)
	var tier_scale: float = KNOCKBACK_TIER_SCALE[clampi(tier, 0, KNOCKBACK_TIER_SCALE.size() - 1)]
	return lerpf(KNOCKBACK_MIN_PX, KNOCKBACK_MAX_PX, t) * tier_scale


## Shoves the visible body back along the lane for a heavy hit (see
## knockback_distance) and springs it back. Does nothing under ReduceMotion,
## for ordinary hits, or before the monster has walked (no lane direction yet).
## Example: entity.monster_instance.play_knockback(ImpactFeedback.trauma_for_hit(90.0, 200.0, false))
func play_knockback(trauma: float) -> void:
	var distance: float = knockback_distance(trauma, _tier)
	if distance <= 0.0 or _heading == Vector2.ZERO or ReduceMotion.enabled():
		return
	if _knock_tween != null and _knock_tween.is_valid():
		_knock_tween.kill()
	var peak: Vector2 = -_heading * distance
	_knock_tween = create_tween()
	_knock_tween.tween_method(_set_knock_offset, _knock_offset, peak, KNOCKBACK_OUT_SECONDS) 			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_knock_tween.tween_method(_set_knock_offset, peak, Vector2.ZERO, KNOCKBACK_BACK_SECONDS) 			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Current visual knockback offset (world units; ZERO at rest).
func get_knock_offset() -> Vector2:
	return _knock_offset


func _set_knock_offset(offset: Vector2) -> void:
	_knock_offset = offset
	_apply_sprite_position()


func _apply_sprite_position() -> void:
	_sprite.position = Vector2(0.0, -(FLY_HEIGHT_PX if _flying else 0.0) - _drop_lift) + _knock_offset


## Fades the monster while towers cannot see it; full opacity once revealed.
## Elite affix ring (&"" hides it).
func set_affix(affix: StringName) -> void:
	_affix = affix
	_configure_nameplate(_display_name)
	if affix == &"risen":
		# A raised body stays ghostly: a pale green wash on sprite and model.
		_sprite.modulate = RISEN_TINT
		if _model != null:
			_model.set_base_tint(Color(RISEN_TINT, RISEN_MODEL_TINT_ALPHA))
		_play_body_tint(AFFIX_COLORS[&"risen"], RAISE_FLASH_SECONDS)
	elif affix == &"golden":
		_sprite.modulate = GOLDEN_TINT
		if _model != null:
			_model.set_base_tint(Color(GOLDEN_TINT, GOLDEN_MODEL_TINT_ALPHA))
		_play_body_tint(Color.WHITE, RAISE_FLASH_SECONDS)


## A monster of a dared wave: the edge of its 3D body burns in `color`.
## Example: `instance.set_dared(WaveDares.color_of(&"iron_hides"))`
func set_dared(color: Color) -> void:
	if _model != null:
		_model.set_edge_glow(color)


## Captains (2026-12-23): marks this monster as the named mini-boss
## `captain_name`: a gold crown over a tag with its name and its affixes.
## Example: `instance.set_captain("Grumble Oldtooth")`
func set_captain(captain_name: String) -> void:
	_captain_name = captain_name
	_configure_nameplate(_display_name)


## A captain's second wind: a second affix ring outside the first, both powers
## on the name tag, and a body flash in the new affix's colour.
## Example: `instance.set_second_affix(&"swift")`
func set_second_affix(affix: StringName) -> void:
	_second_affix = affix
	_configure_nameplate(_display_name)
	_play_body_tint(AFFIX_COLORS.get(affix, CAPTAIN_COLOR) as Color, CAPTAIN_FLASH_SECONDS)


## Localised name of an affix ("" for one without a name).
## Example: `MonsterInstance.affix_name(&"swift")` -> "Swift"
static func affix_name(affix: StringName) -> String:
	if not AFFIX_NAME_KEYS.has(affix):
		return ""
	return String(TranslationServer.translate(AFFIX_NAME_KEYS[affix]))


# --- Flying carrier (2026-12-18) -----------------------------------------------
const DROP_FALL_SECONDS: float = 0.32
const LAND_DUST_SECONDS: float = 0.45
const LAND_DUST_COLOR: Color = Color(0.97, 0.94, 0.86)
const CARGO_RELEASE_COLOR: Color = Color(1.0, 0.72, 0.3)


## A carrier's cargo falls in from `height` world units above its spot
## (accelerating), then kicks up a ring of dust where it lands. Under Reduce
## Motion it appears in place and only the dust shows.
## Example: `instance.play_drop_in(46.0)`
func play_drop_in(height: float) -> void:
	if ReduceMotion.enabled() or height <= 0.0:
		_play_landing_dust()
		return
	_set_drop_lift(height)
	var tween := create_tween()
	tween.tween_method(_set_drop_lift, height, 0.0, DROP_FALL_SECONDS) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_play_landing_dust)


# --- Spawn entrances (2026-12-19) ----------------------------------------------
## How a wave spawn arrives at its lane's spawn cell (play_spawn_entrance).
enum SpawnEntrance {
	PORTAL,  ## steps out of the open rift with a scale pop (walkers, brutes)
	BURROW,  ## bursts up out of the ground in a spray of dirt (critters, slimes, burrowers)
	SKY,     ## swoops down from high above to its flying height (flyers)
}
## Sky entrance: start height above the flying height (world units) and the swoop.
const SKY_ENTRANCE_HEIGHT_PX: float = 150.0
const SKY_ENTRANCE_SECONDS: float = 0.55
## Burrow entrance: the mound shows this long before the body bursts out.
const BURROW_ENTRANCE_HOLD_SECONDS: float = 0.3
var _entrance: SpawnEntrance = SpawnEntrance.PORTAL
## The burrow entrance's hold-then-emerge tween (an ambush tremor cancels it).
var _entrance_tween: Tween = null


## The entrance a wave spawn plays: flyers come from the sky, burrowers and the
## hopping or scurrying families (UnitModel3D.GaitStyle) dig up out of the
## ground, everything else steps out of the portal.
## Example: `MonsterInstance.spawn_entrance_for(&"rift_hound", false, false)` -> BURROW
static func spawn_entrance_for(monster_id: StringName, flying: bool, burrower: bool) -> SpawnEntrance:
	if flying:
		return SpawnEntrance.SKY
	if burrower:
		return SpawnEntrance.BURROW
	var model_id: StringName = UnitModel3D.MODEL_ALIAS.get(monster_id, monster_id)
	var gait: UnitModel3D.GaitStyle = UnitModel3D.gait_style_for(model_id, false)
	if gait == UnitModel3D.GaitStyle.HOP or gait == UnitModel3D.GaitStyle.SCURRY:
		return SpawnEntrance.BURROW
	return SpawnEntrance.PORTAL


## Plays a wave spawn's arrival (see SpawnEntrance). Presentation only: the
## monster walks and can be hit from the first frame. Reduce Motion: PORTAL and
## SKY appear in place; BURROW only throws up its dirt.
## Example: `instance.play_spawn_entrance(MonsterInstance.SpawnEntrance.SKY)`
func play_spawn_entrance(entrance: SpawnEntrance) -> void:
	_entrance = entrance
	match entrance:
		SpawnEntrance.SKY:
			if ReduceMotion.enabled():
				return
			_set_drop_lift(SKY_ENTRANCE_HEIGHT_PX)
			_entrance_tween = create_tween()
			_entrance_tween.tween_method(_set_drop_lift, SKY_ENTRANCE_HEIGHT_PX, 0.0, SKY_ENTRANCE_SECONDS) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		SpawnEntrance.BURROW:
			if ReduceMotion.enabled():
				var puff := create_tween()
				puff.tween_method(_set_puff_t, 1.0, 0.0, BURROW_PUFF_SECONDS)
				return
			_burrowed = true
			_burrow_time = 0.0
			_set_burrow_t(1.0)
			_entrance_tween = create_tween()
			_entrance_tween.tween_interval(BURROW_ENTRANCE_HOLD_SECONDS)
			_entrance_tween.tween_callback(set_burrowed.bind(false))
		_:
			set_body_scale(_body_scale, true)


## Ambush burrowers (2026-12-19): the body starts fully underground under the
## travelling dirt mound, whose tremor ring telegraphs the spot; the manager's
## set_burrowed(false) bursts it out. Cancels a running spawn entrance.
## Example: `instance.play_ambush_tremor()`
func play_ambush_tremor() -> void:
	if _entrance_tween != null and _entrance_tween.is_valid():
		_entrance_tween.kill()
	if _burrow_tween != null and _burrow_tween.is_valid():
		_burrow_tween.kill()
	_entrance = SpawnEntrance.BURROW
	_burrowed = true
	_burrow_time = 0.0
	_set_burrow_t(1.0)


# --- Sky drops (2026-12-20) -----------------------------------------------------
## The landing shadow: full-grown radius (world units) and colour at full growth.
const SKY_DROP_SHADOW_RADIUS_PX: float = 20.0
const SKY_DROP_SHADOW_COLOR: Color = Color(0.07, 0.05, 0.12, 0.5)
const SKY_DROP_RING_COLOR: Color = Color(1.0, 0.42, 0.3, 0.85)
## The shadow fades out over this long once the flyer has swooped down.
const SKY_DROP_SHADOW_FADE_SECONDS: float = 0.25
## 0..1 growth of the landing shadow (0 = none).
var _sky_shadow_t: float = 0.0
## True while the flyer circles out of sight above its landing spot.
var _sky_overhead: bool = false
var _sky_tween: Tween = null


## A diving flyer waits out of sight overhead while its shadow grows on the
## lane over `seconds`, with a warning ring marking where it will land;
## land_sky_drop() then swoops it down. Cancels a running spawn entrance.
## Example: `instance.play_sky_drop_warning(1.2)`
func play_sky_drop_warning(seconds: float) -> void:
	if _entrance_tween != null and _entrance_tween.is_valid():
		_entrance_tween.kill()
	if _sky_tween != null and _sky_tween.is_valid():
		_sky_tween.kill()
	_entrance = SpawnEntrance.SKY
	_sky_overhead = true
	_set_drop_lift(SKY_ENTRANCE_HEIGHT_PX)
	if _model != null:
		_model.visible = false
	else:
		_sprite.visible = false
	_set_sky_shadow_t(0.0)
	_sky_tween = create_tween()
	_sky_tween.tween_method(_set_sky_shadow_t, 0.0, 1.0, maxf(seconds, 0.01)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## The flyer swoops down from overhead onto its shadow, which then fades.
## Under Reduce Motion it appears at its flying height in place.
## Example: `instance.land_sky_drop()`
func land_sky_drop() -> void:
	if _sky_tween != null and _sky_tween.is_valid():
		_sky_tween.kill()
	_sky_overhead = false
	if _model == null:
		_sprite.visible = true
	_sky_tween = create_tween()
	if ReduceMotion.enabled():
		_set_drop_lift(0.0)
	else:
		_sky_tween.tween_method(_set_drop_lift, _drop_lift, 0.0, SKY_ENTRANCE_SECONDS) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_sky_tween.tween_method(_set_sky_shadow_t, _sky_shadow_t, 0.0, SKY_DROP_SHADOW_FADE_SECONDS)


## True while a diving flyer is still out of sight overhead.
func is_sky_drop_overhead() -> bool:
	return _sky_overhead


## Landing shadow growth, 0 (none) to 1 (full size, about to dive).
func get_sky_drop_shadow() -> float:
	return _sky_shadow_t


func _set_sky_shadow_t(value: float) -> void:
	_sky_shadow_t = value
	queue_redraw()


## A dark oval that grows on the lane under the flyer, with a pulsing warning
## ring at the full landing size.
func _draw_sky_drop_shadow() -> void:
	var r: float = SKY_DROP_SHADOW_RADIUS_PX
	_ink.pose = Transform2D(0.0, Vector2(1.0, 0.5), 0.0, Vector2.ZERO)
	var fill: Color = SKY_DROP_SHADOW_COLOR
	fill.a *= _sky_shadow_t
	_ink.circle(Vector2.ZERO, r * lerpf(0.25, 1.0, _sky_shadow_t), fill)
	if _sky_overhead:
		var ring: Color = SKY_DROP_RING_COLOR
		ring.a *= 0.5 + 0.5 * sin(_sky_shadow_t * TAU * 3.0)
		_ink.arc(Vector2.ZERO, Vector2.ONE * r, 0.0, TAU, 32, ring, 2.0)
	_ink.pose = Transform2D.IDENTITY


## The last entrance played (PORTAL until play_spawn_entrance is called).
func get_spawn_entrance() -> SpawnEntrance:
	return _entrance


## Height still to fall (0 once landed).
func get_drop_lift() -> float:
	return _drop_lift


## Landing dust progress, 1 at touchdown down to 0 (0 when idle).
func get_landing_dust() -> float:
	return _land_t


## A carrier flashes amber as its sac opens and the cargo drops.
## Example: `instance.play_cargo_release()`
func play_cargo_release() -> void:
	_play_body_tint(CARGO_RELEASE_COLOR, 0.35)


func _set_drop_lift(value: float) -> void:
	_drop_lift = value
	_apply_sprite_position()


func _play_landing_dust() -> void:
	_land_t = 1.0
	queue_redraw()
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void:
		_land_t = v
		queue_redraw(), 1.0, 0.0, LAND_DUST_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## A squashed dust ring that spreads and fades, with six puffs on its rim.
func _draw_landing_dust() -> void:
	var spread: float = 1.0 - _land_t
	var r: float = maxf(_sprite_half_size.x, 14.0) * (0.7 + spread * 0.9)
	var color := Color(LAND_DUST_COLOR, 0.9 * _land_t)
	_ink.pose = Transform2D(0.0, Vector2(1.0, 0.45), 0.0, Vector2.ZERO)
	_ink.arc(Vector2.ZERO, Vector2.ONE * r, 0.0, TAU, 32, color, 5.0 * _land_t + 1.5)
	for i: int in 6:
		var p: Vector2 = Vector2.from_angle(TAU * float(i) / 6.0 + 0.4) * r
		_ink.circle(p, 8.0 * _land_t + 2.0, color)
	_ink.pose = Transform2D.IDENTITY


## Siege breaker (2026-12-18): rears back, then lunges forward along its
## heading as the maul comes down, and springs back. Reduce Motion skips the
## lunge; the count still goes up.
## Example: `instance.play_siege_slam()`
func play_siege_slam() -> void:
	_siege_slams += 1
	play_attack()
	if _heading == Vector2.ZERO or ReduceMotion.enabled():
		return
	if _knock_tween != null and _knock_tween.is_valid():
		_knock_tween.kill()
	_knock_tween = create_tween()
	_knock_tween.tween_method(_set_knock_offset, _knock_offset, -_heading * SIEGE_REAR_PX, 0.18) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_knock_tween.tween_method(_set_knock_offset, -_heading * SIEGE_REAR_PX, _heading * SIEGE_LUNGE_PX, 0.07) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_knock_tween.tween_method(_set_knock_offset, _heading * SIEGE_LUNGE_PX, Vector2.ZERO, 0.35) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Slams played so far (for tests).
func get_siege_slams() -> int:
	return _siege_slams


## Curler: rolls the body up into a stone ball (or back out) and rings its
## feet with stone plates while curled, so "hits glance off" reads.
## Example: `instance.set_curled(true)`
func set_curled(curled: bool) -> void:
	_curled = curled
	if _model != null and is_instance_valid(_model):
		_model.set_curled(curled)
	queue_redraw()


## True while the curled look is on (for tests).
func is_curled() -> bool:
	return _curled


## Shardback: shows `count` crystals standing round its feet (one per
## stack), so a hide hardening under fast fire reads at a glance.
## Example: `instance.set_shard_stacks(3)`
func set_shard_stacks(count: int) -> void:
	_shard_stacks = maxi(0, count)
	queue_redraw()


## Crystals shown right now (for tests).
func get_shard_stacks() -> int:
	return _shard_stacks


## Shardback: a heavy hit breaks every crystal; the shards fly outward and
## fade. Under Reduce Motion they fade where they stood.
## Example: `instance.play_shard_shatter()`
func play_shard_shatter() -> void:
	_shard_shatter_count = maxi(_shard_stacks, 3)
	_shard_stacks = 0
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void:
		_shard_shatter_t = v
		queue_redraw(), 1.0, 0.0, SHARD_SHATTER_SECONDS)


## Warded: shows the amber rune ring while `charges` > 0 (0 hides it).
## Example: `instance.set_ward(1)`
func set_ward(charges: int) -> void:
	_ward_charges = maxi(0, charges)
	queue_redraw()


## Hits the drawn ward still swallows (for tests).
func get_ward_charges() -> int:
	return _ward_charges


## Warded: the ward swallowed a hit; the ring bursts into amber shards that
## fly out and fade (fade in place under Reduce Motion), leaving `remaining`.
## Example: `instance.play_ward_pop(0)`
func play_ward_pop(remaining: int) -> void:
	_ward_charges = maxi(0, remaining)
	_ward_pop_t = 1.0
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void:
		_ward_pop_t = v
		queue_redraw(), 1.0, 0.0, WARD_POP_SECONDS)


## Life of the last ward pop, 1 -> 0 (for tests).
func get_ward_pop_t() -> float:
	return _ward_pop_t


## Blinker: a violet tear closes where the monster stood (`from_world`), a
## streak fades between the two points and a ring bursts at its feet. Under
## Reduce Motion the rings fade without growing or shrinking.
## Example: `instance.play_blink(old_world_position)`
func play_blink(from_world: Vector2) -> void:
	_blink_from = from_world
	_blink_tell = 0.0
	_blink_t = 1.0
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void:
		_blink_t = v
		queue_redraw(), 1.0, 0.0, BLINK_SECONDS)


## Blinker: the rift gathers round the body before it jumps, 0 (not yet) to 1 (now).
func set_blink_tell(nearness: float) -> void:
	if nearness == _blink_tell:
		return
	_blink_tell = nearness
	queue_redraw()


func get_blink_tell() -> float:
	return _blink_tell


## Green crosses rise from a monster whose health grows back (the Regenerating affix,
## the Trollblood twist).
func set_regrowing(growing: bool) -> void:
	if growing == _regrowing:
		return
	_regrowing = growing
	_regrow_time = 0.0
	queue_redraw()


func is_regrowing() -> bool:
	return _regrowing


## Life of the current blink tear, 1 -> 0 (for tests).
func get_blink_t() -> float:
	return _blink_t


## Necromancer: a raise flashes its body sickly green while the dead rise.
## Example: `instance.play_raise_cast()`
func play_raise_cast() -> void:
	_play_body_tint(AFFIX_COLORS[&"risen"].lightened(0.2), RAISE_FLASH_SECONDS)


## Shielded affix: share of the ward left (0..1); 0 hides the bubble.
func set_shield_fraction(fraction: float) -> void:
	_shield_fraction = clampf(fraction, 0.0, 1.0)
	queue_redraw()


func get_shield_fraction() -> float:
	return _shield_fraction


## The ward shatters: a blue ring bursts outward and fades.
func play_shield_break() -> void:
	_shield_fraction = 0.0
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void:
		_shield_break_t = v
		queue_redraw(), 1.0, 0.0, SHIELD_BREAK_SECONDS)


## Vampiric affix: a landed hit on the Hero heals the elite. Crimson drops
## spiral in from a wide ring and the body flashes red, so the heal reads.
## Under Reduce Motion the drops stay put and only fade.
## Example: `instance.play_vampiric_drain()`
func play_vampiric_drain() -> void:
	_drain_t = 1.0
	queue_redraw()
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void:
		_drain_t = v
		queue_redraw(), 1.0, 0.0, VAMPIRIC_DRAIN_SECONDS).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_play_body_tint(AFFIX_COLORS[&"vampiric"].lightened(0.3), VAMPIRIC_DRAIN_SECONDS)


## Drain progress, 1 when a drain starts down to 0 (0 when idle).
func get_drain_progress() -> float:
	return _drain_t


## Draws the whole body (sprite, rings, 3D model) at `body_scale`; a Splitting
## elite's brood uses 0.7. `pop` springs it in from 30% of that size (skipped
## under Reduce Motion).
## Example: `instance.set_body_scale(0.7, true)`
func set_body_scale(body_scale: float, pop: bool = false) -> void:
	_body_scale = body_scale
	if pop and not ReduceMotion.enabled():
		_apply_body_scale(body_scale * SPLIT_POP_START)
		var tween := create_tween()
		tween.tween_method(_apply_body_scale, body_scale * SPLIT_POP_START, body_scale,
				SPLIT_POP_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_apply_body_scale(body_scale)


func get_body_scale() -> float:
	return _body_scale


func _apply_body_scale(value: float) -> void:
	scale = Vector2(value, value)
	if _model != null:
		_model.set_body_scale(value)


func get_affix() -> StringName:
	return _affix


func set_stealth_hidden(hidden: bool) -> void:
	modulate.a = STEALTH_HIDDEN_ALPHA if hidden else 1.0
	if _model != null:
		_model.set_alpha(modulate.a)


# --- Mire Maw (2026-12-27, boss blueprints) -------------------------------------
## The tongue takes GULP_DELAY to reach it, then drags it in.
const GULP_DELAY: float = 0.1
const GULP_SECONDS: float = 0.24
const GULP_BODY_SCALE: float = 0.35
const SPIT_ARC_PX: float = 60.0
## Where it was swallowed: the ground under the mouth, and the mouth's height.
var _maw_foot: Vector2 = Vector2.INF
var _maw_height: float = 0.0
## Out of sight inside the maw.
var _in_maw: bool = false


## Pulled off the road into a mouth `height` world units over `foot`, shrinking,
## then out of sight until play_spit_out(). Reduce Motion: gone at once.
## Example: instance.play_swallowed(tower.global_position, 60.0)
func play_swallowed(foot: Vector2, height: float) -> void:
	_maw_foot = foot
	_maw_height = height
	if ReduceMotion.enabled():
		_set_in_maw(true)
		return
	var tween: Tween = _start_maw_tween()
	tween.tween_interval(GULP_DELAY)
	tween.tween_method(_set_maw_pull.bind(global_position, 0.0), 0.0, 1.0, GULP_SECONDS) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_set_in_maw.bind(true))


## Flies out of the mouth onto `landing`, the monster's new spot, in `seconds`.
## Does nothing if no mouth was shown taking it.
func play_spit_out(landing: Vector2, seconds: float) -> void:
	if _maw_foot == Vector2.INF:
		return
	_set_in_maw(false)
	if ReduceMotion.enabled():
		_set_maw_pull(0.0, landing, 0.0)
		return
	_set_maw_pull(1.0, landing, SPIT_ARC_PX)
	var tween: Tween = _start_maw_tween()
	tween.tween_method(_set_maw_pull.bind(landing, SPIT_ARC_PX), 1.0, 0.0, seconds)
	tween.tween_callback(_play_landing_dust)


func is_in_maw() -> bool:
	return _in_maw


func _start_maw_tween() -> Tween:
	if _knock_tween != null and _knock_tween.is_valid():
		_knock_tween.kill()
	_knock_tween = create_tween()
	return _knock_tween


## 0 = on the road at `spot`, 1 = in the mouth.
func _set_maw_pull(t: float, spot: Vector2, arc: float) -> void:
	_set_knock_offset((_maw_foot - spot) * t)
	_set_drop_lift(_maw_height * t + arc * sin(PI * t))
	_apply_body_scale(_body_scale * lerpf(1.0, GULP_BODY_SCALE, t))


func _set_in_maw(inside: bool) -> void:
	_in_maw = inside
	visible = not inside
	if _model != null:
		_model.visible = not inside


# --- Burrow (2026-12-07, monster roles) ---------------------------------------
## Seconds the body takes to sink into the ground / pop back out.
const BURROW_SINK_SECONDS: float = 0.3
const BURROW_EMERGE_SECONDS: float = 0.28
## How far (world units) the 3D model sinks below the ground when fully under.
const BURROW_DEPTH_PX: float = 46.0
## Dirt-mound size relative to the sprite half-width (never smaller than
## BURROW_MOUND_MIN_RADIUS_PX, so it reads at the default mission zoom), and
## its colours.
const BURROW_MOUND_WIDTH: float = 1.05
const BURROW_MOUND_MIN_RADIUS_PX: float = 20.0
## Vertical squash of the mound dome (1 = round, lower = flatter).
const BURROW_MOUND_SQUASH: float = 0.72
const BURROW_MOUND_RIM: Color = Color(0.16, 0.1, 0.06, 0.9)
## Furrow of churned dirt left behind the mound: patch count and spacing
## (in mound radii).
const BURROW_FURROW_PATCHES: int = 5
const BURROW_FURROW_SPACING: float = 0.75
## Tremor ring pulsing out from the mound: seconds per pulse.
const BURROW_TREMOR_SECONDS: float = 0.7
const BURROW_MOUND_DARK: Color = Color(0.29, 0.2, 0.13)
const BURROW_MOUND_MID: Color = Color(0.48, 0.34, 0.21)
const BURROW_MOUND_LIGHT: Color = Color(0.66, 0.5, 0.32)
## Dirt clods thrown up when it digs in or bursts out.
const BURROW_PUFF_SECONDS: float = 0.45
const BURROW_PUFF_CLODS: int = 9
var _burrowed: bool = false
## 0 on the surface .. 1 fully underground (tweened).
var _burrow_t: float = 0.0
var _burrow_tween: Tween = null
## Seconds underground, for the mound's crumb wobble.
var _burrow_time: float = 0.0
## 1 -> 0 while the dirt puff plays.
var _puff_t: float = 0.0


## Burrower: sinks the body into the ground behind a travelling dirt mound
## (true) or bursts back out of it (false), throwing up dirt either way.
## Reduce Motion snaps the sink and skips the clods.
## Example: entity.monster_instance.set_burrowed(true)
func set_burrowed(burrowed: bool) -> void:
	if burrowed == _burrowed:
		return
	_burrowed = burrowed
	_burrow_time = 0.0
	if _burrow_tween != null and _burrow_tween.is_valid():
		_burrow_tween.kill()
	var target: float = 1.0 if burrowed else 0.0
	if ReduceMotion.enabled():
		_set_burrow_t(target)
		return
	_burrow_tween = create_tween()
	if burrowed:
		_burrow_tween.tween_method(_set_burrow_t, _burrow_t, target, BURROW_SINK_SECONDS) 				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		_burrow_tween.tween_method(_set_burrow_t, _burrow_t, target, BURROW_EMERGE_SECONDS) 				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var puff := create_tween()
	puff.tween_method(_set_puff_t, 1.0, 0.0, BURROW_PUFF_SECONDS)


## True while the monster is underground (set_burrowed(true)).
func is_burrowed() -> bool:
	return _burrowed


## 0 on the surface .. 1 fully underground.
func get_burrow_depth() -> float:
	return _burrow_t


func _set_burrow_t(value: float) -> void:
	_burrow_t = value
	_sprite.visible = _model == null and _burrow_t < 0.5
	if _model != null:
		_model.set_alpha(clampf((1.0 - _burrow_t) / 0.35, 0.0, 1.0))
	queue_redraw()


func _set_puff_t(value: float) -> void:
	_puff_t = value
	queue_redraw()


## Radius (px) of the travelling dirt mound for a sprite of `half_width`:
## scales with the monster but never drops below BURROW_MOUND_MIN_RADIUS_PX.
## Example: MonsterInstance.burrow_mound_radius(16.0) -> 20.0
static func burrow_mound_radius(half_width: float) -> float:
	return maxf(half_width * BURROW_MOUND_WIDTH, BURROW_MOUND_MIN_RADIUS_PX)


## The travelling dirt mound plus the clods thrown up on a dig or emerge.
## Underground it draws, back to front: a furrow of churned dirt trailing
## behind along the heading, a pulsing tremor ring, the shadowed dome with a
## dark rim, and crumbs bouncing off the top.
func _draw_burrow() -> void:
	var feet := Vector2(0.0, _sprite_half_size.y * 0.75)
	var w: float = burrow_mound_radius(_sprite_half_size.x)
	var grow: float = clampf(_burrow_t, 0.0, 1.0)
	var still: bool = ReduceMotion.enabled()
	if grow > 0.0:
		var bob: float = 0.0 if still else sin(_burrow_time * 14.0) * 1.5
		# Furrow: churned patches behind the mound, fading and shrinking.
		var back: Vector2 = -_heading if _heading != Vector2.ZERO else Vector2.LEFT
		for i: int in BURROW_FURROW_PATCHES:
			var k: float = float(i + 1)
			var fade: float = 1.0 - k / float(BURROW_FURROW_PATCHES + 1)
			var at: Vector2 = feet + back * w * BURROW_FURROW_SPACING * k * Vector2(1.0, AFFIX_RING_Y_SQUASH)
			var r: float = w * (0.62 - 0.07 * k) * grow
			_ink.pose = Transform2D(0.0, Vector2(1.0, AFFIX_RING_Y_SQUASH), 0.0, at)
			_ink.circle(Vector2.ZERO, r, Color(BURROW_MOUND_DARK, 0.75 * fade))
			_ink.circle(Vector2(-r * 0.2, -r * 0.25), r * 0.55, Color(BURROW_MOUND_MID, 0.7 * fade))
		# Tremor ring: grows and fades once per BURROW_TREMOR_SECONDS.
		_ink.pose = Transform2D(0.0, Vector2(1.0, AFFIX_RING_Y_SQUASH), 0.0, feet)
		if not still:
			var p: float = fmod(_burrow_time, BURROW_TREMOR_SECONDS) / BURROW_TREMOR_SECONDS
			_ink.arc(Vector2.ZERO, Vector2.ONE * (w * (1.1 + 0.9 * p) * grow), 0.0, TAU, 32, Color(BURROW_MOUND_LIGHT, 0.55 * (1.0 - p)), 2.5)
		_ink.circle(Vector2.ZERO, w * 1.3 * grow, Color(0.0, 0.0, 0.0, 0.3))
		# Dome with a dark rim so it stands off the painted ground.
		_ink.pose = Transform2D(0.0, Vector2(1.0, BURROW_MOUND_SQUASH), 0.0, feet + Vector2(0.0, -3.0 + bob * 0.3))
		_ink.circle(Vector2.ZERO, w * 1.08 * grow, BURROW_MOUND_RIM)
		_ink.circle(Vector2.ZERO, w * grow, BURROW_MOUND_DARK)
		_ink.circle(Vector2(0.0, -w * 0.12), w * 0.8 * grow, BURROW_MOUND_MID)
		_ink.circle(Vector2(-w * 0.28, -w * 0.38), w * 0.38 * grow, BURROW_MOUND_LIGHT)
		_ink.circle(Vector2(w * 0.3, -w * 0.15), w * 0.2 * grow, BURROW_MOUND_LIGHT)
		_ink.pose = Transform2D.IDENTITY
		for i: int in 6:
			var a: float = float(i) * 1.7 + _burrow_time * 5.0
			var c := feet + Vector2(cos(a) * w * 0.8,
					-absf(sin(a * 1.3)) * w * 0.5 - w * 0.4) * grow
			_ink.circle(c, 3.2 * grow, BURROW_MOUND_DARK if i % 2 == 0 else BURROW_MOUND_LIGHT)
	if _puff_t > 0.0 and not still:
		var t: float = 1.0 - _puff_t
		for i: int in BURROW_PUFF_CLODS:
			var a: float = PI + PI * (float(i) + 0.5) / float(BURROW_PUFF_CLODS)
			var reach: float = w * (0.6 + 1.3 * t) * (0.8 + 0.4 * float(i % 3) / 2.0)
			var arc: float = 34.0 * t * (1.0 - t) * 4.0 * (0.6 + 0.4 * float(i % 2))
			var c := feet + Vector2(cos(a) * reach, sin(a) * reach * 0.35 - arc)
			var col: Color = BURROW_MOUND_MID if i % 3 else BURROW_MOUND_DARK
			_ink.circle(c, (4.5 - 2.2 * t), Color(col, _puff_t))


## Boss phase 2: swells the body to ENRAGE_SCALE (a springy pop, or instantly
## under ReduceMotion), flashes it red and shows the enrage ring from now on.
func set_enraged() -> void:
	if _enraged:
		return
	_enraged = true
	var target: float = _body_scale * ENRAGE_SCALE
	if ReduceMotion.enabled():
		set_body_scale(target)
	else:
		var from: float = _body_scale
		_body_scale = target
		var tween := create_tween()
		tween.tween_method(_apply_body_scale, from, target, ENRAGE_SWELL_SECONDS) 				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_play_body_tint(ENRAGE_COLOR, ENRAGE_FLASH_SECONDS)
	queue_redraw()


## True once set_enraged() has run (boss phase 2).
func is_enraged() -> bool:
	return _enraged


## Brief green pulse when a healer's pulse restores this monster's HP.
func play_heal_glow() -> void:
	_play_body_tint(HEAL_GLOW_COLOR, HEAL_GLOW_SECONDS)


## The hero's bonus damage told on the body: silver on an elite (1), gold and longer on
## a boss (2), like the mark beside the number.
func play_bonus_flash(tier: int) -> void:
	_play_body_tint(BOSS_BADGE_COLOR if tier >= 2 else ELITE_BADGE_COLOR, 0.35 if tier >= 2 else 0.22)


## Tints the sprite (self_modulate) and the 3D model, fading back to white.
func _play_body_tint(color: Color, seconds: float) -> void:
	if _heal_tween != null and _heal_tween.is_valid():
		_heal_tween.kill()
	_sprite.self_modulate = color
	if _model != null:
		_model.play_tint(Color(color, 0.6), seconds)
	_heal_tween = create_tween()
	_heal_tween.tween_property(_sprite, "self_modulate", Color.WHITE, seconds)


## display_name: MonsterResource.display_name — only consulted for BOSS
## (tier == 2); ignored for STANDARD/ELITE, which get no nameplate at MVP.
## Sets the displayed texture for the given monster_id and scales it to fit
## the grid (see TARGET_LONG_EDGE_BY_TIER). Logs a warning and leaves the
## sprite empty if no art exists for that id yet.
func configure(monster_id: StringName, tier: int = 0, display_name: String = "") -> void:
	_tier = tier
	_display_name = display_name
	_configure_model(monster_id, tier)
	if _configure_sheet(monster_id, tier):
		_configure_nameplate(display_name)
		_hide_2d_body()
		return
	var texture: Texture2D = MONSTER_TEXTURES.get(monster_id, null)
	if texture == null:
		push_warning("[MonsterInstance] no art authored for monster_id '%s'" % monster_id)
		_sprite.texture = null
		_nameplate.visible = false
		queue_redraw()
		return
	_sprite.texture = texture
	var target_long_edge: float = TARGET_LONG_EDGE_BY_TIER.get(tier, 64.0)
	var longest_edge: float = maxf(texture.get_width(), texture.get_height())
	var uniform_scale: float = target_long_edge / longest_edge
	_sprite.scale = Vector2(uniform_scale, uniform_scale)
	_sprite_half_size = Vector2(texture.get_width(), texture.get_height()) * uniform_scale * 0.5
	_update_ground_shadow()
	_hide_2d_body()

	_configure_nameplate(display_name)
	queue_redraw()


## Renders this monster in 3D (see _scenery). Call before configure(); null
## (no mission scenery) keeps the 2D sprite.
func set_scenery(scenery: Hd2dScenery) -> void:
	_scenery = scenery


## Killed (not breached): the 3D body plays its death (UnitModel3D.play_death)
## where it fell and frees itself; this instance lets go of it, so freeing the
## monster no longer takes the body with it. Returns false (and does nothing)
## for a 2D monster.
## Example: `ev.body_3d = entity.monster_instance.play_death()`
func play_death() -> bool:
	if _model == null or not is_instance_valid(_model):
		return false
	var body: UnitModel3D = _model
	_model = null
	body.play_death(FLY_HEIGHT_PX if _flying else 0.0, _tier == 2)
	return true


## The 3D body strikes in its family's style (UnitModel3D.play_attack): at
## the Hero, a tower or the gate. Does nothing for a 2D monster.
## Example: `instance.play_attack()`
func play_attack() -> void:
	if _model != null and is_instance_valid(_model):
		_model.play_attack(_flying)


## Breached (reached the gate): the 3D body strikes the gate, then fades and
## frees itself; this instance lets go of it like play_death(). Returns false
## (and does nothing) for a 2D monster.
## Example: `entity.monster_instance.play_breach()`
func play_breach() -> bool:
	if _model == null or not is_instance_valid(_model):
		return false
	var body: UnitModel3D = _model
	_model = null
	body.play_gate_strike(_flying)
	return true


## The 3D model, or null when this monster renders in 2D.
func get_model_3d() -> UnitModel3D:
	return _model


func _configure_model(monster_id: StringName, tier: int) -> void:
	_free_model()
	if _scenery == null or not UnitModel3D.has_model(monster_id):
		return
	_model = UnitModel3D.new()
	_model.name = "UnitModel3D_%d" % get_instance_id()
	_scenery.get_dynamic_root().add_child(_model)
	_model.build(monster_id, TARGET_LONG_EDGE_BY_TIER.get(tier, 64.0) / TARGET_LONG_EDGE_BY_TIER[0])
	_model.set_flying(_flying)
	_flyer_top = flyer_top(_model.bounds(), _scenery.get_z_stretch())
	_boss_top = head_top(_model.bounds(), _scenery.get_z_stretch()) if tier == 2 else 0.0


## How far up the screen from its ground point the head of a standing 3D body reaches.
static func head_top(box: AABB, z_stretch: float) -> float:
	var sin_pitch: float = 1.0 / maxf(z_stretch, 1.0)
	return box.end.y * sqrt(1.0 - sin_pitch * sin_pitch)


## How far up the screen from its ground point a 3D flyer reaches: its back, or its
## far wing, which a camera looking down draws higher. `box` faces +X, wings along Z.
static func flyer_top(box: AABB, z_stretch: float) -> float:
	var sin_pitch: float = 1.0 / maxf(z_stretch, 1.0)
	var cos_pitch: float = sqrt(1.0 - sin_pitch * sin_pitch)
	return maxf((FLY_HEIGHT_PX + box.end.y) * cos_pitch,
			(FLY_HEIGHT_PX + box.get_center().y) * cos_pitch + box.size.z * 0.5 * sin_pitch)


## With a 3D model the sprite and its 2D contact shadow give way (the model
## casts a real shadow); the sprite stays configured for its half-size.
func _hide_2d_body() -> void:
	if _model == null:
		return
	_sprite.visible = false
	var shadow := get_node_or_null(^"GroundShadow") as CanvasItem
	if shadow != null:
		shadow.visible = false


func _free_model() -> void:
	if _model != null and is_instance_valid(_model):
		_model.queue_free()
	_model = null
	_flyer_top = 0.0
	_boss_top = 0.0


## Nameplate above the sprite: the BOSS's name, or an affixed ELITE's or
## STANDARD monster's tag ("Shielded Goblin Brute") in its affix colour.
## Others get none.
func _configure_nameplate(display_name: String) -> void:
	var text: String = affix_tag_text(_affix, display_name) if _tier != 2 else ""
	if _tier == 2:
		text = display_name
	elif _captain_name != "":
		text = _captain_name + "\n" + affix_name(_affix)
		if _second_affix != &"":
			text += " + " + affix_name(_second_affix)
	if text != "":
		_nameplate.text = text
		_nameplate.visible = true
		if _tier != 2:
			var color: Color = AFFIX_COLORS.get(_affix, Color.WHITE)
			if _captain_name != "":
				color = CAPTAIN_COLOR
				_nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_nameplate.add_theme_color_override(&"font_color", color.lightened(0.4))
			_nameplate.add_theme_color_override(&"font_outline_color", Color(0.05, 0.05, 0.08))
			_nameplate.add_theme_constant_override(&"outline_size", 2)
			_nameplate.add_theme_stylebox_override(&"normal", _tag_plate())
			_nameplate.add_theme_font_size_override(&"font_size",
					CAPTAIN_TAG_FONT_SIZE if _captain_name != "" else AFFIX_TAG_FONT_SIZE)
		# get_minimum_size() (not .size) — recomputes synchronously from font
		# metrics the instant .text is set; .size can still reflect the
		# pre-update layout until Godot's next Control layout pass runs,
		# which would misposition/clip the nameplate on its very first frame.
		var label_size: Vector2 = _nameplate.get_minimum_size()
		# Centered horizontally, sitting just above the sprite's top edge.
		_nameplate.position = Vector2(-label_size.x * 0.5,
				-maxf(_sprite_half_size.y, _boss_top) - NAMEPLATE_Y_OFFSET - label_size.y
				- (CAPTAIN_TAG_LIFT if _captain_name != "" else 0.0))
		_tag_y = _nameplate.position.y
	else:
		_nameplate.visible = false

	queue_redraw()


static var _plate: StyleBoxFlat = null


## Shared by every tag.
static func _tag_plate() -> StyleBoxFlat:
	if _plate == null:
		_plate = StyleBoxFlat.new()
		_plate.bg_color = TAG_PLATE
		_plate.set_corner_radius_all(4)
		_plate.content_margin_left = 5.0
		_plate.content_margin_right = 5.0
	return _plate


## How much its name tag matters where several overlap: 0 = it shows none.
func tag_rank() -> int:
	if not _nameplate.visible:
		return 0
	return 3 if _tier == 2 else (2 if _captain_name != "" else 1)


## The name tag's place on the map.
func tag_rect() -> Rect2:
	return get_global_transform() * Rect2(_nameplate.position, _nameplate.get_minimum_size())


func is_tag_covered() -> bool:
	return _tag_covered


## Fades the name tag out while a more important one lies over it, and back in.
func set_tag_covered(covered: bool) -> void:
	if covered == _tag_covered:
		return
	_tag_covered = covered
	create_tween().tween_property(_nameplate, "modulate:a", 0.0 if covered else 1.0, TAG_FADE_SECONDS)


## Near the top of the screen the name of a boss or captain slides down over its body
## instead of hiding under the boss bar.
func _keep_tag_on_screen() -> void:
	if not _nameplate.visible or (_tier != 2 and _captain_name == ""):
		return
	var on_screen: Transform2D = get_global_transform_with_canvas()
	var top: float = (on_screen * Vector2(0.0, _tag_y)).y
	var y: float = _tag_y + maxf(0.0, TAG_SCREEN_TOP - top) / on_screen.get_scale().y
	if not is_equal_approx(y, _nameplate.position.y):
		_nameplate.position.y = y
		queue_redraw()


## Uses the monster's sprite sheet (CreatureAtlasMapping) when it has a walk
## clip. Returns false (caller falls back to the static image) when there is no
## mapping, no sheet texture, or the sheet would slice into implausible frames.
func _configure_sheet(monster_id: StringName, tier: int) -> bool:
	var mapping: CreatureAtlasMappingResource = GGameDataRegistry.get_creature_atlas_mapping(monster_id)
	if mapping == null or mapping.atlas_texture == null or mapping.get_animation_clip(&"walk") == null:
		return false
	var columns: int = maxi(mapping.atlas_columns, 1)
	var rows: int = maxi(mapping.atlas_rows, 1)
	var frame_size := Vector2(mapping.atlas_texture.get_width() / float(columns), mapping.atlas_texture.get_height() / float(rows))
	# A single painting mislabelled as a strip would slice into slivers.
	if frame_size.x < 16.0 or frame_size.y < 16.0 or frame_size.x / frame_size.y > 3.0 or frame_size.y / frame_size.x > 3.0:
		return false
	_clips.clear()
	for clip: CreatureAnimationClip in mapping.animation_clips:
		_clips[clip.clip_name] = clip
	_sprite.texture = mapping.atlas_texture
	_sprite.hframes = columns
	_sprite.vframes = rows
	var uniform_scale: float = TARGET_LONG_EDGE_BY_TIER.get(tier, 64.0) / maxf(frame_size.x, frame_size.y)
	_sprite.scale = Vector2(uniform_scale, uniform_scale)
	_sprite_half_size = frame_size * uniform_scale * 0.5
	_update_ground_shadow()
	_anim_time = 0.0
	_has_last_position = false
	_show_clip(&"idle" if _clips.has(&"idle") else &"walk", 0.0)
	return true


## True when this monster animates from a sprite sheet.
func is_sheet_animated() -> bool:
	return not _clips.is_empty()


## Turns the 3D body toward `direction` whenever it stands still; ZERO stops
## that. MonsterManager calls this every visual-sync pass (taunted monsters
## face the Hero).
## Example: `instance.look_toward(hero_position - global_position)`
func look_toward(direction: Vector2) -> void:
	_look = direction


## Called once per frame by MonsterManager._pass3c_visual_sync() -- monsters
## never run their own _process (ADR-0006 per_monster_physics_process rule).
## Walking vs standing and facing come from how far this instance actually
## moved since the last call; `preparing` (an attack wind-up) shows the
## sheet's attack_prepare clip when it has one.
func advance_animation(delta: float, preparing: bool = false) -> void:
	_keep_tag_on_screen()
	var moved: Vector2 = global_position - _last_position if _has_last_position else Vector2.ZERO
	_last_position = global_position
	_has_last_position = true
	if moved.length() > WALK_MOVE_EPSILON:
		_heading = moved.normalized()
	if _guard_wall != GUARD_WALL_OFF:
		_guard_time += delta
		queue_redraw()  # follows the heading; pulses while guarding
	if _heal_radius_cells > 0 or _heal_wave_t > 0.0:
		_heal_time += delta
		_heal_wave_t = maxf(0.0, _heal_wave_t - delta / HEAL_WAVE_SECONDS)
		queue_redraw()  # marker bob and pulse wave
	if _affix == &"golden":
		_golden_time += delta
		queue_redraw()  # circling glints
	if _regrowing:
		_regrow_time += delta
		queue_redraw()  # rising crosses
	if _carried_gold > 0:
		_sack_time += delta
		queue_redraw()  # sack bob and glint
	if _windup_t >= 0.0 or _sprinting or _rushing:
		_charge_time += delta
		queue_redraw()  # arrow fill and sprint streaks
	if _clips.is_empty() and _model == null:
		return
	if _burrowed:
		_burrow_time += delta
		queue_redraw()  # crumb wobble
	if _model != null:
		var lift: float = (FLY_HEIGHT_PX if _flying else 0.0) - BURROW_DEPTH_PX * _burrow_t + _drop_lift
		var shown: Vector2 = global_position + _knock_offset
		shown += charge_tremble(_windup_t, _charge_time)
		if _look != Vector2.ZERO and moved.length() <= WALK_MOVE_EPSILON:
			_model.turn_toward(_look, delta, _scenery.get_z_stretch())
		_model.advance(_scenery.to_world(shown, _scenery.ground_height(shown) + lift),
				moved, delta, _scenery.get_z_stretch())
		if _sky_overhead or _in_maw:
			_model.visible = false  # a diving flyer stays out of sight until it swoops
	if _clips.is_empty():
		return
	if absf(moved.x) > WALK_MOVE_EPSILON:
		_sprite.flip_h = moved.x < 0.0  # sheets face right
	var clip_name: StringName = &"idle"
	if preparing and _clips.has(&"attack_prepare"):
		clip_name = &"attack_prepare"
	elif moved.length() > WALK_MOVE_EPSILON:
		clip_name = &"walk"
	_show_clip(clip_name if _clips.has(clip_name) else &"walk", delta)


## Advances (or switches to) `clip_name` and sets the sprite's frame.
func _show_clip(clip_name: StringName, delta: float) -> void:
	if clip_name != _anim_clip:
		_anim_clip = clip_name
		_anim_time = 0.0
	else:
		_anim_time += delta
	var clip: CreatureAnimationClip = _clips.get(clip_name)
	if clip == null:
		return
	var step: int = int(_anim_time * clip.fps)
	var offset: int = step % maxi(clip.frame_count, 1) if clip.loop else mini(step, clip.frame_count - 1)
	_sprite.frame = clampi(clip.start_frame + offset, 0, _sprite.hframes * _sprite.vframes - 1)


## Name of the clip currently shown (for tests).
func get_current_clip() -> StringName:
	return _anim_clip


func _exit_tree() -> void:
	_kill_resolve_tween()
	if _knock_tween != null and _knock_tween.is_valid():
		_knock_tween.kill()


## The 3D model lives outside this node, so it goes when this node is freed;
## not on _exit_tree, which also fires when a mission reparent()s the entity
## into its monster container.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_model()


## 0 at the start of the wind-up, 1 when it fires. A zero-length wind-up reads as complete.
static func windup_progress(remaining: float, total: float) -> float:
	if total <= 0.0:
		return 1.0
	return clampf(1.0 - remaining / total, 0.0, 1.0)


## Radius of the reach circle: the same WorldRange circle the attack check uses (option C).
static func reach_radius(range_cells: int) -> float:
	return WorldRange.radius_px(range_cells)


## 0..1 pulse at TELEGRAPH_PULSE_HZ; a steady 0.5 under reduced motion.
static func pulse_amount(elapsed: float) -> float:
	if ReduceMotion.enabled():
		return 0.5
	return 0.5 + 0.5 * sin(TAU * TELEGRAPH_PULSE_HZ * elapsed)


## Driven every frame by MonsterManager._pass3c_visual_sync while a Hero wind-up is in flight.
## `center_offset` is the vector from this node to the CENTER of the monster's grid cell (the
## Hero-hit range check is made from that cell), so the outline matches what the simulation judges.
func set_windup_telegraph(progress: float, range_cells: int, center_offset: Vector2, delta: float) -> void:
	if not _telegraph_active:
		_telegraph_time = 0.0
	_kill_resolve_tween()
	_resolve_alpha = 0.0
	_telegraph_active = true
	_telegraph_progress = progress
	_telegraph_range_cells = range_cells
	_telegraph_center_offset = center_offset
	_telegraph_time += delta
	_sprite.modulate = Color.WHITE.lerp(TELEGRAPH_COLOR, pulse_amount(_telegraph_time) * TELEGRAPH_TINT_STRENGTH)
	queue_redraw()


## Ends the live telegraph. Deliberately leaves a running resolve fade alone: the wind-up state
## clears in the same frame it resolves, and the hit/whiff confirmation must outlive it.
func clear_windup_telegraph() -> void:
	if not _telegraph_active:
		return
	_telegraph_active = false
	_sprite.modulate = Color.WHITE
	queue_redraw()


## Hit: the outline flashes solid red then clears. Whiff: it fades to neutral grey (the player's
## "I dodged it" confirmation). Reuses the geometry of the last telegraph.
func play_windup_resolved(hit: bool) -> void:
	if not is_inside_tree():
		return
	play_attack()
	_kill_resolve_tween()
	_resolve_hit = hit
	_resolve_alpha = 1.0
	var duration: float = RESOLVE_HIT_DURATION if hit else RESOLVE_WHIFF_DURATION
	_resolve_tween = create_tween()
	_resolve_tween.tween_method(_set_resolve_alpha, 1.0, 0.0, duration)
	queue_redraw()


## Boss attack warnings (2026-12-23): the red marking under the tower a blow
## is about to land on. Fed every frame by MonsterManager._sync_tower_mark;
## `tower_center` is the tower's flat-map centre (a hilltop is lifted here).
## Example: `instance.set_tower_mark(0.5, tower_center, delta)`
func set_tower_mark(progress: float, tower_center: Vector2, delta: float) -> void:
	if _tower_mark_t < 0.0:
		_tower_mark_time = 0.0
	_tower_mark_t = progress
	_tower_mark_time += delta
	_tower_mark_offset = tower_center - global_position
	if _scenery != null:
		_tower_mark_offset.y -= _scenery.screen_lift(tower_center)
	queue_redraw()


## Drops the marking with no outcome (nothing is winding up any more).
func clear_tower_mark() -> void:
	if _tower_mark_t < 0.0:
		return
	_tower_mark_t = -1.0
	queue_redraw()


## Ends the marking with its outcome: a red burst when the blow landed, a grey
## broken ring when a stun stopped it.
func end_tower_mark(landed: bool) -> void:
	_tower_mark_t = -1.0
	_tower_mark_landed = landed
	if not is_inside_tree():
		return
	if _tower_mark_tween != null and _tower_mark_tween.is_valid():
		_tower_mark_tween.kill()
	_tower_mark_tween = create_tween()
	_tower_mark_tween.tween_method(_set_tower_mark_fade, 1.0, 0.0, TOWER_MARK_FADE_SECONDS)


func _set_tower_mark_fade(value: float) -> void:
	_tower_mark_fade = value
	queue_redraw()


## Progress 0..1 of the marking under the threatened tower, -1 when none.
func get_tower_mark_progress() -> float:
	return _tower_mark_t


## Boss Wrath: the cracking circle round this boss, and a tremble that grows as
## the slam nears (skipped under Reduce Motion). Fed every frame by
## MonsterManager._sync_wrath until end_wrath().
## Example: `instance.set_wrath(0.5, 216.0, delta)`
func set_wrath(progress: float, radius: float, delta: float) -> void:
	if _wrath_t < 0.0:
		_wrath_time = 0.0
	_wrath_t = progress
	_wrath_radius = radius
	_wrath_time += delta
	if not ReduceMotion.enabled():
		_set_knock_offset(Vector2(sin(_wrath_time * 70.0), 0.4 * sin(_wrath_time * 53.0))
				* WRATH_TREMBLE_PX * progress)
	queue_redraw()


## Ends the Wrath: the slam lunge and a shock ring when it landed, a circle
## falling apart when the player broke it.
func end_wrath(landed: bool) -> void:
	_wrath_t = -1.0
	_wrath_landed = landed
	_set_knock_offset(Vector2.ZERO)
	if not is_inside_tree():
		return
	if landed:
		play_siege_slam()
	create_tween().tween_method(_set_wrath_fade, 1.0, 0.0, WRATH_FADE_SECONDS)


func _set_wrath_fade(value: float) -> void:
	_wrath_fade = value
	queue_redraw()


## Progress 0..1 of the Wrath circle, -1 when none.
func get_wrath_progress() -> float:
	return _wrath_t


## The ground a boss's charge is about to cover, as points relative to this
## monster; drawn as a red lane while set_charge reports a wind-up.
func set_charge_lane(points: PackedVector2Array) -> void:
	_charge_lane = points


func is_windup_telegraph_active() -> bool:
	return _telegraph_active


func get_windup_progress() -> float:
	return _telegraph_progress


func get_resolve_alpha() -> float:
	return _resolve_alpha


func _set_resolve_alpha(value: float) -> void:
	_resolve_alpha = value
	queue_redraw()


func _kill_resolve_tween() -> void:
	if _resolve_tween != null and _resolve_tween.is_valid():
		_resolve_tween.kill()
	_resolve_tween = null


## Shows `statuses` (ids from STATUS_ORDER) as pips; redraws only on change.
## MonsterManager calls this every visual-sync pass.
func set_statuses(statuses: Array[StringName]) -> void:
	if statuses == _statuses:
		return
	_statuses = statuses.duplicate()
	queue_redraw()


func get_statuses() -> Array[StringName]:
	return _statuses


## Shield-bearer: shows its shield wall at `level` (GUARD_WALL_* constants).
## MonsterManager calls this every visual-sync pass; redraws only on change.
## Example: set_guard_wall(GUARD_WALL_GUARDING) while monsters walk behind it.
func set_guard_wall(level: int) -> void:
	if level == _guard_wall:
		return
	_guard_wall = level
	queue_redraw()


func get_guard_wall() -> int:
	return _guard_wall


## Healer: shows its heal circle of `radius_cells` (0 hides the aura and the
## marker) with `charge` (0..1) of the way to its next pulse; `down` dims it
## while the healer is stunned. MonsterManager calls this every visual-sync
## pass; it redraws from advance_animation while the aura is on.
## Example: set_heal_aura(2, 0.5, false) half-way through a 3 s interval.
func set_heal_aura(radius_cells: int, charge: float, down: bool) -> void:
	if radius_cells == _heal_radius_cells and down == _heal_down and absf(charge - _heal_charge) < 0.01:
		return
	_heal_radius_cells = maxi(radius_cells, 0)
	_heal_charge = clampf(charge, 0.0, 1.0)
	_heal_down = down
	queue_redraw()


func get_heal_aura_radius() -> int:
	return _heal_radius_cells


func get_heal_charge() -> float:
	return _heal_charge


## A healer's pulse fired: a bright ring sweeps from its feet to the rim of
## its heal circle over HEAL_WAVE_SECONDS (a single flash of the rim under
## reduced motion).
func play_heal_pulse() -> void:
	_heal_wave_t = 1.0
	queue_redraw()


## True while the pulse wave is still on screen.
func is_heal_wave_playing() -> bool:
	return _heal_wave_t > 0.0


## Guarded monster: local offset to the bearer shielding it (ZERO hides the
## link). Redraws only when the offset moves by more than half a pixel.
## Example: set_guard_link(to_local(bearer_instance.global_position)).
func set_guard_link(offset: Vector2) -> void:
	if offset.distance_squared_to(_guard_link) < 0.25 and (offset == Vector2.ZERO) == (_guard_link == Vector2.ZERO):
		return
	_guard_link = offset
	queue_redraw()


func get_guard_link() -> Vector2:
	return _guard_link


## Shield wall: a thick curved band in front of the bearer (its heading, or
## to the right before it has moved) with a pale rim and three rivets. Bright
## and pulsing while it guards someone, faint with no one behind it, dim and
## split in the middle while stunned.
func _draw_guard_wall() -> void:
	var color: Color = STATUS_COLORS[&"guard"]
	var facing: Vector2 = _heading if _heading != Vector2.ZERO else Vector2.RIGHT
	var mid: float = facing.angle()
	var center: Vector2 = _sprite.position
	var r: float = _sprite_half_size.x * GUARD_WALL_RADIUS_SCALE
	var alpha: float = 0.45
	var width: float = GUARD_WALL_WIDTH
	match _guard_wall:
		GUARD_WALL_DOWN:
			alpha = 0.3
		GUARD_WALL_GUARDING:
			alpha = 0.95
			if not ReduceMotion.enabled():
				width += 1.5 * sin(_guard_time * 5.0)
	var a0: float = mid - GUARD_WALL_HALF_SPAN
	var a1: float = mid + GUARD_WALL_HALF_SPAN
	if _guard_wall == GUARD_WALL_GUARDING:
		_ink.arc(center, Vector2.ONE * (r + 3.0), a0, a1, 24, Color(color, 0.25), width + 8.0)  # soft glow
	if _guard_wall == GUARD_WALL_DOWN:
		var gap: float = deg_to_rad(14.0)
		_ink.arc(center, Vector2.ONE * r, a0, mid - gap, 12, Color(0.05, 0.1, 0.2, alpha), width + 3.0)
		_ink.arc(center, Vector2.ONE * r, mid + gap, a1, 12, Color(0.05, 0.1, 0.2, alpha), width + 3.0)
		_ink.arc(center, Vector2.ONE * r, a0, mid - gap, 12, Color(color, alpha), width)
		_ink.arc(center, Vector2.ONE * r, mid + gap, a1, 12, Color(color, alpha), width)
		return
	_ink.arc(center, Vector2.ONE * r, a0, a1, 24, Color(0.05, 0.1, 0.2, alpha * 0.8), width + 3.0)  # dark edge
	_ink.arc(center, Vector2.ONE * r, a0, a1, 24, Color(color, alpha), width)
	_ink.arc(center, Vector2.ONE * (r + width * 0.5 - 1.0), a0, a1, 24, Color(color.lightened(0.5), alpha), 1.5)
	for k: int in 3:
		var a: float = mid + GUARD_WALL_HALF_SPAN * 0.6 * float(k - 1)
		_ink.circle(center + Vector2(cos(a), sin(a)) * r, 1.8, Color(0.15, 0.25, 0.45, alpha))


## Heal circle: faint green fill and a dashed rim at the WorldRange radius
## the pulse uses, a solid arc that fills clockwise from the top as the next
## pulse charges, and the pulse wave.
func _draw_heal_aura() -> void:
	var color: Color = HEAL_AURA_COLOR
	var dim: float = 0.45 if _heal_down else 1.0
	var r: float = WorldRange.radius_px(_heal_radius_cells)
	if _heal_radius_cells > 0:
		_ink.circle(Vector2.ZERO, r, Color(color, (0.05 + 0.07 * _heal_charge) * dim))
		var dashes: int = maxi(12, int(TAU * r / (HEAL_RIM_DASH * 2.0)))
		var step: float = TAU / float(dashes)
		for i: int in dashes:
			var a: float = float(i) * step
			_ink.arc(Vector2.ZERO, Vector2.ONE * r, a, a + step * 0.5, 3, Color(color, 0.5 * dim), 2.0)
		if _heal_charge > 0.0 and not _heal_down:
			var start: float = -PI * 0.5
			_ink.arc(Vector2.ZERO, Vector2.ONE * r, start, start + TAU * _heal_charge, 48, Color(0.05, 0.2, 0.08, 0.5), 5.0)
			_ink.arc(Vector2.ZERO, Vector2.ONE * r, start, start + TAU * _heal_charge, 48, Color(color, 0.85), 3.0)
	if _heal_wave_t > 0.0:
		var grow: float = 1.0 if ReduceMotion.enabled() else ease(1.0 - _heal_wave_t, 0.5)
		var wave_r: float = maxf(r * grow, 4.0)
		_ink.arc(Vector2.ZERO, Vector2.ONE * wave_r, 0.0, TAU, 48, Color(color.lightened(0.4), 0.9 * _heal_wave_t), 5.0)
		_ink.circle(Vector2.ZERO, wave_r, Color(color, 0.12 * _heal_wave_t))


## Priority-target marker over a healer's head: a green medic cross on a
## dark disc with a pointer underneath, bobbing gently (still under reduced
## motion, dimmed while stunned).
func _draw_heal_marker() -> void:
	var bob: float = 0.0 if ReduceMotion.enabled() else 2.5 * sin(_heal_time * 4.0)
	var c := Vector2(0.0, -_sprite_half_size.y - HEAL_MARK_GAP + bob)
	var alpha: float = 0.55 if _heal_down else 1.0
	var rad: float = HEAL_MARK_RADIUS
	_ink.polygon(PackedVector2Array([c + Vector2(-rad * 0.55, rad * 0.7), c + Vector2(rad * 0.55, rad * 0.7),
			c + Vector2(0.0, rad * 1.55)]), Color(0.04, 0.12, 0.05, 0.85 * alpha))
	_ink.circle(c, rad + 2.0, Color(0.04, 0.12, 0.05, 0.85 * alpha))
	_ink.circle(c, rad, Color(HEAL_AURA_COLOR, alpha))
	var arm: float = rad * 0.62
	var thick: float = rad * 0.42
	_ink.polygon(ShapeBatch.corners(Rect2(c + Vector2(-arm, -thick * 0.5), Vector2(arm * 2.0, thick))), Color(1, 1, 1, alpha))
	_ink.polygon(ShapeBatch.corners(Rect2(c + Vector2(-thick * 0.5, -arm), Vector2(thick, arm * 2.0))), Color(1, 1, 1, alpha))


## Guard link: a dashed pale-blue line with a dark underlay from this
## monster to the edge of the bearer shielding it, with a small shield glyph
## at the bearer end, so "kill the bearer first" reads at a glance.
func _draw_guard_link() -> void:
	var color: Color = STATUS_COLORS[&"guard"]
	var from: Vector2 = _sprite.position
	var to: Vector2 = _sprite.position + _guard_link
	var length: float = from.distance_to(to)
	var gap: float = _sprite_half_size.x * 0.6
	if length <= gap * 2.0:
		return
	var dir: Vector2 = (to - from) / length
	from += dir * gap
	to -= dir * gap
	_ink.dashed_line(from, to, Color(0.05, 0.1, 0.2, 0.45), GUARD_LINK_WIDTH + 2.0, GUARD_LINK_DASH)
	_ink.dashed_line(from, to, Color(color, 0.8), GUARD_LINK_WIDTH, GUARD_LINK_DASH)
	_ink.circle(to, 3.0, Color(color, 0.9))


## STATUS_ORDER ids for a bitmask (bit i = STATUS_ORDER[i]).
## Example: statuses_from_bits(0b10001) == [&"burn", &"stun"]
static func statuses_from_bits(bits: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for i: int in range(STATUS_ORDER.size()):
		if bits & (1 << i):
			out.append(STATUS_ORDER[i])
	return out


## Centre of the first (leftmost) pip for `count` pips: the row is centred
## over the head, lifted for flyers and stacked above a healer's cross.
## Example: two pips on a 40 px tall grounded monster -> x = -8.5, y = -30.
static func status_row_origin(count: int, half_size: Vector2, flying: bool, healer_mark: bool) -> Vector2:
	var step: float = STATUS_PIP_SIZE + STATUS_PIP_GAP
	var y: float = -half_size.y - STATUS_ROW_GAP
	if flying:
		y -= FLY_HEIGHT_PX
	if healer_mark:
		y -= HEAL_MARK_GAP + HEAL_MARK_RADIUS * 2.0
	return Vector2(-step * float(count - 1) * 0.5, y)


## Thief (2026-12-16): show a bulging gold sack with the amount over the
## head while it carries stolen gold (0 hides it). Called by MonsterManager
## when the thief grabs the gold at the gate.
## Example: set_carried_gold(15) after a Cutpurse takes 15 gold.
func set_carried_gold(amount: int) -> void:
	_carried_gold = maxi(amount, 0)
	queue_redraw()


func get_carried_gold() -> int:
	return _carried_gold


## Charger / dasher (2026-12-16): `windup_t` 0..1 while a Charger plants
## its feet before a burst (-1 when not winding up); `sprinting` while any
## dasher's burst is live. Called each tick by MonsterManager._tick_dash.
## Example: set_charge(0.5, false) halfway through a wind-up.
func set_charge(windup_t: float, sprinting: bool) -> void:
	var was_live: bool = _windup_t >= 0.0 or _sprinting
	_windup_t = clampf(windup_t, 0.0, 1.0) if windup_t >= 0.0 else -1.0
	_sprinting = sprinting
	if not was_live and (_windup_t >= 0.0 or _sprinting):
		_charge_time = 0.0
	if was_live or _windup_t >= 0.0 or _sprinting:
		queue_redraw()


## Blood Rush (difficulty rule): red speed lines and a red flash while a badly
## hurt monster runs. Called each tick by MonsterManager.
## Example: set_rushing(true)
func set_rushing(rushing: bool) -> void:
	if rushing == _rushing:
		return
	_rushing = rushing
	if rushing:
		_play_body_tint(ENRAGE_COLOR, ENRAGE_FLASH_SECONDS)
	queue_redraw()


## True while Blood Rush drives this monster (for tests).
func is_rushing() -> bool:
	return _rushing


## Wind-up progress 0..1, or -1 when not winding up (for tests).
func get_charge_progress() -> float:
	return _windup_t


## True while a dash burst is live (for tests).
func is_sprinting() -> bool:
	return _sprinting


## Sideways tremble of the 3D model while a Charger winds up: grows with
## the wind-up, none with Reduce Motion or when not winding.
## Example: charge_tremble(1.0, t) swings up to CHARGE_TREMBLE_PX.
static func charge_tremble(windup_t: float, time: float) -> Vector2:
	if windup_t < 0.0 or ReduceMotion.enabled():
		return Vector2.ZERO
	return Vector2(sin(time * 60.0) * CHARGE_TREMBLE_PX * (0.4 + 0.6 * windup_t), 0.0)


## Charge telegraph: three chevrons on the ground along the heading, filling
## from pale amber to hot red as the wind-up runs, with a dark underlay so
## the shape reads on any ground. "It is about to bolt that way."
func _draw_charge_arrow() -> void:
	var facing: Vector2 = _heading if _heading != Vector2.ZERO else Vector2.RIGHT
	var side: Vector2 = facing.orthogonal()
	var foot: Vector2 = _sprite.position + Vector2(0.0, _sprite_half_size.y * 0.55)
	var start: float = _sprite_half_size.x * 0.35
	var half_w: float = CHARGE_CHEVRON_HALF_WIDTH
	# A faint charge lane ties the chevrons to the monster about to bolt.
	var lane_end: Vector2 = foot + facing * (start + CHARGE_CHEVRON_STEP * float(CHARGE_CHEVRONS) + CHARGE_CHEVRON_DEPTH)
	_ink.line(foot, lane_end, Color(0.55, 0.08, 0.04, 0.18 + 0.22 * _windup_t), half_w * 1.6)
	for k: int in CHARGE_CHEVRONS:
		var lit: float = clampf(_windup_t * float(CHARGE_CHEVRONS) - float(k), 0.0, 1.0)
		var tip: Vector2 = foot + facing * (start + CHARGE_CHEVRON_STEP * float(k) + CHARGE_CHEVRON_DEPTH)
		var back: Vector2 = tip - facing * CHARGE_CHEVRON_DEPTH
		var pts := PackedVector2Array([back + side * half_w, tip, back - side * half_w])
		_ink.polyline(pts, Color(0.1, 0.03, 0.02, 0.55 + 0.3 * lit), CHARGE_CHEVRON_WIDTH + 4.0)
		var col: Color = CHARGE_IDLE_COLOR.lerp(CHARGE_HOT_COLOR, lit)
		if lit >= 1.0 and not ReduceMotion.enabled():
			col = col.lightened(0.25 * (0.5 + 0.5 * sin(_charge_time * 18.0)))
		_ink.polyline(pts, Color(col, 0.45 + 0.55 * lit), CHARGE_CHEVRON_WIDTH)
	# Dust kicked up by the pawing hind feet.
	if not ReduceMotion.enabled():
		for i: int in 3:
			var ph: float = fmod(_charge_time * 2.5 + float(i) / 3.0, 1.0)
			var p: Vector2 = foot - facing * (_sprite_half_size.x * 0.5 + 10.0 * ph) + side * (float(i - 1) * 7.0) \
					+ Vector2(0.0, -8.0 * ph)
			_ink.circle(p, 3.0 + 4.0 * ph, Color(0.62, 0.52, 0.38, 0.5 * (1.0 - ph)))


## Speed lines trailing behind a dashing (pale) or rushing (red) monster.
func _draw_sprint_streaks(color: Color) -> void:
	var facing: Vector2 = _heading if _heading != Vector2.ZERO else Vector2.RIGHT
	var side: Vector2 = facing.orthogonal()
	var c: Vector2 = _sprite.position
	for i: int in 4:
		var off: float = (float(i) - 1.5) * _sprite_half_size.y * 0.35
		var jig: float = 0.0 if ReduceMotion.enabled() else 6.0 * sin(_charge_time * 20.0 + float(i) * 1.7)
		var a: Vector2 = c - facing * (_sprite_half_size.x * 0.7 + jig) + side * off
		var b: Vector2 = a - facing * (CHARGE_STREAK_LENGTH * (0.7 + 0.3 * float(i % 2)))
		_ink.line(a, b, color, 2.5)


## Loot sack marker: a burlap sack bulging with gold coins on a dark disc,
## a pointer underneath and the amount beside it, bobbing like the healer's
## cross so "it has my gold, kill it" reads at a glance.
func _draw_loot_sack() -> void:
	var bob: float = 0.0 if ReduceMotion.enabled() else 2.5 * sin(_sack_time * 5.0)
	var c := Vector2(0.0, -_sprite_half_size.y - HEAL_MARK_GAP - (FLY_HEIGHT_PX if _flying else 0.0) + bob)
	var rad: float = LOOT_SACK_RADIUS
	var dark := Color(0.12, 0.08, 0.02, 0.85)
	_ink.polygon(PackedVector2Array([c + Vector2(-rad * 0.55, rad * 0.7), c + Vector2(rad * 0.55, rad * 0.7),
			c + Vector2(0.0, rad * 1.55)]), dark)
	_ink.circle(c, rad + 3.0, dark)
	_ink.circle(c, rad + 1.0, Color(LOOT_GOLD_COLOR, 0.9))
	_ink.circle(c + Vector2(0.0, rad * 0.15), rad * 0.78, LOOT_SACK_COLOR)  # sack body
	_ink.polygon(PackedVector2Array([c + Vector2(-rad * 0.3, -rad * 0.35), c + Vector2(rad * 0.3, -rad * 0.35),
			c + Vector2(rad * 0.5, -rad * 0.8), c + Vector2(-rad * 0.5, -rad * 0.8)]), LOOT_SACK_COLOR)  # neck
	_ink.line(c + Vector2(-rad * 0.32, -rad * 0.4), c + Vector2(rad * 0.32, -rad * 0.4), Color(0.3, 0.18, 0.08), 2.0)
	for coin: Vector2 in [Vector2(-0.3, -0.85), Vector2(0.1, -0.95), Vector2(0.4, -0.75)]:
		_ink.circle(c + coin * rad, rad * 0.24, LOOT_GOLD_COLOR)  # coins spilling from the neck
	var glint: float = 0.5 + 0.5 * sin(_sack_time * 6.0)
	_ink.circle(c + Vector2(-rad * 0.3, -rad * 0.05), rad * 0.16, Color(1, 0.95, 0.7, 0.4 + 0.4 * glint))
	var font: Font = ThemeDB.fallback_font
	var text: String = "%d" % _carried_gold
	var pos := c + Vector2(rad + 5.0, 5.0)
	_ink.flush(self)  # the sack goes under its text
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 18, 5, Color(0.12, 0.08, 0.02, 0.95))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 18, LOOT_GOLD_COLOR)


func _draw_status_pips() -> void:
	var step: float = STATUS_PIP_SIZE + STATUS_PIP_GAP
	var half := Vector2(_sprite_half_size.x, maxf(_sprite_half_size.y, _flyer_top - FLY_HEIGHT_PX) if _flying else _sprite_half_size.y)
	var origin: Vector2 = status_row_origin(_statuses.size(), half, _flying,
			_heal_radius_cells > 0 or _carried_gold > 0)
	for i: int in range(_statuses.size()):
		_draw_status_glyph(_statuses[i], origin + Vector2(step * i, 0.0))


func _draw_status_glyph(status: StringName, c: Vector2) -> void:
	var r: float = STATUS_PIP_SIZE * 0.5
	var color: Color = STATUS_COLORS.get(status, Color.WHITE)
	if Colourblind.enabled():
		color = Colourblind.DAMAGE.get(status, color)
	_ink.circle(c, r + 1.5, Color(0, 0, 0, 0.6))  # dark backing for contrast on any sprite
	match status:
		&"burn":
			_ink.polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.8, r * 0.7), c + Vector2(-r * 0.8, r * 0.7)]), color)
		&"poison":
			_ink.circle(c + Vector2(0, r * 0.25), r * 0.65, color)
			_ink.polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.55, 0), c + Vector2(-r * 0.55, 0)]), color)
		&"bleed":
			_ink.polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.7, 0), c + Vector2(0, r), c + Vector2(-r * 0.7, 0)]), color)
		&"slow":
			_ink.polyline(PackedVector2Array([c + Vector2(-r * 0.75, -r * 0.35), c + Vector2(0, r * 0.45), c + Vector2(r * 0.75, -r * 0.35)]), color, 2.5)
		&"stun":
			var star := PackedVector2Array()
			for k: int in range(10):
				var rad: float = r if k % 2 == 0 else r * 0.45
				var a: float = -PI * 0.5 + k * PI / 5.0
				star.append(c + Vector2(cos(a), sin(a)) * rad)
			_ink.polygon(star, color)
		&"shred":
			_ink.arc(c, Vector2.ONE * (r * 0.55), 0.0, TAU, 16, color, 2.0)
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				_ink.line(c + d * r * 0.3, c + d * r * 0.95, color, 2.0)
			_ink.circle(c, 1.5, color)
		&"chill":
			for k: int in range(3):
				var d := Vector2.from_angle(PI * 0.5 + k * PI / 3.0) * r * 0.9
				_ink.line(c - d, c + d, color, 2.0)
				var tip: Vector2 = d * 0.6
				for sgn: float in [1.0, -1.0]:
					var side: Vector2 = d.rotated(PI * 0.25 * sgn).normalized() * r * 0.3
					_ink.line(c + tip, c + tip + side, color, 1.5)
					_ink.line(c - tip, c - tip - side, color, 1.5)
		&"guard":
			_ink.polygon(PackedVector2Array([c + Vector2(-r * 0.75, -r * 0.8), c + Vector2(r * 0.75, -r * 0.8),
					c + Vector2(r * 0.7, r * 0.1), c + Vector2(0, r), c + Vector2(-r * 0.7, r * 0.1)]), color)
			_ink.line(c + Vector2(0, -r * 0.6), c + Vector2(0, r * 0.6), Color(0.15, 0.25, 0.45), 1.5)
		&"taunt":
			_ink.polygon(PackedVector2Array([c + Vector2(-r * 0.36, -r * 0.95), c + Vector2(r * 0.36, -r * 0.95),
					c + Vector2(r * 0.16, r * 0.25), c + Vector2(-r * 0.16, r * 0.25)]), color)
			_ink.circle(c + Vector2(0, r * 0.68), r * 0.24, color)
		&"haste":
			for dy: float in [-r * 0.45, r * 0.35]:
				_ink.polyline(PackedVector2Array([c + Vector2(-r * 0.7, dy + r * 0.35), c + Vector2(0, dy - r * 0.35), c + Vector2(r * 0.7, dy + r * 0.35)]), color, 2.0)


func _draw() -> void:
	# Ground markings first, so everything else on this monster draws over them.
	if _telegraph_active and _tier == 2:
		AttackGroundMark.draw_slam_zone(self, _telegraph_center_offset,
				reach_radius(_telegraph_range_cells), _telegraph_progress)
	if _wrath_t >= 0.0:
		AttackGroundMark.draw_wrath_zone(self, _wrath_radius, _wrath_t, pulse_amount(_wrath_time))
	elif _wrath_fade > 0.0:
		AttackGroundMark.draw_wrath_outcome(self, _wrath_radius, _wrath_landed, _wrath_fade)
	if _windup_t >= 0.0 and _charge_lane.size() > 1:
		AttackGroundMark.draw_charge_lane(self, _charge_lane, _windup_t)
	if _tower_mark_t >= 0.0:
		AttackGroundMark.draw_tower_mark(self, _tower_mark_offset, _tower_mark_t, pulse_amount(_tower_mark_time))
	elif _tower_mark_fade > 0.0:
		AttackGroundMark.draw_tower_mark_outcome(self, _tower_mark_offset, _tower_mark_landed, _tower_mark_fade)
	# The rest is collected and drawn in one call (ADR-0050).
	if _burrow_t > 0.0 or _puff_t > 0.0:
		_draw_burrow()
	if _land_t > 0.0:
		_draw_landing_dust()
	if _sky_shadow_t > 0.0:
		_draw_sky_drop_shadow()
	if _heal_radius_cells > 0 or _heal_wave_t > 0.0:
		_draw_heal_aura()
	if _guard_link != Vector2.ZERO:
		_draw_guard_link()
	if _guard_wall != GUARD_WALL_OFF:
		_draw_guard_wall()
	if AFFIX_COLORS.has(_affix):
		_draw_affix_ring(_affix)
	if AFFIX_COLORS.has(_second_affix):
		_draw_affix_ring(_second_affix, SECOND_AFFIX_RING_SCALE)
	if _enraged:
		_draw_enrage_ring()
	if _curled:
		_draw_curl_plates()
	if _shard_stacks > 0 or _shard_shatter_t > 0.0:
		_draw_shard_crystals()
	if _blink_t > 0.0:
		_draw_blink_tear()
	if _blink_tell > 0.0:
		_draw_blink_tell()
	if _regrowing:
		_draw_regrowth()
	if _ward_charges > 0 or _ward_pop_t > 0.0:
		_draw_ward()
	if _shield_fraction > 0.0 or _shield_break_t > 0.0:
		_draw_shield_bubble()
	if _drain_t > 0.0:
		_draw_vampiric_drain()
	if not _statuses.is_empty():
		_draw_status_pips()
	if _heal_radius_cells > 0:
		_draw_heal_marker()
	if _carried_gold > 0:
		_draw_loot_sack()
	if _windup_t >= 0.0:
		if _charge_lane.is_empty():  # a boss's red lane replaces the chevrons
			_draw_charge_arrow()
	elif _sprinting:
		_draw_sprint_streaks(CHARGE_STREAK_COLOR)
	elif _rushing:
		_draw_sprint_streaks(RUSH_STREAK_COLOR)
	match _tier:
		1:
			if _captain_name != "":
				# The crown sits over the two-line name tag.
				_draw_crown(Vector2(0.0, _nameplate.position.y - BOSS_BADGE_SIZE * 0.4), CAPTAIN_COLOR)
				_draw_pennant()
			else:
				_draw_elite_badge()
		2:
			var half: float = BOSS_BADGE_SIZE * 0.5
			_draw_crown(Vector2(_sprite_half_size.x - half, -_sprite_half_size.y + half), BOSS_BADGE_COLOR)
	if _telegraph_active:
		_draw_reach_outline(TELEGRAPH_COLOR, 1.0, true)
		_draw_progress_bar()
	elif _resolve_alpha > 0.0:
		if _resolve_hit:
			_draw_reach_outline(TELEGRAPH_COLOR, _resolve_alpha, false)
		else:
			_draw_reach_outline(RESOLVE_WHIFF_COLOR, _resolve_alpha, true)
	_ink.pose = Transform2D.IDENTITY
	_ink.flush(self)


## Outline of the reach circle. Dashed while a wind-up is live (the shape is the non-color cue);
## solid for the hit flash.
func _draw_reach_outline(color: Color, alpha: float, dashed: bool) -> void:
	var radius: float = reach_radius(_telegraph_range_cells)
	var c: Vector2 = _telegraph_center_offset
	var draw_color := Color(color.r, color.g, color.b, alpha)
	if not dashed:
		_ink.arc(c, Vector2.ONE * radius, 0.0, TAU, 64, draw_color, TELEGRAPH_OUTLINE_WIDTH)
		return
	# Dashes of about TELEGRAPH_DASH world units with equal gaps.
	var dashes: int = maxi(8, int(TAU * radius / (TELEGRAPH_DASH * 2.0)))
	var step: float = TAU / float(dashes)
	for i in range(dashes):
		var a: float = float(i) * step
		_ink.arc(c, Vector2.ONE * radius, a, a + step * 0.5, 4, draw_color, TELEGRAPH_OUTLINE_WIDTH)


## Countdown bar under the sprite (the second non-color cue): dark track, red fill, red border.
func _draw_progress_bar() -> void:
	var top_left := Vector2(-TELEGRAPH_BAR_SIZE.x * 0.5, _sprite_half_size.y + TELEGRAPH_BAR_GAP)
	_ink.polygon(ShapeBatch.corners(Rect2(top_left, TELEGRAPH_BAR_SIZE)), Color(0.14, 0.12, 0.09))
	_ink.polygon(ShapeBatch.corners(Rect2(top_left, Vector2(TELEGRAPH_BAR_SIZE.x * _telegraph_progress, TELEGRAPH_BAR_SIZE.y))), TELEGRAPH_COLOR)
	_ink.polyline(ShapeBatch.corners(Rect2(top_left, TELEGRAPH_BAR_SIZE)), TELEGRAPH_COLOR, 1.0, true)


## Blinker: a violet ring draws in round the feet and slivers of the rift stand beside
## the body, brighter as the jump comes near.
func _draw_blink_tell() -> void:
	var k: float = _blink_tell
	var r: float = _sprite_half_size.x * 0.55
	var feet := Vector2(0.0, _sprite_half_size.y * 0.35)
	var near: float = 1.0 if ReduceMotion.enabled() else 2.2 - 1.2 * k
	_ink.pose = Transform2D(0.0, Vector2(1.0, AFFIX_RING_Y_SQUASH), 0.0, feet)
	_ink.arc(Vector2.ZERO, Vector2.ONE * (r * near), 0.0, TAU, 24, Color(BLINK_COLOR, 0.8 * k), 2.5)
	_ink.pose = Transform2D.IDENTITY
	for side: float in [-1.0, 1.0]:
		var at := Vector2(side * r * near, -r * 0.5)
		var h: float = r * 0.7 * k
		_ink.polygon(PackedVector2Array([at + Vector2(0.0, -h), at + Vector2(r * 0.13, 0.0),
				at + Vector2(0.0, h), at + Vector2(-r * 0.13, 0.0)]), Color(BLINK_CORE_COLOR, 0.85 * k))


## Three green crosses rising beside the body, one after the other.
func _draw_regrowth() -> void:
	var still: bool = ReduceMotion.enabled()
	for i: int in 3:
		var k: float = 0.5 if still else fposmod(_regrow_time / REGROW_SECONDS + float(i) / 3.0, 1.0)
		var at := Vector2((float(i) - 1.0) * _sprite_half_size.x * 0.5, _sprite_half_size.y * (0.1 - 0.9 * k))
		var color := Color(REGROW_COLOR, sin(k * PI))
		var arm: float = 4.0
		_ink.line(at - Vector2(arm, 0.0), at + Vector2(arm, 0.0), color, 2.5)
		_ink.line(at - Vector2(0.0, arm), at + Vector2(0.0, arm), color, 2.5)


## Blinker: the closing tear at the start point, the streak to here and the
## arrival ring at the feet (all squashed flat like the other ground rings).
func _draw_blink_tear() -> void:
	var t: float = _blink_t
	var still: bool = ReduceMotion.enabled()
	var feet := Vector2(0.0, _sprite_half_size.y * 0.35)
	var origin: Vector2 = to_local(_blink_from) + feet
	var r: float = _sprite_half_size.x * 0.55
	var glow := Color(BLINK_COLOR, BLINK_COLOR.a * t)
	var core := Color(BLINK_CORE_COLOR, BLINK_CORE_COLOR.a * t)
	_ink.line(origin, feet, Color(BLINK_COLOR, 0.45 * t), 6.0 * t + 1.0)
	_ink.line(origin, feet, Color(BLINK_CORE_COLOR, 0.5 * t), 2.0)
	# Departure: a slit that pinches shut.
	var tear_h: float = r * 1.4 * (1.0 if still else t)
	var tear := PackedVector2Array([origin + Vector2(0.0, -tear_h), origin + Vector2(r * 0.28, 0.0),
			origin + Vector2(0.0, tear_h * 0.35), origin + Vector2(-r * 0.28, 0.0)])
	_ink.polygon(tear, glow)
	_ink.polyline(tear + PackedVector2Array([tear[0]]), core, 1.5)
	# Arrival: a ring bursting outward.
	var grow: float = 1.6 if still else (1.0 - t) * 1.4 + 0.8
	_ink.pose = Transform2D(0.0, Vector2(1.0, AFFIX_RING_Y_SQUASH), 0.0, feet)
	_ink.arc(Vector2.ZERO, Vector2.ONE * (r * grow), 0.0, TAU, 24, glow, 4.0)
	_ink.arc(Vector2.ZERO, Vector2.ONE * (r * grow * 0.7), 0.0, TAU, 20, core, 1.5)
	_ink.pose = Transform2D.IDENTITY


## Shardback: one standing crystal per stack in a ring round the feet, the
## ring filling clockwise; a shatter throws them outward as they fade.
func _draw_shard_crystals() -> void:
	var r: float = _sprite_half_size.x * 0.62
	var feet := Vector2(0.0, _sprite_half_size.y * 0.35)
	var count: int = _shard_stacks if _shard_shatter_t <= 0.0 else _shard_shatter_count
	var fly: float = 0.0
	var alpha: float = 1.0
	if _shard_shatter_t > 0.0:
		alpha = _shard_shatter_t
		fly = 0.0 if ReduceMotion.enabled() else (1.0 - _shard_shatter_t) * _sprite_half_size.x * 0.9
	for i: int in count:
		var a: float = -PI * 0.5 + TAU * float(i) / 6.0
		var base := feet + Vector2(cos(a), sin(a) * AFFIX_RING_Y_SQUASH) * (r + fly)
		var h: float = 13.0 + float(i % 2) * 4.0
		var w: float = 4.5
		var tip := base + Vector2(0.0, -h - fly * 0.4)
		var outline := PackedVector2Array([base + Vector2(-w, 0.0), tip, base + Vector2(w, 0.0)])
		_ink.polygon(outline, Color(SHARD_CRYSTAL_COLOR, SHARD_CRYSTAL_COLOR.a * alpha))
		_ink.polyline(outline, Color(SHARD_CRYSTAL_EDGE, SHARD_CRYSTAL_EDGE.a * alpha), 1.5)
		# Glint down the middle facet.
		_ink.line(base + Vector2(0.0, -h * 0.35), tip, Color(SHARD_CRYSTAL_EDGE, 0.6 * alpha), 1.0)


## Warded: an amber ring round the body with three glyph ticks; a pop throws eight arc shards outward as it fades.
func _draw_ward() -> void:
	var r: float = _sprite_half_size.x * 0.7
	var centre := Vector2(0.0, _sprite_half_size.y * 0.1)
	_ink.pose = Transform2D(0.0, Vector2(1.0, AFFIX_RING_Y_SQUASH + 0.2), 0.0, centre)
	if _ward_charges > 0:
		_ink.arc(Vector2.ZERO, Vector2.ONE * (r + 2.0), 0.0, TAU, 32, WARD_GLOW, 6.0)
		_ink.arc(Vector2.ZERO, Vector2.ONE * r, 0.0, TAU, 32, WARD_COLOR, 2.0)
		for i: int in 3:
			var a: float = -PI * 0.5 + TAU * float(i) / 3.0
			var dir := Vector2(cos(a), sin(a))
			_ink.line(dir * (r - 5.0), dir * (r + 5.0), WARD_COLOR, 3.0)
	if _ward_pop_t > 0.0:
		var fly: float = 0.0 if ReduceMotion.enabled() else (1.0 - _ward_pop_t) * r * 0.8
		var c := Color(WARD_COLOR, WARD_COLOR.a * _ward_pop_t)
		for i: int in 8:
			var a: float = TAU * float(i) / 8.0
			_ink.arc(Vector2.ZERO, Vector2.ONE * (r + fly), a + 0.12, a + TAU / 8.0 - 0.12, 4, c, 3.0)
	_ink.pose = Transform2D.IDENTITY


## Flattened ring under the feet (drawn first, so it sits under the sprite
## like a ground aura).
## Six slate plates in a ring at the feet of a curled Curler.
func _draw_curl_plates() -> void:
	# Around the body, not at the sprite's feet: the curled ball sits low.
	var r: float = _sprite_half_size.x * 0.6
	var feet := Vector2(0.0, _sprite_half_size.y * 0.3)
	_ink.pose = Transform2D(0.0, Vector2(1.0, AFFIX_RING_Y_SQUASH), 0.0, feet)
	for i: int in 6:
		var a: float = TAU * float(i) / 6.0
		_ink.arc(Vector2.ZERO, Vector2.ONE * r, a + 0.08, a + TAU / 6.0 - 0.08, 6, CURL_PLATE_COLOR, 7.0)
		_ink.arc(Vector2.ZERO, Vector2.ONE * (r + 3.5), a + 0.1, a + TAU / 6.0 - 0.1, 6, CURL_PLATE_EDGE, 1.5)
	_ink.pose = Transform2D.IDENTITY


## `ring_scale` widens it (a captain's second affix rings the first).
func _draw_affix_ring(affix: StringName, ring_scale: float = 1.0) -> void:
	var color: Color = AFFIX_COLORS[affix]
	var r: float = _sprite_half_size.x * 0.9 * ring_scale
	var feet := Vector2(0.0, _sprite_half_size.y * 0.75)
	_ink.pose = Transform2D(0.0, Vector2(1.0, AFFIX_RING_Y_SQUASH), 0.0, feet)
	match affix:
		&"swift":
			for i: int in 12:
				var a: float = TAU * float(i) / 12.0
				_ink.arc(Vector2.ZERO, Vector2.ONE * r, a, a + TAU / 24.0, 4, color, 3.0)
		&"fortified":
			_ink.arc(Vector2.ZERO, Vector2.ONE * r, 0.0, TAU, 40, color, 6.0)
		&"regenerating":
			_ink.arc(Vector2.ZERO, Vector2.ONE * r, 0.0, TAU, 40, color, 2.5)
		&"vengeful":
			_ink.arc(Vector2.ZERO, Vector2.ONE * r, 0.0, TAU, 40, color, 2.5)
			_ink.arc(Vector2.ZERO, Vector2.ONE * (r * 0.75), 0.0, TAU, 40, color, 2.5)
		&"shielded":
			for i: int in 10:
				var a: float = TAU * float(i) / 10.0
				_ink.circle(Vector2(cos(a), sin(a)) * r, 3.0, color)
		&"splitting":
			# A ring cracked into two halves, hinting at the two bodies inside.
			_ink.arc(Vector2.ZERO, Vector2.ONE * r, 0.2, PI - 0.2, 20, color, 4.0)
			_ink.arc(Vector2.ZERO, Vector2.ONE * r, PI + 0.2, TAU - 0.2, 20, color, 4.0)
		&"risen":
			# A broken ring of wisps: six short arcs with a dot between each.
			for i: int in 6:
				var a: float = TAU * float(i) / 6.0
				_ink.arc(Vector2.ZERO, Vector2.ONE * r, a, a + TAU / 10.0, 6, color, 3.0)
				_ink.circle(Vector2(cos(a + TAU / 8.0), sin(a + TAU / 8.0)) * r, 2.5, color)
		&"golden":
			# A bright double ring with four-point glints circling it.
			_ink.arc(Vector2.ZERO, Vector2.ONE * r, 0.0, TAU, 40, color, 3.5)
			_ink.arc(Vector2.ZERO, Vector2.ONE * (r * 0.8), 0.0, TAU, 40, Color(color, 0.45), 2.0)
			for i: int in GOLDEN_GLINTS:
				var a: float = TAU * float(i) / float(GOLDEN_GLINTS) + _golden_time * GOLDEN_GLINT_SPEED
				var at := Vector2(cos(a), sin(a)) * r
				var s: float = 4.0 + 2.0 * sin(_golden_time * 5.0 + float(i))
				_ink.polygon(PackedVector2Array([at + Vector2(0.0, -s), at + Vector2(s * 0.35, 0.0),
						at + Vector2(0.0, s), at + Vector2(-s * 0.35, 0.0)]), Color(1.0, 0.97, 0.75))
				_ink.polygon(PackedVector2Array([at + Vector2(-s, 0.0), at + Vector2(0.0, -s * 0.35),
						at + Vector2(s, 0.0), at + Vector2(0.0, s * 0.35)]), Color(1.0, 0.97, 0.75))
		&"vampiric":
			# A thin ring with fangs pointing inward.
			_ink.arc(Vector2.ZERO, Vector2.ONE * r, 0.0, TAU, 40, color, 2.0)
			for i: int in 6:
				var a: float = TAU * float(i) / 6.0
				var dir := Vector2(cos(a), sin(a))
				var side := Vector2(-dir.y, dir.x) * r * 0.12
				_ink.polygon(PackedVector2Array([dir * r + side, dir * r - side, dir * r * 0.72]), color)
	_ink.pose = Transform2D.IDENTITY


## Boss phase 2: a jagged red star-ring at the feet, wider than any affix ring.
func _draw_enrage_ring() -> void:
	var r: float = _sprite_half_size.x * 1.05
	var feet := Vector2(0.0, _sprite_half_size.y * 0.75)
	_ink.pose = Transform2D(0.0, Vector2(1.0, AFFIX_RING_Y_SQUASH), 0.0, feet)
	var points := PackedVector2Array()
	for i: int in ENRAGE_RING_SPIKES * 2 + 1:
		var a: float = TAU * float(i) / float(ENRAGE_RING_SPIKES * 2)
		points.append(Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.82))
	_ink.polyline(points, ENRAGE_COLOR, 3.0)
	_ink.arc(Vector2.ZERO, Vector2.ONE * (r * 0.82), 0.0, TAU, 48, Color(ENRAGE_COLOR, 0.35), 6.0)
	_ink.pose = Transform2D.IDENTITY


## Shielded affix: a faint full bubble round the body plus a bright arc
## sized by the ward left; on break, a ring that bursts outward and fades.
func _draw_shield_bubble() -> void:
	var color: Color = AFFIX_COLORS[&"shielded"]
	var center: Vector2 = _sprite.position
	var r: float = maxf(_sprite_half_size.x, _sprite_half_size.y) * SHIELD_BUBBLE_RADIUS_SCALE
	if _shield_fraction > 0.0:
		_ink.circle(center, r, Color(color, 0.12))
		_ink.arc(center, Vector2.ONE * r, 0.0, TAU, 40, Color(color, 0.3), 1.5)
		var start: float = -PI * 0.5
		_ink.arc(center, Vector2.ONE * r, start, start + TAU * _shield_fraction, 40, Color(color, 0.9), 3.0)
	if _shield_break_t > 0.0:
		var grow: float = 1.0 + (1.0 - _shield_break_t) * 0.6
		_ink.arc(center, Vector2.ONE * (r * grow), 0.0, TAU, 40, Color(color.lightened(0.4), _shield_break_t), 4.0 * _shield_break_t + 1.0)


## Vampiric drain: drops on a ring that shrinks from 1.8x the body into it
## (and turns), fading out over the last quarter; a static fading ring under
## Reduce Motion. Each drop has a dark rim so it reads on sand and grass.
func _draw_vampiric_drain() -> void:
	var color: Color = AFFIX_COLORS[&"vampiric"]
	var center: Vector2 = _sprite.position
	var body: float = maxf(_sprite_half_size.x, _sprite_half_size.y)
	var still: bool = ReduceMotion.enabled()
	var r: float = body * (1.1 if still else lerpf(0.2, 1.8, _drain_t))
	var turn: float = 0.0 if still else (1.0 - _drain_t) * PI * 0.6
	var alpha: float = minf(1.0, _drain_t * 4.0)
	for i: int in VAMPIRIC_DRAIN_DROPS:
		var a: float = TAU * float(i) / float(VAMPIRIC_DRAIN_DROPS) + turn
		var p: Vector2 = center + Vector2(cos(a), sin(a)) * r
		_ink.circle(p, 6.0, Color(0.1, 0.0, 0.02, alpha * 0.8))
		_ink.circle(p, 4.5, Color(color.lightened(0.2), alpha))


## Name tag for an affixed elite: "<Affix> <name>", or "" without an affix.
static func affix_tag_text(affix: StringName, display_name: String) -> String:
	if not AFFIX_NAME_KEYS.has(affix):
		return ""
	return TranslationServer.translate("MONSTER_AFFIX_NAMEPLATE").format(
			{"affix": TranslationServer.translate(AFFIX_NAME_KEYS[affix]), "name": display_name})


## A single downward chevron — GDD's own first-listed option.
func _draw_elite_badge() -> void:
	var half: float = ELITE_BADGE_SIZE * 0.5
	var center := Vector2(_sprite_half_size.x - half, -_sprite_half_size.y + half)
	var points := PackedVector2Array([
		center + Vector2(-half, -half * 0.4),
		center + Vector2(0.0, half * 0.5),
		center + Vector2(half, -half * 0.4),
	])
	_ink.polyline(points, ELITE_BADGE_COLOR, 2.5)


## A captain carries a swallow-tailed pennant in its affix's colour behind its shoulder.
func _draw_pennant() -> void:
	var side: float = -1.0 if _heading.x > 0.0 else 1.0
	var foot := Vector2(side * _sprite_half_size.x * 0.55, _sprite_half_size.y * 0.1)
	var top: Vector2 = foot - Vector2(0.0, PENNANT_POLE)
	var cloth := PackedVector2Array([top, top + Vector2(side * PENNANT_CLOTH.x, 1.0),
			top + Vector2(side * PENNANT_CLOTH.x * 0.68, PENNANT_CLOTH.y * 0.5),
			top + Vector2(side * PENNANT_CLOTH.x, PENNANT_CLOTH.y - 1.0), top + Vector2(0.0, PENNANT_CLOTH.y)])
	_ink.line(foot, top - Vector2(0.0, 4.0), Color(0.16, 0.1, 0.07), 4.0)
	_ink.polygon(cloth, AFFIX_COLORS.get(_affix, CAPTAIN_COLOR))
	_ink.polyline(cloth + PackedVector2Array([top]), Color(0.1, 0.07, 0.06), 2.0)
	_ink.circle(top - Vector2(0.0, 5.0), 3.0, CAPTAIN_COLOR)


## A simple 3-point crown silhouette (base band + left/center/right spikes,
## center spike tallest) — a procedural placeholder until a real glyph
## asset exists. Bosses wear it at the sprite's corner, captains over their name.
func _draw_crown(center: Vector2, color: Color) -> void:
	var half: float = BOSS_BADGE_SIZE * 0.5
	var base_rect := Rect2(center + Vector2(-half, half * 0.2), Vector2(BOSS_BADGE_SIZE, half * 0.6))
	_ink.polygon(ShapeBatch.corners(base_rect), color)
	var point_width: float = half * 0.6
	for i in range(3):
		var spike_x: float = center.x - half + point_width * (0.5 + float(i) * 1.1)
		var spike_height: float = half * (0.9 if i == 1 else 0.5)
		var points := PackedVector2Array([
			Vector2(spike_x - point_width * 0.5, center.y + half * 0.2),
			Vector2(spike_x, center.y - spike_height),
			Vector2(spike_x + point_width * 0.5, center.y + half * 0.2),
		])
		_ink.polygon(points, color)
