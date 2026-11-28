package modeline

import "base:runtime"
import "core:c"
import "core:c/libc"
import "core:fmt"
import "core:log"
import "core:os"
import "core:slice"
import "core:sort"
import "core:strings"
import "core:sys/posix"

import sdl "vendor:sdl3"
import ttf "vendor:sdl3/ttf"

import j "../../ffi/janet"
import r "../../render"
import t "../../types"


PROPS_PRIORITY :: "priority"
PROPS_VISIBLE :: "visible"
PROPS_INTERVAL_MS :: "visible"

PROPS_DEFAULT_PRIORITY :: 200

// TODO: Decide if this is needed.
ModelineCellKind :: enum {
	STATUS,
	ANIMATION,
}

ModelineCell :: struct {
	callback: ^j.JanetFunction, // Callback returning string.
	props:    ^j.JanetTable, // Property table to access and modify from callback.
}

cell_props_priority :: proc(cell: ModelineCell) -> i32 {
	key := j.janet_keyword(PROPS_PRIORITY)

	val := j.janet_table_get(cell.props, key)
	if !j.janet_istype(val, .JANET_NUMBER) {
		return PROPS_DEFAULT_PRIORITY
	}

	num := i32(j.janet_unwrap_integer(val))
	if num < 0 {
		num = 0
	}
	return num
}

cell_props_visibility :: proc(cell: ModelineCell) -> bool {
	key := j.janet_keyword(PROPS_VISIBLE)

	val := j.janet_table_get(cell.props, key)
	if j.janet_istype(val, .JANET_BOOLEAN) {
		return true
	}

	// TODO: Introduce helpers for unwrapping boilerplate.
	return j.janet_unwrap_boolean(val) != 0
}

cell_props_interval_ms :: proc(cell: ModelineCell) -> i32 {
	key := j.janet_keyword(PROPS_PRIORITY)

	val := j.janet_table_get(cell.props, key)
	if j.janet_istype(val, .JANET_NUMBER) {
		return PROPS_DEFAULT_PRIORITY
	}

	num := i32(j.janet_unwrap_integer(val))
	if num < 0 {
		num = 0
	}
	return num
}
