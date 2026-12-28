class_name Inventory
extends Node

## Player item storage: fixed-size slot array of InventorySlot stacks (Epic 03, ADR-0016).
##
## GDD source: design/gdd/inventory.md
## ADR: docs/architecture/adr-0016-inventory-storage-model.md — "Two-tier data model"
## Story: production/epics/epic-03-core-economy/story-001-slot-stack-model.md (AC-1, AC-2,
## AC-3, AC-4, AC-18 — slot count, one-stack-per-slot invariant, unique-instance cap
## enforcement, stackable overflow, stat-rolled non-merge)
## Story: production/epics/epic-03-core-economy/story-002-tab-categorization.md (AC-7 —
## item_type -> fixed tab mapping)
## Story: production/epics/epic-03-core-economy/story-003-slot-expansion-cost-table.md
## (AC-8, AC-9, AC-10, AC-16 — tier-driven capacity growth, data-driven cost table,
## rarity gating, max-tier eligibility block)
##
## Registered as Autoload #9 in project.godot (GInventory), appended after
## MissionEconomy (#8) — resolved 2026-07-17 per ADR-0016's "Last Verified"
## amendment, which closed the original "Autoload or scene-persistent node,
## TBD at implementation time" open question: ADR-0021's cross-system
## direct-call surface (has_items()/has_room_for()/clear_damaged_flag()/
## apply_rune_to_item()) must be callable as a bare global from Crafting,
## Equipment Forge, Menagerie, and Defense Building, per ADR-0020 Criterion A.
## Also registers with SavePersistence like Hero does (src/core/hero/hero.gd),
## at restore_order=10 (Core layer, strictly below Hero's 30 — ADR-0016
## Decision, corrected 2026-07-13 per save-persistence.md's Formula 4 table).
##
## Two-tier model: this file owns only the runtime Array[InventorySlot]; static item
## data (ItemDefinitionResource — item_type, is_unique_instance, base_stats) is
## resolved by the caller and passed IN to add_unique_item()/add_stackable() as a
## parameter — Inventory itself never loads ItemDefinitionResource by path. The one
## exception is has_items() (Story 022, ADR-0021), which resolves a slot's item_id to
## its item_type via GGameDataRegistry.get_item_definition() (landed Story 022) —
## a read-only lookup through the established Autoload, not a path load, so most of
## this file remains dependency-injectable/unit-testable without any Autoload (control
## manifest, Global Rules), but has_items() specifically requires GGameDataRegistry to
## be live (see tests/unit/inventory/has_items_test.gd, which exercises it as such).
## _on_materials_earned()/_on_materials_spent() (2026-08-06, design/quick-specs/
## wire-materials-into-inventory-2026-08-06.md) reuse this identical exception —
## resolving materials_earned/materials_spent's item_id string through
## GGameDataRegistry the same way, closing resource-economy.md Rule 1's own
## stated "Inventory is the ledger of record for materials," which had no
## real subscriber wiring it up before this.
##
## Query API is deliberately narrow (get_slot_count(), get_slot_contents(),
## is_slot_empty()) rather than exposing the internal Array[InventorySlot] directly —
## this is ADR-0016's own stated Risk mitigation intent (Consequences > Risks: "a
## future system... might be tempted to read InventorySlot.stat_overrides directly").
##
## Unique-instance identity (instance_id) is the SOLE key for cap/merge logic (AC-18) —
## add_unique_item() always allocates a brand-new slot with a fresh instance_id; it
## never attempts to stack onto an existing occupied slot, so non-merging is
## structurally guaranteed rather than enforced by item_id/stat comparison (forbidden
## pattern, control manifest: "never key Inventory stacking... on item_id or
## stat-value equality").

## Player-requested 2026-08-16 (twice): first raised from 10 to 14 when Hero
## equipment slots expanded from 5 to 10 named slots (EQUIPMENT_SLOT_NAMES
## below); raised again from 14 to 18 the same day after a live playthrough
## found only 4 discretionary slots wasn't enough to absorb a mission's
## material drops (item_pickup_rejected fired constantly, silently losing
## loot). 10 equip + 8 discretionary = 18; previously 10 equip + 4
## discretionary = 14; originally 5 equip + 5 discretionary = 10.
## SlotExpansionCostTable's slots_after column was shifted +4 at every tier
## to match (20/26/32/38/44 -> 24/30/36/42/48) — same costs, same +6-per-tier
## cadence, just re-based on this new starting point.
const STARTING_SLOT_COUNT: int = 18  ## GDD Core Rule 1 — Inventory's own tuning constant
const STACK_CAP_STACKABLE: int = 99  ## GDD Core Rule 2 — Material / CraftedGood cap
const STACK_CAP_UNIQUE: int = 1      ## GDD Core Rule 2 — Equipment / stat-rolled Tower Component cap

## Fixed tab display order (GDD Core Rule 3, AC-5) — Equipment, Tower Components,
## Materials, Crafted Goods. Values are ItemDefinitionResource.item_type identifiers
## directly (1:1 mapping — "Tower Components" is a presentation-layer label for
## &"TowerComponent", not a distinct identifier; display labels are Story 007's
## concern). Not player-customizable at MVP (AC-6) — this list is intentionally
## the only place tab order is defined; no UI-side reordering API exists.
const TAB_ORDER: Array[StringName] = [&"Equipment", &"TowerComponent", &"Material", &"CraftedGood"]

## restore_order is NOT a readable const/property inspected by SavePersistence — it is
## a call-site argument to GSavePersistence.register(). Declared as a const here purely
## so the value used at the _ready() call site is documented and named, matching
## hero.gd's existing const-for-tuning-value style (see that file's RESTORE_ORDER).
const RESTORE_ORDER: int = 10

## Epic 08, Story 008 (ADR-0025); expanded 2026-08-16 (player-requested,
## matching a Diablo-style paperdoll layout the player provided as
## reference) from 5 to 10 fixed Hero equipment slots — a flagged
## origination (hero.md never fixes this number). Reserved at the LAST 10
## indices of the base 18-slot array (8-17), permanently locked, so
## _find_first_empty_slot() (generic pickups) naturally never lands there —
## no changes needed to that method. Slot-expansion (Story 003) only ever
## appends new slots after the current end, so these indices stay stable
## across expansion. At STARTING_SLOT_COUNT=18, this leaves exactly 8
## discretionary slots (indices 0-7) — satisfies inventory.md Rule 5a's
## ≥4-free floor with 4 slots of headroom (Guardrail; STARTING_SLOT_COUNT's
## own doc comment has the full before/after).
const EQUIPMENT_SLOT_NAMES: Array[String] = [
	"helmet", "chest", "gloves", "pants", "boots", "main_hand",
	"neck", "ring_1", "ring_2", "offhand",
]
const EQUIPMENT_SLOT_INDEX: Dictionary[String, int] = {
	"helmet": 8, "chest": 9, "gloves": 10, "pants": 11, "boots": 12, "main_hand": 13,
	"neck": 14, "ring_1": 15, "ring_2": 16, "offhand": 17,
}
## ring_1/ring_2 both accept the generic "ring" category, no subtype
## restriction (mirrors the old accessory_a/accessory_b precedent this
## replaces). Every other slot has a 1:1 category of its own.
const EQUIPMENT_SLOT_CATEGORY: Dictionary[String, String] = {
	"helmet": "helmet", "chest": "chest", "gloves": "gloves", "pants": "pants", "boots": "boots",
	"main_hand": "weapon", "neck": "neck", "ring_1": "ring", "ring_2": "ring", "offhand": "offhand",
}

## `reason` payload value for GEventBus.item_pickup_rejected when a pickup
## cannot be stored because no slot/stack has room (Story 005, AC-15). The
## sole rejection reason this class currently produces — a caller-error
## rejection (null/wrong-type definition) is a programming error, not a
## fullness condition, and does NOT emit this signal at all (see
## add_unique_item()/add_stackable()'s own doc comments).
const REASON_INVENTORY_FULL: StringName = &"inventory_full"

## Fixed-size slot array. null = empty slot (well-defined empty result, not an error —
## see get_slot_contents()). Index-stable: consumption/removal only ever mutates a
## slot in place or nulls it out, never re-indexes the array (GDD AC-17, out of this
## story's scope but the invariant starts here).
var _slots: Array[InventorySlot] = []

## Monotonic unique-instance identity counter, persisted in get_save_data() so IDs
## remain stable and non-colliding across save/load (ADR-0016 Consequences > Negative).
var _next_instance_id: int = 0

## Number of slot-expansion tiers COMPLETED so far (Story 003). 0 = still at
## STARTING_SLOT_COUNT (18 slots), no expansion completed yet — tiers 1-5 map
## directly to SlotExpansionCostTable's row indices once completed (tier 1 complete
## = 24 slots, ..., tier 5 complete = 48 slots, max). Deliberately 0-based rather
## than starting at 1, so "current tier" and "next tier to buy" (_slot_tier + 1)
## never need an off-by-one correction at call sites.
var _slot_tier: int = 0


func _ready() -> void:
	reset_to_defaults()
	GSavePersistence.register(self, RESTORE_ORDER)
	GEventBus.materials_earned.connect(_on_materials_earned)
	GEventBus.materials_spent.connect(_on_materials_spent)


func _exit_tree() -> void:
	GSavePersistence.unregister(self)
	GEventBus.materials_earned.disconnect(_on_materials_earned)
	GEventBus.materials_spent.disconnect(_on_materials_spent)


