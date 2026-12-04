class_name IdSort
extends RefCounted
## Stable alphabetical sorting for id arrays.
##
## `Array.sort()` on StringName values compares their interned pointers, not
## their text (verified on 4.6.2: [&"zeta", &"alpha"] stays in that order). The
## pointers depend on load order, so a list of ids sorted that way can come out
## in a different order on every launch. Use `IdSort.by_name(ids)` wherever a
## UI list or a pick has to keep the same order: it compares the ids as Strings.
##
## Usage: var ids: Array = registry.keys(); IdSort.by_name(ids)


## Sorts `ids` in place by their text (StringName and String mixed is fine).
static func by_name(ids: Array) -> void:
	ids.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
