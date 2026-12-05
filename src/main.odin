package main

import "core:c"
import "core:c/libc"
import "core:fmt"
import "core:log"
import "core:os"
import "core:strings"
import "core:sys/posix"

import sdl "vendor:sdl3"
import ttf "vendor:sdl3/ttf"

import j "ffi/janet"
import vterm "ffi/vterm"
import scr "scripting"

import r "render"
import s "session"
import ipc "session/ipc"
import ml "session/modeline"
import p "session/preferences"
import tty "session/tty"
import t "types"
import u "util"

// TODO: mainly need to cleanup some of the rendering stuff cause it looks unkept.
// Also just in general I need to think more cleanly about overal arch.
// And how to keep everything performant as the whole design is kind of bolted on.
// As PTY's are absolutely ancient.

FpsContext :: struct {
	fps:         f32,
	fps_color:   sdl.Color,
	frame_count: u32,
	last_tick:   u64,
}

update_fps :: proc(ctx: ^FpsContext) {
	current_tick := sdl.GetTicks()
	ctx.frame_count += 1
	if current_tick - ctx.last_tick >= 1000 {
		ctx.fps = f32(ctx.frame_count) * 1000.0 / f32(current_tick - ctx.last_tick)
		ctx.frame_count = 0
		ctx.last_tick = current_tick
	}
}

is_modifier_key :: proc(key: sdl.Keycode) -> bool {
	return(
		key == sdl.K_LCTRL ||
		key == sdl.K_RCTRL ||
		key == sdl.K_LSHIFT ||
		key == sdl.K_RSHIFT ||
		key == sdl.K_LALT ||
		key == sdl.K_RALT ||
		key == sdl.K_LGUI ||
		key == sdl.K_RGUI \
	)
}

handle_keybind :: proc(sesh: ^s.Session, event: sdl.Event) {
	// If only a modifier was pressed just ignore.
	if is_modifier_key(event.key.key) do return

	// TODO: Move to function.
	kmod: vterm.VTermModifier = .NONE
	is_ctrl := (event.key.mod & (sdl.KMOD_LCTRL | sdl.KMOD_RCTRL)) != {}
	if is_ctrl {
		kmod |= .CTRL
	}

	is_shift := (event.key.mod & (sdl.KMOD_LSHIFT | sdl.KMOD_RSHIFT)) != {}
	if is_shift {
		kmod |= .SHIFT
	}

	is_alt := (event.key.mod & (sdl.KMOD_LALT | sdl.KMOD_RALT)) != {}
	if is_alt {
		kmod |= .ALT
	}

	switch event.key.key {
	// TODO: Clean up.
	case sdl.K_RETURN:
		vterm.vterm_keyboard_key(sesh.term.vt, .ENTER, kmod)

	case sdl.K_BACKSPACE:
		vterm.vterm_keyboard_key(sesh.term.vt, .BACKSPACE, kmod)

	case sdl.K_TAB:
		vterm.vterm_keyboard_key(sesh.term.vt, .TAB, kmod)

	case sdl.K_ESCAPE:
		vterm.vterm_keyboard_key(sesh.term.vt, .ESCAPE, kmod)

	case sdl.K_UP:
		vterm.vterm_keyboard_key(sesh.term.vt, .UP, kmod)

	case sdl.K_DOWN:
		vterm.vterm_keyboard_key(sesh.term.vt, .DOWN, kmod)

	case sdl.K_LEFT:
		vterm.vterm_keyboard_key(sesh.term.vt, .LEFT, kmod)

	case sdl.K_RIGHT:
		vterm.vterm_keyboard_key(sesh.term.vt, .RIGHT, kmod)

	case sdl.K_INSERT:
		vterm.vterm_keyboard_key(sesh.term.vt, .INS, kmod)

	case sdl.K_DELETE:
		vterm.vterm_keyboard_key(sesh.term.vt, .DEL, kmod)

	case sdl.K_HOME:
		vterm.vterm_keyboard_key(sesh.term.vt, .HOME, kmod)

	case sdl.K_END:
		vterm.vterm_keyboard_key(sesh.term.vt, .END, kmod)

	case sdl.K_PAGEUP:
		vterm.vterm_keyboard_key(sesh.term.vt, .PAGEUP, kmod)

	case sdl.K_PAGEDOWN:
		vterm.vterm_keyboard_key(sesh.term.vt, .PAGEDOWN, kmod)

	case:
		// Ignore empty modifiers and if only a shift is present.
		// As we have capitalization be handled by .TEXT_INPUT case.
		if kmod != .NONE && (kmod & (.SHIFT)) == .NONE {
			// SDL Keytypes map to ASCII table.
			vterm.vterm_keyboard_unichar(sesh.term.vt, u32(event.key.key), kmod)
			sesh.term.dirty = true
		}
	}
}