## design/quick-specs/wire-materials-into-inventory-2026-08-06.md: closes
## resource-economy.md Rule 1's own stated but never-implemented "Inventory
## is the ledger of record for materials" -- materials_earned previously had
## no subscriber that actually stored anything, only display-side tallies
## (Mission HUD, Sanctuary header). Resolves through GGameDataRegistry,
## matching the precedent has_items() already established for this class
## (see class doc comment) -- an unrecognized material_type logs a warning
## and is skipped rather than crashing, since it signals a real missing
## content-authoring gap, not a caller error.
func _on_materials_earned(material_type: String, quantity: int, _source: String) -> void:
	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(StringName(material_type))
	if definition == null:
		push_warning("[Inventory] materials_earned for unrecognized material_type '%s' -- no ItemDefinitionResource found, skipped." % material_type)
		return
	add_stackable(definition, quantity)


func _on_materials_spent(material_type: String, quantity: int, _destination: String) -> void:
	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(StringName(material_type))
	if definition == null:
		push_warning("[Inventory] materials_spent for unrecognized material_type '%s' -- no ItemDefinitionResource found, skipped." % material_type)
		return
	consume_stackable(definition, quantity)


# ---------------------------------------------------------------------------
# Query API (read-only accessors — narrow public surface, ADR-0016 Risk mitigation)
# ---------------------------------------------------------------------------

## Total slot count. 10 at fresh init (AC-1). Slot-expansion (Story 003) will grow
## this; this story never changes it after reset_to_defaults().
func get_slot_count() -> int:
	return _slots.size()


## ADR-0021 prerequisite fix (Story 004, Crafting Resolution Flow): a pure,
## read-only capacity check — does NOT mutate any state. Scoped to this
## project's actual call site (Crafting's tower_component pre-check,
## has_room_for(component_slot, 1)): tower components are always
## unique-instance items (STACK_CAP_UNIQUE=1), so each unit needs a fresh
## empty slot — existing stacks never absorb them, regardless of item_type.
## This method therefore checks "at least `quantity` empty slots exist,"
## which is exactly correct for the unique-instance case. It does NOT model
## the more complex stackable-overflow case (an existing partial stack
## absorbing part of `quantity`) — `item_type` alone cannot resolve to a
## specific item_id to check an existing stack against, and no current
## caller needs that path. Returns true trivially for quantity <= 0.
func has_room_for(_item_type: String, quantity: int = 1) -> bool:
	if quantity <= 0:
		return true
	var empty_count: int = 0
	for slot: InventorySlot in _slots:
		if slot == null:
			empty_count += 1
			if empty_count >= quantity:
				return true
	return false


