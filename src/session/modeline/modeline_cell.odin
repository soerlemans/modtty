package modeline

import j "../../ffi/janet"
import t "../../types"
import u "../../util"

PROPS_PRIORITY :: "priority"
PROPS_VISIBLE :: "visible"
PROPS_INTERVAL_MS :: "interval_ms"

PROPS_DEFAULT_PRIORITY :: 200
PROPS_DEFAULT_INTERVAL_MS :: 100 // Ms.

CachedText :: t.FixedText(256)

// TODO: Decide if this is needed.
ModelineCellKind :: enum {
	STATUS,
	ANIMATION,
}

ModelineCell :: struct {
	last_invoke: u.Timestamp,
	cached_text: CachedText,
	callback:    ^j.JanetFunction, // Callback returning string.
	props:       ^j.JanetTable, // Property table to access and modify from callback.
}

cell_props_priority :: proc(cell: ^ModelineCell) -> i32 {
	key := j.janet_keywordv(PROPS_PRIORITY)

	val := j.janet_table_get(cell.props, key)
	if j.janet_istype(val, .JANET_NUMBER) == false {
		return PROPS_DEFAULT_PRIORITY
	}

	num := i32(j.janet_unwrap_integer(val))
	if num < 0 {
		num = 0
	}
	return num
}

cell_props_visibility :: proc(cell: ^ModelineCell) -> bool {
	key := j.janet_keywordv(PROPS_VISIBLE)

	val := j.janet_table_get(cell.props, key)
	if j.janet_istype(val, .JANET_BOOLEAN) == false {
		return true
	}

	// TODO: Introduce helpers for unwrapping boilerplate.
	return j.janet_unwrap_boolean(val) != 0
}

cell_props_interval_ms :: proc(cell: ^ModelineCell) -> u64 {
	key := j.janet_keywordv(PROPS_INTERVAL_MS)

	val := j.janet_table_get(cell.props, key)
	if j.janet_istype(val, .JANET_NUMBER) == false {
		return PROPS_DEFAULT_INTERVAL_MS
	}
	interval := j.janet_unwrap_integer(val)
	return u64(max(interval, 0))
}
