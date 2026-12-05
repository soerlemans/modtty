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
import u "../../util"

import p "../preferences"

// TODO: Someday make the modeline asynchronous so it doesnt poll.

// TODO: Think of if this should be shared in the cell?
// As in a unified read only type of deal?
// Or perhaps directly accessible from a function as a global inside of Janet?

// Holds data that is communicated back over the ipc tunnel.
// Which can then be used by the callbacks.
ShellData :: struct {
	last_cmd: string,
	cwd:      string,
	updated:  bool,
}

Modeline :: struct {
	state:     ShellData,
	callbacks: [dynamic]ModelineCell,
}

invoke_modeline_cb :: proc(env: ^j.JanetTable, cell: ^ModelineCell) -> string {
	empty_str := strings.clone("")

	j_props := j.janet_wrap_table(cell.props)
	args := [1]j.Janet{j_props}

	fiber := j.janet_fiber(cell.callback, 64, 1, &args[0])
	if fiber == nil {
		log.errorf("Failed to allocate Janet fiber for modeline callback!")
		return empty_str
	}
	fiber.env = env

	result: j.Janet
	sig := j.janet_continue(fiber, j.janet_wrap_nil(), &result)

	if sig == .JANET_SIGNAL_ERROR {
		j.janet_stacktrace(fiber, result)
		return empty_str
	} else if sig != .JANET_SIGNAL_OK {
		log.errorf("Modeline callback signaled error (%v): %v!", sig, result)
		return empty_str
	}

	if j.janet_istype(result, .JANET_STRING) {
		raw_str := string(j.janet_unwrap_string(result))
		return strings.clone(raw_str)
	} else {
		log.errorf("Unsupported return type for modeline callback: %v!", result)
	}

	return empty_str
}

render_modeline :: proc(
	ctx: ^r.RenderContext,
	win_h, win_w: f32,
	env: ^j.JanetTable,
	modeline: ^Modeline,
	prefs: ^p.Preferences,
) {
	// Diagnostic spacer bar.
	modeline_rect := sdl.FRect {
		0,
		f32(win_h) - prefs.modeline_height,
		f32(win_w),
		prefs.modeline_height,
	}
	sdl.SetRenderDrawColor(
		ctx.renderer,
		prefs.modeline_bg.r,
		prefs.modeline_bg.g,
		prefs.modeline_bg.b,
		prefs.modeline_bg.a,
	)
	sdl.RenderFillRect(ctx.renderer, &modeline_rect)

	y := f32(win_h - 18) / f32(r.font_h)

	b, err := strings.builder_make()
	if err != nil {
		log.errorf("Cant allocate strings builder.")
		return
	}
	defer strings.builder_destroy(&b)

	// Higher priority items should be on the left on the modeline.
	slice.sort_by(modeline.callbacks[:], proc(l, r: ModelineCell) -> bool {
		lhs := l
		rhs := r
		return cell_props_priority(&lhs) > cell_props_priority(&rhs)
	})

	sep := string("")
	now := u.timestamp_ms()
	for &cell in modeline.callbacks {
		interval_ms := u.Timestamp(cell_props_interval_ms(&cell))
		treshold := cell.last_invoke + interval_ms
		if now > treshold {
			copy_str := invoke_modeline_cb(env, &cell)
			defer delete(copy_str)

			cell.last_invoke = u.timestamp_ms()
			t.set_text(&cell.cached_text, copy_str)
		}
		str := t.as_string(&cell.cached_text)

		if len(str) == 0 do continue
		if cell_props_visibility(&cell) == false do continue

		// TODO: Check interval_ms for if we have passed the update rate.

		strings.write_string(&b, sep)
		strings.write_string(&b, str)

		sep = string(" | ")
	}

	ml_text := strings.to_string(b)
	r.render_string(ctx, ml_text, 1, y, prefs.modeline_fg)
}

modeline_init :: proc() -> ^Modeline {
	modeline := new(Modeline)
	modeline.callbacks = make([dynamic]ModelineCell, 0, 16)

	return modeline
}

modeline_destroy :: proc(modeline: ^Modeline) {
	if modeline != nil {
		delete(modeline.callbacks)
	}
}