main :: proc() {
	log_level: log.Level = .Debug when ODIN_DEBUG else .Info
	context.logger = log.create_console_logger(log_level)
	defer log.destroy_console_logger(context.logger)

	log.debug("DEBUG logging enabled!")

	// TODO: Move session init and destruction into a single place.
	sesh: s.Session

	// Sets preferences to gruvbox default.
	sesh.prefs = p.preferences_init()
	defer free(sesh.prefs)

	// Initialize modeline.
	sesh.modeline = ml.modeline_init()
	defer ml.modeline_destroy(sesh.modeline)

	// For now we pick 800x600 as default size.
	win_w := i32(800)
	win_h := i32(600)
	log.debugf("Window dimensions: %dx%d", win_w, win_h)

	// Libvterm setup
	cols, rows: i32 = 80, 24 // Defaults.
	state: tty.TerminalStatus
	sesh.term, state = tty.terminal_init(rows, cols, sesh.tun)
	if state != .OK {
		fmt.println("Failed to init Terminal!")
		return
	}
	defer tty.terminal_destroy(sesh.term)

	// Initialize scripting backend.
	sesh.env = scr.init_scripting(&sesh)
	defer scr.deinit_scripting()

	sesh.tun = ipc.ipc_init()
	if sesh.tun == nil {
		log.error("Shell IPC setup failed")
		os.exit(1)
	}
	defer ipc.ipc_destroy(sesh.tun)

	// Initialize SDL3/TTF with window, etc.
	sesh.render_ctx = r.render_ctx_init(win_w, win_h, sesh.prefs)
	if sesh.render_ctx == nil {
		os.exit(1)
	}
	defer r.render_ctx_destroy(sesh.render_ctx)

	// Event loop.
	fps_ctx := FpsContext{60.0, u.ccode_to_color("#4ADE80"), 0, sdl.GetTicks()}
	for running := true; running; {
		update_fps(&fps_ctx)

		// Poll if there is new input from PTY.
		if tty.poll_terminal(sesh.term) != .OK {
			fmt.println("Polling error")
			break
		}

		event: sdl.Event
		for sdl.PollEvent(&event) {
			#partial switch event.type {
			case .QUIT:
				running = false

			case .KEY_DOWN:
				handle_keybind(&sesh, event)

			case .TEXT_INPUT:
				text_ptr := event.text.text
				for r in string(text_ptr) {
					vterm.vterm_keyboard_unichar(sesh.term.vt, u32(r), .NONE)
				}

			case .WINDOW_RESIZED:
				win_w = event.window.data1
				win_h = event.window.data2

				// TODO: Update PTY and LIBVTERM.
				tty.resize_terminal(
					sesh.term,
					f32(win_w),
					f32(win_h),
					f32(r.font_w),
					f32(r.font_h),
					sesh.prefs,
				)
				sesh.term.dirty = true
			}
		}

		// TODO: Figure out how to pass this stuff to the modeline.
		cmd_buf: ipc.IpcFixedBuf
		cwd_buf: ipc.IpcFixedBuf
		if ipc.ipc_recv_msg(sesh.tun, &cmd_buf, &cwd_buf) {
			log.infof("IPC CWD: %v, CMD %v", t.as_string(&cwd_buf), t.as_string(&cmd_buf))
			// TODO: Use the CMD or PWD...
		}

		r.render_clear(sesh.render_ctx, sesh.prefs)

		tty.render_terminal(sesh.term, sesh.render_ctx, sesh.prefs)
		ml.render_modeline(
			sesh.render_ctx,
			f32(win_h),
			f32(win_w),
			sesh.env,
			sesh.modeline,
			sesh.prefs,
		)

		// Draw FPS on debug builds.
		when ODIN_DEBUG {
			fps_text := fmt.aprintf("FPS: %d", int(fps_ctx.fps))
			defer delete(fps_text)
			x_col := max(f32(win_w / r.font_w) - f32(len(fps_text)), 0.0)
			// y_col := max(f32(win_h / r.font_h) - 2, 0.0)
			y_col: f32 = 0.0

			r.render_string(sesh.render_ctx, fps_text, x_col, y_col, fps_ctx.fps_color)
		}

		sdl.RenderPresent(sesh.render_ctx.renderer)
		free_all(context.temp_allocator) // Clear all temp allocations.
	}
}
