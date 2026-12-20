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
Modeline :: struct {
	callbacks: [dynamic]ModelineCell,
}

handle_janet_signal :: proc(sig: j.JanetSignal, fiber: ^j.JanetFiber, result: j.Janet) {
	#partial switch sig {
	case .JANET_SIGNAL_OK:
	case .JANET_SIGNAL_ERROR:
		log.error("Modeline callback signaled error(%v): %v!", sig, result)
		j.janet_stacktrace(fiber, result)
	case .JANET_SIGNAL_EVENT:
		log.error(
			"Modeline callback yielded to event loop (avoid ev/*, os/execute, os/proc-wait)!",
		)
		j.janet_stacktrace(fiber, result)
	case .JANET_SIGNAL_YIELD, .JANET_SIGNAL_DEBUG, .JANET_SIGNAL_INTERRUPT:
		log.warnf("Modeline callback stopped with signal (%v)!", sig)
		j.janet_stacktrace(fiber, result)
	case:
		// We dont support user signals as of writing so just handle as an error.
		log.errorf("Modeline callback raised unhandled signal (%v)!", sig)
		j.janet_stacktrace(fiber, result)
	}
}

invoke_modeline_cb :: proc(env: ^j.JanetTable, cell: ^ModelineCell) -> string {
	j_props := j.janet_wrap_table(cell.props)
	args := [1]j.Janet{j_props}

	fiber := j.janet_fiber(cell.callback, 64, 1, &args[0])
	if fiber == nil {
		log.errorf("Failed to allocate Janet fiber for modeline callback!")
		return strings.clone("")
	}
	fiber.env = env

	result: j.Janet
	sig := j.janet_continue(fiber, j.janet_wrap_nil(), &result)
	if sig != .JANET_SIGNAL_OK {
		handle_janet_signal(sig, fiber, result)
		return strings.clone("")
	}

	if j.janet_istype(result, .JANET_STRING) {
		raw_str := string(j.janet_unwrap_string(result))
		return strings.clone(raw_str)
	} else {
		log.errorf("Unsupported return type for modeline callback: %v!", result)
	}

	return strings.clone("")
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
		// TODO: Move treshold checks to own function.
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