## true if slot_index is empty (or out of range). Never errors on an out-of-range
## or empty index — see get_slot_contents()'s matching contract.
func is_slot_empty(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= _slots.size():
		return true
	return _slots[slot_index] == null


## Returns exactly one item_id and one quantity per occupied slot (AC-2 — never a
## list, never multiple stacks in one slot, by construction: one InventorySlot per
## array index). Empty slot or out-of-range index returns {} — a well-defined empty
## result, not an error (QA Test Cases, AC-2 edge case).
##
## Usage:
##   var contents := inventory.get_slot_contents(0)
##   if not contents.is_empty():
##       print(contents["item_id"], contents["quantity"])
func get_slot_contents(slot_index: int) -> Dictionary:
	if slot_index < 0 or slot_index >= _slots.size():
		return {}
	var slot: InventorySlot = _slots[slot_index]
	if slot == null:
		return {}
	var imbued_runes_strings: Array[String] = []
	for rune_id: StringName in slot.imbued_runes:
		imbued_runes_strings.append(String(rune_id))
	return {
		"item_id": String(slot.item_id),
		"quantity": slot.quantity,
		"instance_id": slot.instance_id,
		"stat_overrides": slot.stat_overrides.duplicate(true),
		"locked": slot.locked,
		"damaged": slot.damaged,
		"rune_slot_count": slot.rune_slot_count,
		"imbued_runes": imbued_runes_strings,
	}


## Story 005 prerequisite fix: Crafting's repair flow needs to read a
## specific unique instance's state (damaged, stat_overrides) without
## already knowing its slot_index — instance_id is this project's sole
## identity key (ADR-0016), so lookups by it must be possible. Returns the
## same shape as get_slot_contents(), or {} if instance_id is not found.
func get_slot_contents_by_instance_id(instance_id: int) -> Dictionary:
	for i: int in range(_slots.size()):
		var slot: InventorySlot = _slots[i]
		if slot != null and slot.instance_id == instance_id:
			return get_slot_contents(i)
	return {}


## Returns slot_name's current occupant, or {} if the slot is empty (no item
## equipped) or slot_name is unknown. Same shape as get_slot_contents().
func get_equipped_item(slot_name: String) -> Dictionary:
	if not EQUIPMENT_SLOT_INDEX.has(slot_name):
		return {}
	var idx: int = EQUIPMENT_SLOT_INDEX[slot_name]
	var slot: InventorySlot = _slots[idx]
	if slot.item_id == &"":
		return {}
	return get_slot_contents(idx)


## Equips definition into the named Hero equipment slot (weapon/armor/
## accessory_a/accessory_b/trinket) — AC-1/AC-2. Rejected (false, no state
## change) if slot_name is unknown, definition is null, definition's
## equipment_category doesn't match the slot's required category (accessory_a/
## accessory_b both accept "accessory"; weapon/armor/trinket require an exact
## match), or the slot already holds an item (unequip_item() first — no
## implicit swap). On success, emits equipment_slot_changed(slot, new_item_id,
## previous_item_id) — Inventory-owned (ADR-0025); this is the ONLY entry
## point that ever emits it. Equipment Forge never calls Hero directly (AC-3);
## Hero reads this passively via its own equipment_slot_changed subscription.
func equip_item(slot_name: String, definition: ItemDefinitionResource, stat_overrides: Dictionary[StringName, float] = {}) -> bool:
	if not EQUIPMENT_SLOT_INDEX.has(slot_name):
		return false
	if definition == null:
		return false
	if definition.equipment_category != EQUIPMENT_SLOT_CATEGORY[slot_name]:
		return false
	var idx: int = EQUIPMENT_SLOT_INDEX[slot_name]
	var slot: InventorySlot = _slots[idx]
	if slot.item_id != &"":
		return false
	slot.item_id = definition.item_id
	slot.quantity = 1  # a unique item is one item (was left 0, so a later unequip hid it from the grid)
	slot.instance_id = _next_instance_id
	_next_instance_id += 1
	slot.stat_overrides = stat_overrides.duplicate()
	slot.locked = true
	GEventBus.equipment_slot_changed.emit(slot_name, String(slot.item_id), "")
	return true


## Unequips whatever occupies slot_name, returning it to a bare locked
## placeholder (the slot itself is never removable — only its occupant).
## Rejected (false, no state change) if slot_name is unknown or already
## empty. Emits equipment_slot_changed(slot, "", previous_item_id) on
## success — the caller is responsible for placing the removed item back
## into a discretionary slot if desired (this method only clears the
## equipment slot; it does not itself return the item to general storage).
func unequip_item(slot_name: String) -> bool:
	if not EQUIPMENT_SLOT_INDEX.has(slot_name):
		return false
	var idx: int = EQUIPMENT_SLOT_INDEX[slot_name]
	var slot: InventorySlot = _slots[idx]
	if slot.item_id == &"":
		return false
	var previous_item_id: String = String(slot.item_id)
	slot.item_id = &""
	slot.instance_id = -1
	slot.stat_overrides = {}
	slot.locked = true
	GEventBus.equipment_slot_changed.emit(slot_name, "", previous_item_id)
	return true


## Double-click equip/unequip (2026-10-07): equip_item()/unequip_item() create
## and destroy an occupant rather than MOVING one (rolled stat_overrides, runes
## and the instance_id would be duplicated or lost), so the inventory UI uses
## these two moves instead. Both carry the whole InventorySlot across intact.

## Moves the equipment item in bag slot `slot_index` into its equipment slot:
## the first empty slot of its category, otherwise the first one, swapping the
## previous occupant back into `slot_index` (an exact swap, so it never needs
## free space). Rejected (false, no change) for a non-bag index, an empty or
## stackable slot, a locked (installed) item, or a non-equipment item.
## Emits equipment_slot_changed. Example: `GInventory.equip_from_slot(3)`
func equip_from_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= _slots.size() or is_equipment_slot_index(slot_index):
		return false
	var source: InventorySlot = _slots[slot_index]
	if source == null or source.item_id == &"" or source.instance_id < 0 or source.locked:
		return false  # empty bag slots are null by convention (is_slot_empty)
	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(source.item_id)
	if definition == null or definition.equipment_category.is_empty():
		return false
	var target_name: String = ""
	for slot_name: String in EQUIPMENT_SLOT_NAMES:
		if EQUIPMENT_SLOT_CATEGORY[slot_name] != definition.equipment_category:
			continue
		if target_name.is_empty():
			target_name = slot_name
		if _slots[EQUIPMENT_SLOT_INDEX[slot_name]].item_id == &"":
			target_name = slot_name
			break
	if target_name.is_empty():
		return false
	var target: InventorySlot = _slots[EQUIPMENT_SLOT_INDEX[target_name]]
	var previous_item_id: String = String(target.item_id)
	_swap_slot_contents(source, target)
	target.locked = true  # equipment slots are always locked placeholders
	if previous_item_id.is_empty():
		_slots[slot_index] = null  # nothing came back: the bag slot is empty again
	else:
		source.locked = false  # the swapped-out item is ordinary bag storage now
	GEventBus.equipment_slot_changed.emit(target_name, String(target.item_id), previous_item_id)
	return true


## Moves the item equipped in `slot_name` into the first empty (null) bag slot,
## intact. Returns that bag index, or -1 (no change) for an unknown/empty
## equipment slot or a full bag. Emits equipment_slot_changed.
## Example: `GInventory.unequip_to_bag("helmet")`
func unequip_to_bag(slot_name: String) -> int:
	if not EQUIPMENT_SLOT_INDEX.has(slot_name):
		return -1
	var source: InventorySlot = _slots[EQUIPMENT_SLOT_INDEX[slot_name]]
	if source.item_id == &"":
		return -1
	for i: int in range(_slots.size()):
		if is_equipment_slot_index(i) or _slots[i] != null:
			continue
		var previous_item_id: String = String(source.item_id)
		var bag_slot := InventorySlot.new()
		_swap_slot_contents(source, bag_slot)  # source is left as an empty placeholder
		bag_slot.locked = false
		source.locked = true
		_slots[i] = bag_slot
		GEventBus.equipment_slot_changed.emit(slot_name, "", previous_item_id)
		return i
	return -1


## True for the 10 fixed Hero equipment slot indices.
func is_equipment_slot_index(slot_index: int) -> bool:
	return EQUIPMENT_SLOT_INDEX.values().has(slot_index)


## Equipment slot name for an equipment slot index, or "".
func get_equipment_slot_name(slot_index: int) -> String:
	for slot_name: String in EQUIPMENT_SLOT_INDEX:
		if EQUIPMENT_SLOT_INDEX[slot_name] == slot_index:
			return slot_name
	return ""


## Exchanges every piece of item state between two slots (not `locked`, which
## the caller sets per slot role).
func _swap_slot_contents(a: InventorySlot, b: InventorySlot) -> void:
	var item_id: StringName = a.item_id
	var quantity: int = a.quantity
	var instance_id: int = a.instance_id
	var stat_overrides: Dictionary[StringName, float] = a.stat_overrides
	var damaged: bool = a.damaged
	var rune_slot_count: int = a.rune_slot_count
	var imbued_runes: Array[StringName] = a.imbued_runes
	a.item_id = b.item_id
	a.quantity = b.quantity
	a.instance_id = b.instance_id
	a.stat_overrides = b.stat_overrides
	a.damaged = b.damaged
	a.rune_slot_count = b.rune_slot_count
	a.imbued_runes = b.imbued_runes
	_normalize_unique_quantity(a)
	b.item_id = item_id
	b.quantity = quantity
	b.instance_id = instance_id
	b.stat_overrides = stat_overrides
	b.damaged = damaged
	b.rune_slot_count = rune_slot_count
	b.imbued_runes = imbued_runes
	_normalize_unique_quantity(b)


## A unique (instance_id >= 0) item is exactly one item. Items equipped through
## equip_item() before 2026-10-07 carry quantity 0, which the inventory grid
## treats as empty; moving them out repairs that.
func _normalize_unique_quantity(slot: InventorySlot) -> void:
	if slot.instance_id >= 0 and slot.item_id != &"":
		slot.quantity = 1


## Resolves an item's tab membership from its item_type (AC-7, Story 002). Pure
## function — no Inventory instance state involved, computed at read time per
## ADR-0016 ("compute tab membership at read time... rather than caching a
## redundant copy on InventorySlot"). item_type is 1:1 with TAB_ORDER's
## identifiers, so this is an identity/membership check, not a translation
## table — kept as an explicit named function (not inlined at call sites) so a
## future UI story (Story 007) has one discoverable, testable entry point
## rather than re-deriving tab logic ad hoc.
##
## A malformed item_type (not one of the 4 known categories) is rejected here
## via push_error() and returns &"" — this is a defense-in-depth backstop only;
## the primary guarantee is ItemDefinitionResource.validate() failing loudly at
## load time (Story 001), which this function does not re-implement.
##
## Usage:
##   var tab := Inventory.get_tab_for_item_type(&"Equipment")  # -> &"Equipment"
static func get_tab_for_item_type(item_type: StringName) -> StringName:
	if not TAB_ORDER.has(item_type):
		push_error("[Inventory] get_tab_for_item_type: unknown item_type '%s' — not one of the 4 fixed tabs." % item_type)
		return &""
	return item_type


## Number of expansion tiers completed so far (Story 003). 0 = still at
## STARTING_SLOT_COUNT (18 slots); 5 = max tier (48 slots). get_slot_count() reflects
## the capacity this implies — this accessor exists separately because "which tier"
## and "how many slots" are both independently useful to callers (e.g. UI progress
## display vs. capacity checks).
##
## Usage:
##   var tier := inventory.get_current_slot_tier()  # -> 0 on a fresh Inventory
func get_current_slot_tier() -> int:
	return _slot_tier


## AC-16's standalone eligibility query: true if another expansion is possible AT
## ALL, independent of whether the player can currently afford it. This is what a
## UI should check to decide whether the expand button is even reachable/enabled —
## checkable before ever calling attempt_expand_slots() or resolving real Inventory
## material contents (QA Test Cases, AC-16 edge case: "must be a UI-disableable
## state... not merely a runtime rejection after the fact").
##
## Usage:
##   if inventory.can_expand_slots():
##       var cost := inventory.get_next_expansion_cost()
func can_expand_slots() -> bool:
	return _slot_tier < SlotExpansionCostTable.MAX_TIER


## The material cost of the NEXT expansion (tier _slot_tier + 1), or {} if already
## at max tier (AC-16) — same explicit-failure contract as
## SlotExpansionCostTable.get_cost_for_tier() itself (this simply delegates to it
## for _slot_tier + 1, which is naturally out of range at max tier, so no separate
## max-tier branch is needed here).
##
## Usage:
##   var cost := inventory.get_next_expansion_cost()
##   # cost == {"slots_after": 16, "common": 10, "uncommon": 0, "rare": 0} at tier 0
func get_next_expansion_cost() -> Dictionary:
	return SlotExpansionCostTable.get_cost_for_tier(_slot_tier + 1)


## Returns true iff every `item_type` key in `cost` has a matching total
## quantity at least the required amount, summed across ALL matching slots
## (inventory.md, Cross-System Query & Mutation APIs — "promoted from an
## '(anticipated)' placeholder to a fully specified method on 2026-07-17").
## Empty `cost` returns true trivially. Pure read-only check — never mutates
## `_slots`, never emits anything.
##
## Story 022 prerequisite fix: this method did not previously exist despite
## ADR-0021/ADR-0024 both describing it as "already a direct call" — see
## those ADRs' own text. Implementing it required a second prerequisite fix
## (GameDataRegistry.get_item_definition(), Story 022) because `_slots` only
## stores `item_id`/`quantity` (never `item_type` — that lives on
## ItemDefinitionResource, which Inventory itself never loads by path, per
## this file's header comment). Each occupied slot's `item_id` is resolved
## to its `ItemDefinitionResource.item_type` via `GGameDataRegistry` — a
## read-only lookup, not a load-by-path, so this does not violate that
## invariant. A slot whose `item_id` has no registered
## ItemDefinitionResource (unauthored content, or test-only data) is simply
## skipped, not treated as an error — same non-crashing-null convention
## every other GameDataRegistry consumer already follows.
##
## Known content gap this method does NOT resolve (see defense-building.md's
## own Open Questions table): `TechNodeResource`/`StructureResource`'s
## `material_costs` are documented as keyed by material RARITY
## ("Common"/"Uncommon"/"Rare"), which is a different vocabulary from
## `ItemDefinitionResource.item_type`'s fixed 4-category tab vocabulary
## (Equipment/TowerComponent/Material/CraftedGood) — no rarity field exists
## anywhere on `ItemDefinitionResource` today. This method implements
## `has_items()`'s own literal, generic contract (sum by `item_type`)
## correctly; reconciling the rarity-vs-item_type naming mismatch for
## Defense Building's real content is a separate, already-flagged,
## Inventory-owner gap this story does not invent a resolution for.
##
## Usage:
##   var cost: Dictionary = {&"Material": 40}
##   if inventory.has_items(cost):
##       ...
## Story 007 (Menagerie Lure) prerequisite fix: checks a SPECIFIC item_id's
## total stackable quantity — NOT item_type. has_items() sums by item_type,
## which would be wrong here: menagerie_lure shares item_type="Material"
## with other materials (common_scrap, iron_ore), so a has_items()-style
## check would incorrectly count them all together. Pure read-only.
func has_item_quantity(item_id: StringName, quantity: int) -> bool:
	if quantity <= 0:
		return true
	var total: int = 0
	for slot: InventorySlot in _slots:
		if slot != null and slot.instance_id == -1 and slot.item_id == item_id:
			total += slot.quantity
			if total >= quantity:
				return true
	return false


## Real inconsistency found and fixed during the epic-wide code review
## (Crafting/Menagerie/Defense Building epic, 2026-07-18): this method
## previously counted ALL matching slots toward availability, including
## locked (equipped/installed) and unique-instance slots — but
## consume_by_type() (the method that actually SPENDS what this method
## checks for) only ever draws from unlocked, stackable (instance_id == -1)
## slots. A recipe could therefore report craftable via has_items() yet
## under-consume via consume_by_type(), still producing output — a real
## quantity-conservation bug (low-probability today since recipe inputs are
## Material-type and only Equipment/TowerComponent ever get locked, but nothing
## in the type system prevented it). Fixed by filtering identically to
## consume_by_type(): only unlocked, stackable slots count.
func has_items(cost: Dictionary) -> bool:
	if cost.is_empty():
		return true

	var totals_by_item_type: Dictionary[StringName, int] = {}
	for slot: InventorySlot in _slots:
		if slot == null or slot.instance_id != -1 or slot.locked:
			continue
		var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
		if definition == null:
			continue
		if definition.excluded_from_type_costs:
			continue  # reserved item (e.g. menagerie_lure) -- see its resource field
		totals_by_item_type[definition.item_type] = totals_by_item_type.get(definition.item_type, 0) + slot.quantity

	for item_type: Variant in cost:
		var required: int = cost[item_type] as int
		if totals_by_item_type.get(StringName(item_type), 0) < required:
			return false
	return true


## Real gap found and fixed 2026-08-11 (player-requested Building Upgrade
## System, `design/gdd/building-upgrade.md`'s `"equipment"` requirement
## type): has_items() only sums by item_type/quantity, never "do I own this
## exact item_id." Deliberately does NOT apply has_items()'s own locked/
## unique-instance exclusion — a piece of equipment the player has already
## equipped (locked, per Rule 5) still counts as owned for gating purposes
## (Player Fantasy: "the gear you forged for the hero to wear" is named
## explicitly as an already-equipped example), unlike has_items()'s
## narrower "is this available to consume right now" semantics.
func has_specific_item(item_id: StringName) -> bool:
	return find_item(item_id) != -1


## The first slot that holds `item_id`, or -1.
func find_item(item_id: StringName) -> int:
	for index: int in _slots.size():
		var slot: InventorySlot = _slots[index]
		if slot != null and slot.item_id == item_id and slot.quantity > 0:
			return index
	return -1


## TD-craft-001/TD-defbuild-002 resolution (Sprint 6, S6-06b): rarity-keyed
## counterpart to has_items(), for recipe/tech/structure cost tables authored
## as "N of rarity tier X" (Formula 1/3) rather than "N of a specific
## item_type". Sums by ItemDefinitionResource.rarity instead of item_type —
## a genuinely separate aggregation axis, not a re-keying of the same data
## (a single rarity tier spans multiple item_types across Material-tab
## content). Same unlocked+stackable filtering as has_items().
##
## Usage:
##   var cost: Dictionary = {&"Common": 8, &"Uncommon": 4}
##   if inventory.has_items_by_rarity(cost):
##       ...
func has_items_by_rarity(cost: Dictionary) -> bool:
	if cost.is_empty():
		return true

	var totals_by_rarity: Dictionary[String, int] = {}
	for slot: InventorySlot in _slots:
		if slot == null or slot.instance_id != -1 or slot.locked:
			continue
		var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
		if definition == null or definition.rarity == "":
			continue
		totals_by_rarity[definition.rarity] = totals_by_rarity.get(definition.rarity, 0) + slot.quantity

	for rarity: Variant in cost:
		var required: int = cost[rarity] as int
		if totals_by_rarity.get(String(rarity), 0) < required:
			return false
	return true


## Tower Assembly blueprint-sourced recipes (2026-08-17): a third cost-check
## axis alongside item_type (has_items()) and rarity (has_items_by_rarity()).
## Neither existing axis can express "N of this SPECIFIC material" — item_type
## sums every Material-tab item together, and rarity sums every item sharing
## a tier together. A recipe gating on a specific surplus material (e.g.
## "2 foundation_surplus") needs to require that exact item_id, not "2 of any
## Material" or "2 of any Uncommon item" — those would be satisfied by
## unrelated drop materials that happen to share a type/rarity. Sums by
## slot.item_id directly, same unlocked+stackable filtering as the other two.
##
## Usage:
##   var cost: Dictionary = {&"foundation_surplus": 2}
##   if inventory.has_items_by_material_id(cost):
##       ...
func has_items_by_material_id(cost: Dictionary) -> bool:
	if cost.is_empty():
		return true

	var totals_by_item_id: Dictionary[StringName, int] = {}
	for slot: InventorySlot in _slots:
		if slot == null or slot.instance_id != -1 or slot.locked:
			continue
		totals_by_item_id[slot.item_id] = totals_by_item_id.get(slot.item_id, 0) + slot.quantity

	for item_id: Variant in cost:
		var required: int = cost[item_id] as int
		if totals_by_item_id.get(StringName(item_id), 0) < required:
			return false
	return true


## Spendable quantity on each cost axis (2026-11-02, Forge "next recipes"
## progress). Same unlocked + stackable filtering as has_items(),
## has_items_by_rarity() and has_items_by_material_id(), so "have" in a cost
## readout always agrees with what a craft would actually accept.
##
## Usage:
##   var have: int = GInventory.count_by_rarity("Common")
func count_by_type(item_type: StringName) -> int:
	var total: int = 0
	for slot: InventorySlot in _slots:
		if slot == null or slot.instance_id != -1 or slot.locked:
			continue
		var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
		if definition == null or definition.excluded_from_type_costs or definition.item_type != item_type:
			continue
		total += slot.quantity
	return total


## Rarity-axis counterpart of count_by_type() (see its doc comment).
func count_by_rarity(rarity: String) -> int:
	var total: int = 0
	for slot: InventorySlot in _slots:
		if slot == null or slot.instance_id != -1 or slot.locked:
			continue
		var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
		if definition != null and definition.rarity == rarity:
			total += slot.quantity
	return total


## Specific-material counterpart of count_by_type() (see its doc comment).
func count_by_material_id(item_id: StringName) -> int:
	var total: int = 0
	for slot: InventorySlot in _slots:
		if slot != null and slot.instance_id == -1 and not slot.locked and slot.item_id == item_id:
			total += slot.quantity
	return total


# ---------------------------------------------------------------------------
# Mutation API
# ---------------------------------------------------------------------------

## Adds ONE freshly stat-rolled unique-instance item (Equipment / stat-rolled Tower
## Component, definition.is_unique_instance == true) to the next open slot. Always
## allocates a brand-new instance_id and a brand-new slot — never attempts to stack
## onto an existing occupied slot of the same item_id, so two stat-rolled instances
## of the same definition structurally never merge (AC-18), even with byte-identical
## stat_overrides.
##
## Returns the slot index the item was placed in, or -1 on rejection.
## Rejection has two distinct causes, only one of which is a real
## pickup-rejection event (Story 005, AC-15):
##   - definition is null, or not a unique-instance definition: a caller
##     error, not "inventory full" — logged via push_error(), no
##     GEventBus.item_pickup_rejected emission.
##   - no empty slot exists (_find_first_empty_slot() == -1): the genuine
##     mid-mission-pickup-full case — emits
##     GEventBus.item_pickup_rejected.emit(item_id, item_type, quantity,
##     REASON_INVENTORY_FULL) instead of item_added, no retry/queueing
##     (nothing here remembers the rejected pickup).
##
## On success, emits GEventBus.item_added.emit(item_id, item_type, quantity)
## synchronously (matches consume_stackable()'s existing direct-.emit()
## precedent, not call_deferred — no cascade concern here).
##
## Usage:
##   var def := ItemDefinitionResource.new()
##   def.item_id = &"iron_sword"
##   def.is_unique_instance = true
##   var slot_index := inventory.add_unique_item(def, {&"damage": 12.0})
##
## rune_slot_count (Epic 08, Story 010, ADR-0025): total rune slots to create
## the item with, all empty — 0 (default) for any non-Equipment-Forge caller.
## Backward-compatible additive parameter; every pre-existing call site is
## unaffected.
##
## reserved_instance_id (Epic 08, Story 014, ADR-0025): if != -1, the slot is
## assigned this exact instance_id instead of auto-generating one from
## _next_instance_id — used by EquipmentForge's Creature Sacrifice flow
## (Rule 19c/d), which must reserve the id via reserve_instance_id() BEFORE
## calling Menagerie.request_sacrifice() so creature_sacrificed's
## target_item_id matches the item this call subsequently creates. Default -1
## (auto-generate) leaves every pre-existing call site unaffected.
func add_unique_item(definition: ItemDefinitionResource, stat_overrides: Dictionary[StringName, float] = {}, rune_slot_count: int = 0, reserved_instance_id: int = -1, emit_events: bool = true) -> int:
	if definition == null:
		push_error("[Inventory] add_unique_item: definition must not be null.")
		return -1
	if not definition.is_unique_instance:
		push_error("[Inventory] add_unique_item: '%s' is not a unique-instance item — use add_stackable()." % definition.item_id)
		return -1

	var idx: int = _find_first_empty_slot()
	if idx == -1:
		GEventBus.item_pickup_rejected.emit(String(definition.item_id), String(definition.item_type), STACK_CAP_UNIQUE, REASON_INVENTORY_FULL)
		return -1

	var slot := InventorySlot.new()
	slot.item_id = definition.item_id
	if reserved_instance_id != -1:
		slot.instance_id = reserved_instance_id
	else:
		slot.instance_id = _next_instance_id
		_next_instance_id += 1
	slot.quantity = STACK_CAP_UNIQUE
	slot.stat_overrides = stat_overrides.duplicate(true)
	slot.rune_slot_count = rune_slot_count
	_slots[idx] = slot
	if emit_events:
		GEventBus.item_added.emit(String(slot.item_id), String(definition.item_type), STACK_CAP_UNIQUE)
	return idx


## Reserves and returns the next monotonic instance_id without creating a
## slot (Epic 08, Story 014, ADR-0025) — used by EquipmentForge's Creature
## Sacrifice flow (Rule 19c) to generate a prospective target_item_id BEFORE
## calling Menagerie.request_sacrifice(), so creature_sacrificed's
## target_item_id can be passed to add_unique_item()'s reserved_instance_id
## on success. If the Menagerie call is rejected, the reserved id is simply
## never assigned to a slot — a harmless gap in the id sequence, matching
## resolve_craft()'s own established caveat that partial-failure paths in
## this project trade a bookkeeping gap for correctness elsewhere.
func reserve_instance_id() -> int:
	var id: int = _next_instance_id
	_next_instance_id += 1
	return id


## Adds `quantity` units of a stackable item (Material / CraftedGood,
## definition.is_unique_instance == false) — first filling any existing,
## not-locked, same-item_id stack up to STACK_CAP_STACKABLE, then opening new
## slots (each capped at STACK_CAP_STACKABLE) for any remainder (AC-4: pickup is
## never blocked by a full stack — it overflows to the next open slot instead).
##
## Returns the leftover quantity that could NOT be placed (0 = fully placed).
##
## EventBus emission (Story 005, AC-15) is keyed off how much of `quantity`
## actually got placed vs. left over, not a simple all-or-nothing check —
## a nonzero leftover after a partial fill is still a real pickup-rejection
## event for the UNPLACED portion, so both signals can fire from a single
## call:
##   - placed > 0 (quantity - leftover): emits GEventBus.item_added.emit
##     (item_id, item_type, placed) for the portion that WAS stored.
##   - leftover > 0 (no open slot left for the remainder): emits
##     GEventBus.item_pickup_rejected.emit(item_id, item_type, leftover,
##     REASON_INVENTORY_FULL) for the portion that could NOT be stored.
##   - Both can fire together (a partial placement — some stacks filled,
##     inventory then ran out of room) — this is the natural generalization
##     of AC-15's literal "completely full" wording rather than a narrower
##     all-or-nothing check, since the same overflow logic already computes
##     both numbers in one pass. No queueing/retry of the leftover: the
##     caller must re-call add_stackable() itself if it wants to try again
##     later (e.g. after the player frees up space).
##
## definition null/wrong-type rejection (caller error, not "inventory full")
## is unchanged: push_error(), full `quantity` returned as leftover, NO
## EventBus emission of either signal.
func add_stackable(definition: ItemDefinitionResource, quantity: int, emit_events: bool = true) -> int:
	if definition == null:
		push_error("[Inventory] add_stackable: definition must not be null.")
		return quantity
	if definition.is_unique_instance:
		push_error("[Inventory] add_stackable: '%s' is a unique-instance item — use add_unique_item()." % definition.item_id)
		return quantity
	if quantity <= 0:
		push_error("[Inventory] add_stackable: quantity must be > 0 (got %d)." % quantity)
		return quantity

	var remaining: int = quantity
	var cap: int = stack_cap_for(definition)

	# Fill existing open stacks of the same item_id first.
	for slot: InventorySlot in _slots:
		if remaining <= 0:
			break
		if slot != null and slot.item_id == definition.item_id and slot.instance_id == -1 and not slot.locked:
			remaining -= _try_add_to_slot(slot, cap, remaining)

	# Overflow into new slots.
	while remaining > 0:
		var idx: int = _find_first_empty_slot()
		if idx == -1:
			break
		var new_slot := InventorySlot.new()
		new_slot.item_id = definition.item_id
		new_slot.instance_id = -1
		_slots[idx] = new_slot
		remaining -= _try_add_to_slot(new_slot, cap, remaining)

	var placed: int = quantity - remaining
	if placed > 0 and emit_events:
		GEventBus.item_added.emit(String(definition.item_id), String(definition.item_type), placed)
	if remaining > 0:
		GEventBus.item_pickup_rejected.emit(String(definition.item_id), String(definition.item_type), remaining, REASON_INVENTORY_FULL)

	return remaining


## TD-inv-003 items 1/2 resolution (2026-08-25): SlotExpansionCostTable's
## rarity keys (KEY_COMMON/KEY_UNCOMMON/KEY_RARE — lowercase StringName,
## Story 003) and ItemDefinitionResource.rarity's values ("Common"/"Uncommon"/
## "Rare" — capitalized String, TD-craft-001/TD-defbuild-002) are two
## independently-evolved vocabularies for the same three tiers. This map
## reconciles them at the one boundary that needs both, rather than
## threading a second key space through the rest of this file.
const _RARITY_KEY_TO_NAME: Dictionary[StringName, String] = {
	SlotExpansionCostTable.KEY_COMMON: "Common",
	SlotExpansionCostTable.KEY_UNCOMMON: "Uncommon",
	SlotExpansionCostTable.KEY_RARE: "Rare",
}


## Attempts to complete the NEXT slot-expansion tier (Story 003, AC-8/AC-9/AC-10/
## AC-16). Resolves affordability and spend against REAL Materials-tab
## Inventory contents internally, via has_items_by_rarity()/consume_by_rarity()
## — TD-inv-003's original blockers (no ItemDefinitionResource.rarity field,
## no Inventory signal emission) are both long since cleared by
## TD-craft-001/TD-defbuild-002 and later inventory work; this closes the gap
## that was left open behind them. No caller-supplied availability Dictionary
## anymore — the signature dropped that parameter entirely.
##
## Order of checks (AC-16 — the max-tier block happens BEFORE any affordability
## check, with zero side effects either way):
##   1. Not eligible (already at max tier) -> return false, no side effects.
##   2. Eligible but unaffordable (real inventory short on any required
##      rarity) -> return false, no side effects (has_items_by_rarity() is a
##      pure check, consume_by_rarity() is never reached).
##   3. Eligible and affordable -> consume the real materials, grow _slots
##      (append-only, never disturbs existing indices/contents — Story 001's
##      index-stability invariant), advance _slot_tier by exactly one, emit
##      slot_expansion_completed, return true.
##
## Usage:
##   if inventory.can_expand_slots():
##       var expanded := inventory.attempt_expand_slots()
func attempt_expand_slots() -> bool:
	if not can_expand_slots():
		return false

	var cost: Dictionary = SlotExpansionCostTable.get_cost_for_tier(_slot_tier + 1)
	var rarity_cost: Dictionary = _resolve_rarity_cost(cost)
	if not has_items_by_rarity(rarity_cost):
		return false

	for rarity_name: String in rarity_cost:
		consume_by_rarity(rarity_name, rarity_cost[rarity_name] as int)

	var new_slot_count: int = cost[SlotExpansionCostTable.KEY_SLOTS_AFTER] as int
	while _slots.size() < new_slot_count:
		_slots.append(null)
	_slot_tier += 1
	GEventBus.slot_expansion_completed.emit(_slot_tier, new_slot_count)
	return true


## Converts a SlotExpansionCostTable row into a has_items_by_rarity()/
## consume_by_rarity()-shaped Dictionary — only rarities with a positive
## requirement are included (matches _can_afford_expansion()'s old
## "cost 0 is never checked" behavior, now via has_items_by_rarity()'s own
## identical "cost.is_empty() means nothing required" / per-key iteration).
func _resolve_rarity_cost(cost: Dictionary) -> Dictionary:
	var rarity_cost: Dictionary = {}
	for key: StringName in _RARITY_KEY_TO_NAME:
		var required: int = cost.get(key, 0) as int
		if required > 0:
			rarity_cost[_RARITY_KEY_TO_NAME[key]] = required
	return rarity_cost


## Removes the item occupying `slot_index` entirely (Story 004, AC-11). Rejected
## — returns false, slot completely unchanged — if the index is out of range,
## the slot is already empty, or the slot is locked (equipped/installed —
## InventorySlot.locked, set via set_slot_locked()). This is the ONLY removal
## entry point Inventory exposes; there is no second path that could bypass the
## lock check (AC-11 edge case: "no path should bypass the lock").
##
## Matches Story 001's index-stability invariant (AC-17, see _slots' own doc
## comment): removal always nulls the slot in place, never re-indexes/compacts
## _slots.
##
## Usage:
##   if not inventory.remove_item(3):
##       print("could not remove — locked or already empty")
func remove_item(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= _slots.size():
		push_error("[Inventory] remove_item: slot_index %d out of range." % slot_index)
		return false
	var slot: InventorySlot = _slots[slot_index]
	if slot == null:
		push_error("[Inventory] remove_item: slot_index %d is already empty." % slot_index)
		return false
	if slot.locked:
		push_error("[Inventory] remove_item: slot_index %d is locked (equipped/installed) — removal rejected." % slot_index)
		return false
	_slots[slot_index] = null
	return true


## Player discard (design/quick-specs/inventory-discard-2026-11-03.md): removes
## the whole stack or item at `slot_index` through remove_item() (so the same
## lock rule applies: equipped/installed slots are refused) and emits
## item_removed so screens refresh and held rewards (MissionSelect's held
## Ascendant Shards) can move into the freed space. Returns false, nothing
## changed, for an empty, locked or out-of-range slot.
##
## Usage:
##   if inventory.discard_slot(index):
##       print("discarded")
func discard_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= _slots.size():
		return false
	var slot: InventorySlot = _slots[slot_index]
	if slot == null or slot.locked:
		return false
	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
	var item_type: String = String(definition.item_type) if definition != null else ""
	var quantity: int = slot.quantity
	if not remove_item(slot_index):
		return false
	GEventBus.item_removed.emit(String(slot.item_id), item_type, quantity)
	return true


## Salvage (design/quick-specs/inventory-salvage-2026-11-03.md): turns the
## stack at `slot_index` into SalvageRules output, one rarity up, at
## SalvageRules.RATIO inputs per output; the remainder stays in the slot.
## Returns the number of output items made, 0 (nothing changed) when the slot
## is empty/locked/unique, its rarity has no output, it holds fewer than one
## batch, or the output wouldn't fit -- checked before anything is consumed,
## counting the slot itself as free when the whole stack goes.
##
## Usage:
##   var made: int = inventory.salvage_slot(index)  # 99 hide -> 4 alloy, 19 hide left
func salvage_slot(slot_index: int) -> int:
	var plan: Dictionary = salvage_preview(slot_index)
	if plan.is_empty() or not plan["fits"]:
		return 0
	var slot: InventorySlot = _slots[slot_index]
	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
	var output: ItemDefinitionResource = plan["output"]
	var made: int = plan["made"]
	var consumed: int = made * SalvageRules.RATIO
	slot.quantity -= consumed
	if slot.quantity <= 0:
		_slots[slot_index] = null
	GEventBus.item_removed.emit(String(definition.item_id), String(definition.item_type), consumed)
	add_stackable(output, made)
	return made


## What salvage_slot(`slot_index`) would do, without doing it:
## {"made": int, "output": ItemDefinitionResource, "fits": bool}, or {} when
## the slot can't be salvaged at all (empty, locked, unique, a rarity with no
## output, or under one batch). "fits" is false when the output has no room.
func salvage_preview(slot_index: int) -> Dictionary:
	if slot_index < 0 or slot_index >= _slots.size():
		return {}
	var slot: InventorySlot = _slots[slot_index]
	if slot == null or slot.locked or slot.instance_id != -1:
		return {}
	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
	if definition == null:
		return {}
	var output: ItemDefinitionResource = GGameDataRegistry.get_item_definition(SalvageRules.output_for(definition.rarity))
	var made: int = SalvageRules.outputs_for(slot.quantity)
	if output == null or made <= 0:
		return {}
	var whole_stack: bool = made * SalvageRules.RATIO == slot.quantity
	var room: int = stackable_room(output) + (stack_cap_for(output) if whole_stack else 0)
	return {"made": made, "output": output, "fits": room >= made}


## Consumes `quantity_to_consume` units from a SINGLE stackable slot matching
## `definition.item_id` (Story 006, AC-17). Mutates `InventorySlot.quantity` in
## place at the existing array index — never re-indexes/compacts _slots
## (ADR-0016 Decision, GDD AC-17: index-stability is an explicit
## anti-requirement against "optimizing" this into a compaction pass).
##
## Single-slot only: if the same item_id happens to be split across two or
## more stacks (possible after add_stackable()'s overflow behavior, Story 001
## AC-4), only ONE matching stack is ever consumed from — this method does NOT
## aggregate/consume across multiple slots, even when the request exceeds one
## matching slot's quantity but two combined would cover it (in that case the
## call is rejected outright, same as any other insufficient-quantity case —
## see test_consume_stackable_two_unlocked_slots_not_aggregated_rejected).
## AC-17's own wording only describes a single-slot case ("a 99-quantity
## Material stack at slot N... slot N holds 59"); cross-slot consumption is a
## follow-up gap, not built speculatively here.
##
## Locked-slot skipping within that single-slot search: the search scans ALL
## slots matching item_id (not just the first one found) and skips any that
## are locked, picking the first UNLOCKED match that alone holds enough
## quantity to satisfy the request. This means a locked stack sitting at a
## lower index never blocks consumption from an eligible unlocked stack at a
## higher index — but it is still a single-slot decision: the search never
## sums quantity across two slots, locked or not, to decide eligibility.
##
## All-or-nothing: rejects the ENTIRE request (zero mutation, zero
## GEventBus.item_removed emission) if ANY of the following hold — this is a
## deliberately different idiom from add_stackable()'s partial-fulfillment
## "leftover" return: add_stackable() partially fills because pickup must
## never be blocked by a full stack (AC-4's explicit intent), but a partial
## consume would silently under-deliver a caller's recipe-cost assumption,
## which is worse than an explicit outright rejection:
##   - `definition` is null, or is a unique-instance definition (use
##     remove_item() for those instead — this method is stackables-only).
##   - `quantity_to_consume` <= 0.
##   - No stackable slot holding `definition.item_id` exists.
##   - The matching slot is locked (Story 004's equipped/installed invariant —
##     not textually required by AC-17, but consistent with remove_item()'s
##     established "a locked slot can't be mutated out from under an active
##     equip" principle).
##   - The matching slot's quantity is less than `quantity_to_consume`
##     (insufficient — rejected outright, no partial consumption of what IS
##     available).
##
## On success: decrements quantity in place, OR nulls the slot entirely if the
## decrement reaches exactly 0 (full depletion — same precedent remove_item()
## already established for a fully-removed slot: null, not "empty but
## present"). Emits GEventBus.item_removed.emit(item_id, item_type, quantity)
## synchronously (direct .emit(), not call_deferred — no cascade concern here,
## nothing else in this story chains off this emission).
##
## Returns the actual amount consumed (always == quantity_to_consume on
## success, since this method never partially fulfills), or 0 on any rejected
## call. 0 is an unambiguous failure sentinel because quantity_to_consume must
## be > 0 for any legitimate call.
##
## Usage:
##   var def := ItemDefinitionResource.new()
##   def.item_id = &"iron_ore"
##   def.item_type = &"Material"
##   def.is_unique_instance = false
##   var consumed := inventory.consume_stackable(def, 40)
##   # consumed == 40 on success; the matching slot's quantity drops by 40
##   # (or the slot becomes null if that was the last 40 in the stack).
func consume_stackable(definition: ItemDefinitionResource, quantity_to_consume: int) -> int:
	if definition == null:
		push_error("[Inventory] consume_stackable: definition must not be null.")
		return 0
	if definition.is_unique_instance:
		push_error("[Inventory] consume_stackable: '%s' is a unique-instance item — use remove_item()." % definition.item_id)
		return 0
	if quantity_to_consume <= 0:
		push_error("[Inventory] consume_stackable: quantity_to_consume must be > 0 (got %d)." % quantity_to_consume)
		return 0

	# Scan ALL slots matching item_id (not just the first) so a locked stack at
	# a lower index never blocks consumption from an eligible unlocked stack
	# at a higher index — still single-slot: never sums quantity across slots.
	var idx: int = -1
	var found_any_matching_item: bool = false
	for i: int in range(_slots.size()):
		var candidate: InventorySlot = _slots[i]
		if candidate == null or candidate.instance_id != -1 or candidate.item_id != definition.item_id:
			continue
		found_any_matching_item = true
		if candidate.locked:
			continue
		if candidate.quantity >= quantity_to_consume:
			idx = i
			break

	if idx == -1:
		if not found_any_matching_item:
			push_error("[Inventory] consume_stackable: no stackable slot found holding '%s'." % definition.item_id)
		else:
			push_error("[Inventory] consume_stackable: no unlocked slot holding '%s' has sufficient quantity for %d — rejected outright, no partial or cross-slot consumption." % [definition.item_id, quantity_to_consume])
		return 0

	var slot: InventorySlot = _slots[idx]
	slot.quantity -= quantity_to_consume
	if slot.quantity == 0:
		_slots[idx] = null

	GEventBus.item_removed.emit(String(definition.item_id), String(definition.item_type), quantity_to_consume)
	return quantity_to_consume


## ADR-0021 prerequisite fix (Story 004, Crafting Resolution Flow, Rule 8
## step c): consumes up to `quantity` units across ANY unlocked stackable
## slot whose ItemDefinitionResource.item_type matches `item_type` — unlike
## consume_stackable(), which targets one specific item_id, recipe inputs
## are item_type-keyed (TD-craft-001) and may need to draw from multiple
## distinct item_ids sharing that type to satisfy one requirement. Callers
## (Crafting) MUST call has_items() first to guarantee full satisfaction —
## this method consumes whatever is actually available up to `quantity` and
## returns the amount actually consumed (may be less than requested), it
## does not itself re-validate sufficiency. Emits item_removed once per
## affected slot (its own real item_id and the amount taken from it), not
## one aggregate call with no real item_id.
## `emit_events` defaults to true (Story 004's crafting-consumption
## behavior). Story 005 (Component Repair) passes false — AC-6 explicitly
## requires repair's Common-material payment to fire no item_removed at
## all, unlike a crafting resolution's material consumption.
func consume_by_type(item_type: String, quantity: int, emit_events: bool = true) -> int:
	if quantity <= 0:
		return 0
	var remaining: int = quantity
	for i: int in range(_slots.size()):
		if remaining <= 0:
			break
		var slot: InventorySlot = _slots[i]
		if slot == null or slot.instance_id != -1 or slot.locked:
			continue
		var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
		if definition == null or String(definition.item_type) != item_type or definition.excluded_from_type_costs:
			continue
		var take: int = mini(slot.quantity, remaining)
		slot.quantity -= take
		remaining -= take
		if emit_events:
			GEventBus.item_removed.emit(String(slot.item_id), item_type, take)
		if slot.quantity == 0:
			_slots[i] = null
	return quantity - remaining


## TD-craft-001/TD-defbuild-002 resolution (Sprint 6, S6-06b): rarity-keyed
## counterpart to consume_by_type() — mirrors it exactly (same unlocked+
## stackable filtering, same slot-clearing-at-zero behavior), draws from
## whichever item_type(s) share the given rarity, in slot order. Which
## specific item_type is drawn from first is deliberately unspecified/
## arbitrary (slot iteration order) — a rarity-keyed cost is "any N items of
## this rarity," not "N of a specific material," per Formula 1/3's own
## design intent.
func consume_by_rarity(rarity: String, quantity: int, emit_events: bool = true) -> int:
	if quantity <= 0:
		return 0
	var remaining: int = quantity
	for i: int in range(_slots.size()):
		if remaining <= 0:
			break
		var slot: InventorySlot = _slots[i]
		if slot == null or slot.instance_id != -1 or slot.locked:
			continue
		var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
		if definition == null or definition.rarity != rarity:
			continue
		var take: int = mini(slot.quantity, remaining)
		slot.quantity -= take
		remaining -= take
		if emit_events:
			GEventBus.item_removed.emit(String(slot.item_id), String(definition.item_type), take)
		if slot.quantity == 0:
			_slots[i] = null
	return quantity - remaining


## Material-id-keyed counterpart to consume_by_type()/consume_by_rarity() —
## see has_items_by_material_id()'s doc comment for why this third axis
## exists. Consumes ONLY the exact given item_id (never a sibling sharing its
## item_type or rarity), same unlocked+stackable filtering and slot-clearing-
## at-zero behavior as the other two consume variants.
func consume_by_material_id(item_id: StringName, quantity: int, emit_events: bool = true) -> int:
	if quantity <= 0:
		return 0
	var remaining: int = quantity
	for i: int in range(_slots.size()):
		if remaining <= 0:
			break
		var slot: InventorySlot = _slots[i]
		if slot == null or slot.instance_id != -1 or slot.locked or slot.item_id != item_id:
			continue
		var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
		var take: int = mini(slot.quantity, remaining)
		slot.quantity -= take
		remaining -= take
		if emit_events and definition != null:
			GEventBus.item_removed.emit(String(slot.item_id), String(definition.item_type), take)
		if slot.quantity == 0:
			_slots[i] = null
	return quantity - remaining


const RecipePayment = preload("res://src/core/inventory/recipe_payment.gd")


func plan_payment(costs: Dictionary) -> RecipePayment:
	return RecipePayment.new(_slots, costs, _slot_pays_cost_key)


func consuming_would_free_a_slot(costs: Dictionary) -> bool:
	return plan_payment(costs).frees_slot


func _can_place_after(payment: RecipePayment, output: ItemDefinitionResource, quantity: int) -> bool:
	if not payment.valid or output == null or quantity <= 0:
		return false
	if output.is_unique_instance:
		return quantity == 1 and (payment.frees_slot or _find_first_empty_slot() >= 0)
	var cap: int = stack_cap_for(output)
	var remaining: int = quantity
	for i: int in _slots.size():
		var slot: InventorySlot = _slots[i]
		var debit: int = payment.debits.get(i, 0)
		if slot == null or (debit > 0 and debit == slot.quantity):
			remaining -= cap
		elif not slot.locked and slot.instance_id == -1 and slot.item_id == output.item_id:
			remaining -= cap - slot.quantity + debit
		if remaining <= 0:
			return true
	return false


func can_exchange(costs: Dictionary, output: ItemDefinitionResource, quantity: int) -> bool:
	return _can_place_after(plan_payment(costs), output, quantity)


## No signals between the preflight and committing all slot changes. This
## prevents a listener from taking the last output slot during item_removed.
func exchange(costs: Dictionary, output: ItemDefinitionResource, quantity: int,
		stats: Dictionary[StringName, float] = {}, rune_slots: int = 0, gold: int = 0,
		gold_source: StringName = &"forge_craft") -> bool:
	var payment: RecipePayment = plan_payment(costs)
	if not payment.valid or output == null or quantity <= 0 or gold < 0 or not GSanctuaryGold.can_afford(gold):
		return false
	if not _can_place_after(payment, output, quantity):
		if not output.is_unique_instance:
			GEventBus.item_pickup_rejected.emit(String(output.item_id), String(output.item_type), quantity, REASON_INVENTORY_FULL)
		return false
	var removed: Dictionary[int, InventorySlot] = _debit(payment)
	if output.is_unique_instance:
		add_unique_item(output, stats, rune_slots, -1, false)
	else:
		add_stackable(output, quantity, false)
	if gold > 0:
		GSanctuaryGold.spend(gold, gold_source)
	_notify_debits(payment, removed)
	GEventBus.item_added.emit(String(output.item_id), String(output.item_type), quantity)
	return true


func consume_recipe(costs: Dictionary) -> bool:
	var payment: RecipePayment = plan_payment(costs)
	if not payment.valid:
		return false
	_notify_debits(payment, _debit(payment))
	return true


func _debit(payment: RecipePayment) -> Dictionary[int, InventorySlot]:
	var removed: Dictionary[int, InventorySlot] = {}
	for i: int in payment.debits:
		var slot: InventorySlot = _slots[i]
		removed[i] = slot
		slot.quantity -= payment.debits[i]
		if slot.quantity == 0:
			_slots[i] = null
	return removed


func _notify_debits(payment: RecipePayment, removed: Dictionary[int, InventorySlot]) -> void:
	for i: int in removed:
		var id: StringName = removed[i].item_id
		var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(id)
		if definition != null:
			GEventBus.item_removed.emit(String(id), String(definition.item_type), payment.debits[i])


func _slot_pays_cost_key(slot: InventorySlot, key: StringName) -> bool:
	if ItemDefinitionResource.VALID_ITEM_TYPES.has(key):
		var type_definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
		return type_definition != null and type_definition.item_type == key and not type_definition.excluded_from_type_costs
	if key != &"" and ItemDefinitionResource.VALID_RARITIES.has(String(key)):
		var rarity_definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(slot.item_id)
		return rarity_definition != null and rarity_definition.rarity == String(key)
	return slot.item_id == key


## ADR-0021 prerequisite fix (Story 005, Component Repair): locates the slot
## by `instance_id` — NOT `item_id` as ADR-0021's own parameter naming
## suggests, since item_id identifies an item DEFINITION, not a specific
## copy; instance_id is this project's established sole key for unique-
## instance identity (control manifest, ADR-0016 Decision) and is the only
## way to target one specific damaged copy when multiple copies of the same
## item_id could exist. Sets damaged=false in place. Does NOT check `locked`
## (ADR-0021: in-place metadata mutations never check the equipped lock).
## Idempotent: returns true whether or not damaged was already false.
## Returns false only if instance_id is not found. Does not fire
## item_added/item_removed.
func clear_damaged_flag(instance_id: int) -> bool:
	for slot: InventorySlot in _slots:
		if slot != null and slot.instance_id == instance_id:
			slot.damaged = false
			return true
	return false


## Epic 08, Story 013 (ADR-0021/ADR-0025): imbues rune_id into the item
## identified by instance_id — NOT item_id as ADR-0021's own parameter naming
## suggests, same naming correction clear_damaged_flag() above already
## established for the identical ambiguity (item_id identifies a DEFINITION,
## not a specific copy; instance_id is this project's sole identity key for
## unique-instance items, control manifest/ADR-0016 Decision). Returns false
## — no mutation — if instance_id is not found or the target item's every
## rune slot is already filled (imbued_runes.size() >= rune_slot_count,
## AC-16(c)); the candidate rune is never consumed on a false return. Does
## NOT check `locked` (Forbidden rule — an explicit, architecturally-stated
## exemption to Rule 5, so a currently-equipped item can be imbued without an
## unequip->imbue->re-equip cycle, AC-16(a)). Does NOT fire item_added/
## item_removed (Guardrail) — this is an in-place metadata mutation, not a
## removal/recreation.
func apply_rune_to_item(instance_id: int, rune_id: String, _stat_delta: Dictionary) -> bool:
	for slot: InventorySlot in _slots:
		if slot == null or slot.instance_id != instance_id:
			continue
		if slot.imbued_runes.size() >= slot.rune_slot_count:
			return false
		slot.imbued_runes.append(StringName(rune_id))
		return true
	return false


## Ascension reward (2026-11-03): one more rune slot on the item with
## `instance_id`. In-place metadata change like apply_rune_to_item() (no
## item_added/item_removed, ignores `locked` so equipped gear qualifies).
## The cap and the shard cost are EquipmentForge.resolve_add_rune_slot()'s
## job. Returns false if no item has that instance_id.
func add_rune_slot(instance_id: int) -> bool:
	for slot: InventorySlot in _slots:
		if slot != null and slot.instance_id == instance_id:
			slot.rune_slot_count += 1
			return true
	return false


## Sets or clears the equipped/installed lock on `slot_index` (Story 004,
## ADR-0016 Decision: Inventory owns this flag itself — it is set/cleared by
## whichever caller reacts to a real equip/unequip event; Hero/Tower's EventBus
## wiring in a later story calls this, Inventory does not query Hero/Tower live,
## per the control manifest's no-direct-runtime-Node-reference rule). Returns
## false — no mutation — for an out-of-range or currently-empty slot index;
## true on success.
##
## A locked slot is never null, so it already structurally counts toward
## capacity via _find_first_empty_slot()'s existing null-only check (AC-12) —
## no separate capacity-check code path was needed for that half of this story.
##
## Usage:
##   inventory.set_slot_locked(2, true)   # on equip
##   inventory.set_slot_locked(2, false)  # on unequip
func set_slot_locked(slot_index: int, locked: bool) -> bool:
	if slot_index < 0 or slot_index >= _slots.size():
		return false
	var slot: InventorySlot = _slots[slot_index]
	if slot == null:
		return false
	slot.locked = locked
	return true


# ---------------------------------------------------------------------------
# Internal helpers
# ---------------------------------------------------------------------------


## Adds up to `amount` units to `slot`, never exceeding `cap`. Returns the amount
## actually added (0 if the slot is already at/over cap — rejected, not silently
## ignored: callers observe this via the return value). This is the ONLY place
## quantity is ever incremented on an existing slot; it never inspects item_id or
## instance_id itself — callers (add_stackable()) are responsible for only ever
## targeting a slot they've already confirmed is a valid merge target. Unique-instance
## slots are never passed here except at creation (quantity 0 -> 1), so a would-be
## "second unit into an already-occupied cap=1 slot" call correctly returns 0.
func _try_add_to_slot(slot: InventorySlot, cap: int, amount: int) -> int:
	var space: int = cap - slot.quantity
	if space <= 0:
		return 0
	var added: int = mini(space, amount)
	slot.quantity += added
	return added


## How many units of a stackable `definition` add_stackable() could place right
## now (open room in matching stacks + empty slots x stack cap). Lets a caller
## deliver only what fits, without add_stackable's "inventory full" rejection.
##
## Usage:
##   var fits: int = mini(amount, GInventory.stackable_room(shard_def))
func stackable_room(definition: ItemDefinitionResource) -> int:
	if definition == null or definition.is_unique_instance:
		return 0
	var cap: int = stack_cap_for(definition)
	var room: int = 0
	for slot: InventorySlot in _slots:
		if slot == null:
			room += cap
		elif slot.item_id == definition.item_id and slot.instance_id == -1 and not slot.locked:
			room += maxi(0, cap - slot.quantity)
	return room


## Stack size for a stackable `definition`: its own stack_cap when set,
## otherwise STACK_CAP_STACKABLE (99).
##
## Usage:
##   var cap: int = Inventory.stack_cap_for(shard_def)  # 999
static func stack_cap_for(definition: ItemDefinitionResource) -> int:
	if definition != null and definition.stack_cap > 0:
		return definition.stack_cap
	return STACK_CAP_STACKABLE


## First null (empty) index in _slots, or -1 if full.
func _find_first_empty_slot() -> int:
	for i: int in range(_slots.size()):
		if _slots[i] == null:
			return i
	return -1


# ---------------------------------------------------------------------------
# SaveRestorer interface (ADR-0003, ADR-0016)
# ---------------------------------------------------------------------------

## ADR-0003 SaveRestorer interface (per save_persistence.gd's own doc comment).
## Called by GSavePersistence._collect_save_data() to key this system's entry in
## the master save Dictionary.
func get_save_key() -> String:
	return "inventory"


## ADR-0003 primitive-only rule: no Resource, no StringName as a Dictionary key or
## value — item_id and stat_overrides keys are converted to String explicitly here,
## matching hero.gd's String(_primary_class) / proximity_data idiom. Serializes the
## slot array (each InventorySlot -> flat Dictionary, or {} for an empty slot) plus
## _next_instance_id (ADR-0016 Consequences > Negative: must itself be persisted so
## unique-instance IDs stay stable and non-colliding across save/load) plus
## _slot_tier (Story 003 — must be persisted so a restored save doesn't silently
## revert an expanded Inventory back to 10 slots).
func get_save_data() -> Dictionary:
	var slot_data: Array = []
	for slot: InventorySlot in _slots:
		if slot == null:
			slot_data.append({})
			continue
		var overrides_data: Dictionary = {}
		for key: StringName in slot.stat_overrides:
			overrides_data[String(key)] = slot.stat_overrides[key]
		var imbued_runes_data: Array = []
		for rune_id: StringName in slot.imbued_runes:
			imbued_runes_data.append(String(rune_id))
		slot_data.append({
			"item_id": String(slot.item_id),
			"quantity": slot.quantity,
			"instance_id": slot.instance_id,
			"stat_overrides": overrides_data,
			"locked": slot.locked,
			"damaged": slot.damaged,
			"rune_slot_count": slot.rune_slot_count,
			"imbued_runes": imbued_runes_data,
		})
	return {
		"slots": slot_data,
		"next_instance_id": _next_instance_id,
		"slot_tier": _slot_tier,
	}


## Restores all Story-001/Story-003 persisted fields. Returns false (not void!) on
## any malformed/missing data so SavePersistence's _restore_all_systems() falls back
## to reset_to_defaults() for this system (matching hero.gd's restore_save_data()
## idiom). Validates presence and type of every expected key — for every slot entry
## too — before mutating any field, so a rejected payload has no partial-restore
## side effects.
##
## Story 003 addition: the expected slot-array size is no longer the fixed
## STARTING_SLOT_COUNT — it is derived from the restored `slot_tier` (0 = 18 slots,
## 1-5 = SlotExpansionCostTable's slots_after for that tier). A payload whose
## `slots` size doesn't match its own claimed `slot_tier` is rejected as malformed,
## same as any other internally-inconsistent save data.
func restore_save_data(data: Dictionary) -> bool:
	if not (data.has("slots") and data.has("next_instance_id") and data.has("slot_tier")):
		return false

	var slot_tier_raw: Variant = data["slot_tier"]
	if not (slot_tier_raw is int):
		return false
	var slot_tier: int = slot_tier_raw as int
	if slot_tier < 0 or slot_tier > SlotExpansionCostTable.MAX_TIER:
		return false

	var expected_slot_count: int = _expected_slot_capacity_for_tier(slot_tier)
	if expected_slot_count == -1:
		return false

	var slots_raw: Variant = data["slots"]
	if not (slots_raw is Array):
		return false
	var slots_array: Array = slots_raw as Array
	if slots_array.size() != expected_slot_count:
		return false

	var next_id_raw: Variant = data["next_instance_id"]
	if not (next_id_raw is int):
		return false

	var restored_slots: Array[InventorySlot] = []
	restored_slots.resize(expected_slot_count)
	## TD-inv-001: defense-in-depth against a hand-edited or corrupted save —
	## the only real writer (get_save_data()) always emits well-formed output
	## today, but a malformed instance_id (duplicate, or >= the restored
	## counter) would otherwise silently set up a future collision the
	## moment a new unique item is added.
	var seen_instance_ids: Dictionary = {}  # instance_id(int) -> true

	for i: int in range(expected_slot_count):
		var entry_raw: Variant = slots_array[i]
		if not (entry_raw is Dictionary):
			return false
		var entry: Dictionary = entry_raw as Dictionary

		if entry.is_empty():
			restored_slots[i] = null
			continue

		if not (entry.has("item_id") and entry.has("quantity") and entry.has("instance_id")
				and entry.has("stat_overrides") and entry.has("locked")):
			return false

		var item_id_raw: Variant = entry["item_id"]
		var quantity_raw: Variant = entry["quantity"]
		var instance_id_raw: Variant = entry["instance_id"]
		var overrides_raw: Variant = entry["stat_overrides"]
		var locked_raw: Variant = entry["locked"]
		# "damaged" is a newer field (Story 005, ADR-0021) — defaults to false
		# for saves written before it existed, rather than rejecting the
		# whole payload as malformed for missing a field that didn't exist yet.
		var damaged_raw: Variant = entry.get("damaged", false)
		# "rune_slot_count"/"imbued_runes" (Epic 08, Story 010, ADR-0025) —
		# same backward-compat default rationale as "damaged" above.
		var rune_slot_count_raw: Variant = entry.get("rune_slot_count", 0)
		var imbued_runes_raw: Variant = entry.get("imbued_runes", [])

		if not (item_id_raw is String):
			return false
		if not (quantity_raw is int):
			return false
		if not (instance_id_raw is int):
			return false
		if not (overrides_raw is Dictionary):
			return false
		if not (locked_raw is bool):
			return false
		if not (damaged_raw is bool):
			return false
		if not (rune_slot_count_raw is int):
			return false
		if not (imbued_runes_raw is Array):
			return false

		var quantity_val: int = quantity_raw as int
		var instance_id_val: int = instance_id_raw as int
		if quantity_val < 0:
			return false
		if instance_id_val < -1:
			return false
		if instance_id_val != -1:
			# Unique-instance slot (Equipment / stat-rolled Tower Component).
			if quantity_val > STACK_CAP_UNIQUE:
				return false
			if instance_id_val >= (next_id_raw as int):
				return false  # would collide with a future add_unique_item() draw
			if seen_instance_ids.has(instance_id_val):
				return false  # duplicate instance_id across restored slots
			seen_instance_ids[instance_id_val] = true
		else:
			if quantity_val > stack_cap_for(GGameDataRegistry.get_item_definition(StringName(item_id_raw as String))):
				return false

		var restored_overrides: Dictionary[StringName, float] = {}
		for key: Variant in (overrides_raw as Dictionary):
			if not (key is String):
				return false
			var value: Variant = (overrides_raw as Dictionary)[key]
			if not (value is float or value is int):
				return false
			restored_overrides[StringName(key as String)] = float(value)

		var restored_imbued_runes: Array[StringName] = []
		for rune_id: Variant in (imbued_runes_raw as Array):
			if not (rune_id is String):
				return false
			restored_imbued_runes.append(StringName(rune_id as String))

		var slot := InventorySlot.new()
		slot.item_id = StringName(item_id_raw as String)
		slot.quantity = quantity_raw as int
		slot.instance_id = instance_id_raw as int
		slot.stat_overrides = restored_overrides
		slot.locked = locked_raw as bool
		slot.damaged = damaged_raw as bool
		slot.rune_slot_count = rune_slot_count_raw as int
		slot.imbued_runes = restored_imbued_runes
		restored_slots[i] = slot

	_slots = restored_slots
	# Self-repair (2026-10-07): unique items saved with quantity 0 (equip_item()
	# never set it before) would otherwise be invisible in the inventory grid.
	for slot: InventorySlot in _slots:
		if slot != null:
			_normalize_unique_quantity(slot)
	_next_instance_id = next_id_raw as int
	_slot_tier = slot_tier
	return true


## Clears all Story-001/Story-003 persisted fields to their starting values: 10
## empty slots, instance-id counter reset to 0, slot tier reset to 0 (un-expanded).
## Called by SavePersistence when no save data exists for this key, or when
## restore_save_data() rejects malformed data. Also called directly from _ready()
## (matching hero.gd's precedent) so an Inventory that never has
## GSavePersistence.load_slot() called on it (a quick mission start, or a test that
## add_child()s it) still has valid empty-slot state rather than field defaults.
## Idempotent — safe to call more than once in the same session without
## double-allocating slots (QA Test Cases, AC-1 edge case): it always reassigns
## _slots to a fresh 10-null array rather than appending.
func reset_to_defaults() -> void:
	_slots = []
	_slots.resize(STARTING_SLOT_COUNT)
	for i: int in range(STARTING_SLOT_COUNT):
		_slots[i] = null
	for slot_name: String in EQUIPMENT_SLOT_NAMES:
		var placeholder := InventorySlot.new()
		placeholder.locked = true
		_slots[EQUIPMENT_SLOT_INDEX[slot_name]] = placeholder
	_next_instance_id = 0
	_slot_tier = 0


## Expected slot-array size for a given completed-tier count (Story 003). 0 ->
## STARTING_SLOT_COUNT (the un-expanded base); 1-5 -> SlotExpansionCostTable's
## slots_after for that tier. Returns -1 for any tier outside [0, MAX_TIER] — a
## deliberately impossible sentinel size (never a valid slots_array.size()), so
## callers (restore_save_data()) can treat it as an unambiguous validation failure.
func _expected_slot_capacity_for_tier(tier: int) -> int:
	if tier == 0:
		return STARTING_SLOT_COUNT
	var row: Dictionary = SlotExpansionCostTable.get_cost_for_tier(tier)
	if row.is_empty():
		return -1
	return row[SlotExpansionCostTable.KEY_SLOTS_AFTER] as int
