package tty

import "base:runtime"
import "core:c"
import "core:c/libc"
import "core:encoding/entity"
import "core:fmt"
import "core:log"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"
import "core:sys/posix"

import sdl "vendor:sdl3"
import ttf "vendor:sdl3/ttf"

import j "../../ffi/janet"
import punix "../../ffi/platform_unix"
import sys_u "../../ffi/sys_util"
import vterm "../../ffi/vterm"

import render "../../render"
import ipc "../ipc"
import p "../preferences"
import sh "../shell"

READ_BUF_SIZE :: 4096

TerminalStatus :: enum {
	OK,
	FAIL,
}

PollStatus :: enum {
	OK,
	PTY_EOF,
	PTY_ERROR,
}

OscCommand :: enum c.int {
	Cwd            = 7,
	SemanticPrompt = 133,
}

// Scrollback line stored in your own ring buffer
ScrollbackLine :: struct {
	cells: []vterm.VTermScreenCell,
}

Terminal :: struct {
	// Virtual term.
	vt:               ^vterm.VTerm,
	vt_state:         ^vterm.VTermState,
	vt_screen:        ^vterm.VTermScreen,
	rows:             c.int,
	cols:             c.int,

	// For communication with PTY.
	pty_fd:           posix.FD,
	read_buf:         [READ_BUF_SIZE]u8,
	poll_fds:         [1]posix.pollfd,

	// Rendering & UI state updated by callbacks.
	// TODO: Move to separate struct.
	dirty:            bool,
	// TODO: Mark lines as dirty individually.
	cursor_pos:       vterm.VTermPos,
	cursor_visible:   bool,
	title:            string,
	bell_rung:        bool,

	// Scrollback.
	// FIXME: Currently not a ringbuffer which should be fixed.
	scrollback:       [dynamic]ScrollbackLine,
	scrollback_index: int,
	max_scrollback:   int,

	// Shell Properties
	sh_props:         ^sh.ShellProperties,
}

// Sends keystrokes and terminal query responses back to shell.
on_vterm_output :: proc "c" (s: [^]u8, len: c.size_t, user: rawptr) {
	context = runtime.default_context()
	term := cast(^Terminal)user

	if len > 0 {
		posix.write(posix.FD(term.pty_fd), s, uint(len))
	}
}

on_damage :: proc "c" (rect: vterm.VTermRect, user: rawptr) -> c.int {
	context = runtime.default_context()
	term := cast(^Terminal)user

	// Simple approach: mark whole vt_screen dirty.
	// Advanced approach: union `rect` into a dirty bounding box.
	term.dirty = true
	return 1
}

on_moverect :: proc "c" (dest: vterm.VTermRect, src: vterm.VTermRect, user: rawptr) -> c.int {
	term := cast(^Terminal)user
	// Most GPU terminals just mark dirty and redraw the grid from vterm.VTermScreen,
	// because redrawing 80x24 instanced quads is faster than copying VRAM rects.
	term.dirty = true
	return 1
}

// Tracks cursor coordinates & visibility.
on_movecursor :: proc "c" (
	pos: vterm.VTermPos,
	oldpos: vterm.VTermPos,
	visible: c.int,
	user: rawptr,
) -> c.int {
	term := cast(^Terminal)user

	term.cursor_pos = pos
	term.cursor_visible = (visible != 0)
	term.dirty = true

	return 1
}

// Handles window title (OSC 0/2), cursor shape, altscreen, etc.
on_settermprop :: proc "c" (prop: vterm.VTermProp, val: ^vterm.VTermValue, user: rawptr) -> c.int {
	term := cast(^Terminal)user
	#partial switch prop {
	case .TITLE:
	// val.str is a VTermStringFragment { str: [^]u8, len: size_t, initial: bool, final: bool }
	// Copy fragments into term.title to update your OS window title bar
	case .CURSORSHAPE:
	// val.number: 1 = Block, 2 = Underline, 3 = Bar
	case .CURSORBLINK:
	// val.boolean: toggle cursor blink timer
	case .ALTSCREEN:
	// val.boolean: true when entering vim/htop, false when exiting
	case .MOUSE:
	// val.number: mouse reporting mode requested by TUI app
	}
	return 1
}

on_bell :: proc "c" (user: rawptr) -> c.int {
	term := cast(^Terminal)user
	term.bell_rung = true // Trigger visual flash or audio chime.
	return 1
}

on_resize :: proc "c" (rows: c.int, cols: c.int, user: rawptr) -> c.int {
	term := cast(^Terminal)user

	term.rows = rows
	term.cols = cols
	term.dirty = true

	return 1
}

// Saves a line that scrolled off the top.
on_sb_pushline :: proc "c" (cols: c.int, cells: [^]vterm.VTermScreenCell, user: rawptr) -> c.int {
	term := cast(^Terminal)user

	// IMPORTANT: `cells` is only valid during this callback! You MUST copy it.
	// Also note: "c" calling convention has no Odin context, so establish default_context().
	context = runtime.default_context()

	line_copy := slice.clone(cells[:cols])
	if len(term.scrollback) >= term.max_scrollback {
		delete(term.scrollback[0].cells)
		ordered_remove(&term.scrollback, 0) // In production, use a ring buffer instead of shifting
	}
	append(&term.scrollback, ScrollbackLine{cells = line_copy})
	return 1
}

// Required for scrollback): Restores a line when the window grows taller
on_sb_popline :: proc "c" (cols: c.int, cells: [^]vterm.VTermScreenCell, user: rawptr) -> c.int {
	term := cast(^Terminal)user
	if len(term.scrollback) == 0 {
		return 0 // Tell libvterm there is no history left to pop
	}

	context = runtime.default_context()
	last := pop(&term.scrollback)
	defer delete(last.cells)

	// Copy saved cells back into libvterm's buffer, padding or truncating to `cols`
	copy_count := min(int(cols), len(last.cells))
	copy(cells[:copy_count], last.cells[:copy_count])
	for i in copy_count ..< int(cols) {
		cells[i] = {} // Blank-fill remaining columns if terminal got wider
	}
	return 1 // Tell libvterm a line was restored
}

// Clear terminal screen.
on_sb_clear :: proc "c" (user: rawptr) -> c.int {
	term := cast(^Terminal)user
	context = runtime.default_context()
	for line in term.scrollback {
		delete(line.cells)
	}
	clear(&term.scrollback)
	return 1
}

// We never change the callbacks during runtime so its effectively a constant.
VTERM_SCREEN_CALLBACKS := vterm.VTermScreenCallbacks {
	damage      = on_damage,
	moverect    = on_moverect,
	movecursor  = on_movecursor,
	settermprop = on_settermprop,
	bell        = on_bell,
	resize      = on_resize,
	sb_pushline = on_sb_pushline,
	sb_popline  = on_sb_popline,
	sb_clear    = on_sb_clear,
}

// Extracts the raw percent-encoded path from a `file://` URI.
extract_file_uri_path :: proc(uri: string) -> (string, bool) {
	prefix := "file://"
	if !strings.has_prefix(uri, prefix) {
		return "", false
	}

	rest := uri[len(prefix):]
	slash_idx := strings.index_byte(rest, '/')
	if slash_idx < 0 {
		return "", false
	}

	return rest[slash_idx:], true
}

on_osc_fallback :: proc "c" (
	command: c.int,
	frag: vterm.VTermStringFragment,
	user: rawptr,
) -> c.int {
	context = runtime.default_context()
	term := cast(^Terminal)user

	osc_cmd := OscCommand(command)
	libc.printf("[osc %d] %.*s\n", command, libc.int(frag.len), frag.str)
	switch osc_cmd {
	case .Cwd:
		if frag.str == nil || frag.len == 0 do return 0
		encoded_frag := string(frag.str[:frag.len])
		log.debugf("Encoded frag(%v): %v", osc_cmd, encoded_frag)

		filepath, ok := extract_file_uri_path(encoded_frag)
		if !ok do return 0
		decoded, was_allocation, err := entity.percent_decode(filepath)
		defer if was_allocation do delete(decoded)
		if err != nil {
			log.errorf("Error: %v", err)
			return 0
		}

		sh.update_cwd(term.sh_props, decoded)
		return 1

	case .SemanticPrompt:
		if frag.str == nil || frag.len == 0 do return 0
		frag := string(frag.str[:frag.len])
		log.debugf("Frag(%v): %v", osc_cmd, frag)

		if len(frag) > 2 do return 0
		if frag[0] == u8('D') {
			val, ok := strconv.parse_int(frag[2:], 10)
			if !ok {
				log.errorf("Failed to parse exit code from OSC 133.")
				return 0
			}

			sh.update_exit_code(term.sh_props, i32(val))
		}
	}

	// Error Unhandeld.
	return 0
}

VTERM_STATE_FALLBACKS := vterm.VTermStateFallbacks {
	osc = on_osc_fallback,
}

// Child process which spawns the shell.
shell_process :: proc(tun: ^ipc.IpcTunnel) {
	posix.setenv("TERM", "xterm-256color", true)
	if tun != nil {
		posix.setenv("MODTTY_SOCKET", tun.path, true)
	}

	term := libc.getenv("TERM")
	shell := libc.getenv("SHELL")

	if len(shell) == 0 {
		shell = cstring("/bin/sh")
	}

	when ODIN_DEBUG {
		log.infof("TERM=%s", term)
		log.infof("SHELL=%s", shell)
		if tun != nil {
			log.infof("MODTTY=%s", tun.path)
		} else {
			log.warn("MODTTY unset not ipc shell intergration!")
		}
	}

	res := posix.execlp(shell, shell, nil)
	if res == -1 {
		libc.perror("execlp")
		os.exit(int(res))
	}
	os.exit(0)
}

// Fork PTY and setup child process/PTY.
pty_init :: proc(rows, cols: i32, tun: ^ipc.IpcTunnel) -> posix.FD {
	// PTY setup.
	pty_fd: posix.FD = -1
	ws := sys_u.winsize {
		ws_row    = u16(rows),
		ws_col    = u16(cols),
		ws_xpixel = 0,
		ws_ypixel = 0,
	}
	pid := sys_u.forkpty(&pty_fd, nil, nil, &ws)
	if pid < 0 {
		libc.perror("Failed to open PTY")
		os.exit(0)
	}

	// Child process flow launches shell.
	if pid == 0 {
		shell_process(tun)
	}

	// Set master PTY non-blocking so we can poll it cleanly in the UI loop
	flags := posix.fcntl(pty_fd, .GETFL, 0)

	O_NONBLOCK := transmute(c.int)posix.O_Flags{.NONBLOCK}
	posix.fcntl(pty_fd, .SETFL, flags | O_NONBLOCK, 0)

	return pty_fd
}

// Resize terminal tell libvterm to resize and send TIOCSWINSZ via ioctl.
resize_terminal :: proc(term: ^Terminal, win_w, win_h, font_w, font_h: f32, pref: ^p.Preferences) {
	available_h := win_h - pref.modeline_height
	cols := int(win_w / font_w)
	rows := int(available_h / font_h)

	// TODO: Test absolute minimum if this works properly and doesnt break anything.
	// Absolute minimum.
	if cols < 10 {cols = 10}
	if rows < 5 {rows = 5}

	// Update libvterm grid size.
	vterm.vterm_set_size(term.vt, c.int(rows), c.int(cols))

	// Notify the kernel PTY of the new dimensions.
	ws := punix.winsize {
		ws_row    = u16(rows),
		ws_col    = u16(cols),
		ws_xpixel = u16(win_w),
		ws_ypixel = u16(win_h),
	}
	punix.ioctl(i32(term.pty_fd), punix.TIOCSWINSZ, &ws)
}

// Drawing terminal:
// Draw our cursor.
draw_cursor :: proc(renderer: ^sdl.Renderer, x, y, w, h: f32) {
	// TODO: Use a specific color or have it configurable, which color or form the the cursor is?
	// For now just default to block as its superior.

	// Draw a semi-transparent or solid white cursor box.
	sdl.SetRenderDrawColor(renderer, 200, 200, 200, 200)
	rect := sdl.FRect {
		x = x,
		y = y,
		w = w,
		h = h,
	}
	sdl.RenderFillRect(renderer, &rect)
}

// Check if the terminal has any new data we need to write to libvterm to handle.
poll_terminal :: proc(term: ^Terminal) -> PollStatus {
	WAIT_MS :: 20

	fds_ptr := &term.poll_fds[0]
	ret := posix.poll(fds_ptr, 1, WAIT_MS) // Wait for a maximum of 20ms.

	if ret > 0 && .IN in term.poll_fds[0].revents {
		raw_ptr := raw_data(term.read_buf[:])

		bytes_read := posix.read(term.pty_fd, raw_ptr, READ_BUF_SIZE)
		if bytes_read > 0 {
			write_len := c.size_t(bytes_read)
			vterm.vterm_input_write(term.vt, raw_ptr, write_len)
		} else if bytes_read == 0 {
			// EOF: child closed the PTY.
			return .PTY_EOF
		} else {
			// n == -1: check errno.
			err := posix.errno()
			if !(err == .EAGAIN || err == .EWOULDBLOCK) {
				libc.perror("Error in poll_terminal.")
				return .PTY_ERROR
			}
		}
	}

	return .OK
}

// Indexed colors are changeable by
override_indexed_color :: proc(vc: ^vterm.VTermColor, prefs: ^p.Preferences) {
	// Default background color is completely black RGB(0, 0, 0).
	// So if that is the case we override it with our preferences set background color.
	tag_idx := (vc.type & u8(vterm.VTermColorType.VTERM_COLOR_TYPE_MASK))
	if tag_idx == u8(vterm.VTermColorType.VTERM_COLOR_INDEXED) {
		if vc.indexed.idx < len(p.AnsiColors) {
			ansi_idx := p.AnsiColors(vc.indexed.idx)
			color := &prefs.ansi_colors[ansi_idx]

			// Change union from indexed color to RGB color.
			vc.rgb.type =
				(vc.type & ~u8(vterm.VTermColorType.VTERM_COLOR_TYPE_MASK)) |
				u8(vterm.VTermColorType.VTERM_COLOR_RGB)
			vc.rgb.red = color.r
			vc.rgb.green = color.g
			vc.rgb.blue = color.b
		}
	}
}

override_bg_color :: proc(vc_bg: ^vterm.VTermColor, prefs: ^p.Preferences) {
	// Default background color is completely black RGB(0, 0, 0).
	// So if that is the case we override it with our preferences set background color.
	tag_idx := (vc_bg.type & u8(vterm.VTermColorType.VTERM_COLOR_TYPE_MASK))
	if tag_idx == u8(vterm.VTermColorType.VTERM_COLOR_RGB) {
		if vc_bg.rgb.red == 0 && vc_bg.rgb.green == 0 && vc_bg.rgb.blue == 0 {
			vc_bg.rgb.red = prefs.bg_color.r
			vc_bg.rgb.green = prefs.bg_color.g
			vc_bg.rgb.blue = prefs.bg_color.b
		}
	} else {
		override_indexed_color(vc_bg, prefs)
	}
}

// Will either fetch from the current vterm screen, or fetch cell from scrollback buffer.
viewport_get_cell :: proc(
	term: ^Terminal,
	cell_pos: vterm.VTermPos,
	cell: ^vterm.VTermScreenCell,
) {
	adjusted_cell_pos := cell_pos

	// Scroll back handling.
	if len(term.scrollback) > 0 && term.scrollback_index > 0 {
		idx := i32(term.scrollback_index)
		if adjusted_cell_pos.row > idx {
			adjusted_cell_pos.row -= i32(term.scrollback_index)
			vterm.vterm_screen_get_cell(term.vt_screen, adjusted_cell_pos, cell)
		} else {
			sb_row := term.scrollback_index - int(adjusted_cell_pos.row)
			sb_col := adjusted_cell_pos.col

			row_len := len(term.scrollback)
			if sb_row < row_len {
				col_len := len(term.scrollback[sb_row].cells)

				if int(sb_col) < col_len {
					cell^ = term.scrollback[sb_row].cells[sb_col]
					return
				}
			}
			cell^ = vterm.VTermScreenCell{}
		}
		return
	}

	// Fetch directly from screen.
	vterm.vterm_screen_get_cell(term.vt_screen, adjusted_cell_pos, cell)
}

render_terminal :: proc(
	term: ^Terminal,
	render_ctx: ^render.RenderContext,
	prefs: ^p.Preferences,
) {
	// Only redraw if there is new data.
	// if term.dirty == false do return
	term.dirty = false

	renderer := render_ctx.renderer
	CELL_W := f32(render.font_w)
	CELL_H := f32(render.font_h)

	// Draw the solid background rectangle for every cell first.
	// (so wide glyphs or antialiasing don't bleed across cell borders).
	for row in 0 ..< term.rows {
		col: i32 = 0
		for col < term.cols {
			cell: vterm.VTermScreenCell
			cell_pos := vterm.VTermPos {
				row = row,
				col = col,
			}
			viewport_get_cell(term, cell_pos, &cell)

			// Enforce our set background color.
			override_indexed_color(&cell.fg, prefs)
			override_bg_color(&cell.bg, prefs)

			// Convert indexed/default colors into concrete RGB.
			vterm.vterm_screen_convert_color_to_rgb(term.vt_screen, &cell.fg)
			vterm.vterm_screen_convert_color_to_rgb(term.vt_screen, &cell.bg)

			// Handle reverse video attribute (used by selections, cursors, status bars).
			fg, bg := cell.fg, cell.bg
			if cell.attrs.reverse != 0 {
				fg, bg = bg, fg
			}

			width := i32(max(cell.width, 1))
			px_x := f32(col) * CELL_W
			px_y := f32(row) * CELL_H

			// Draw background.
			render.draw_rect(renderer, px_x, px_y, f32(width) * CELL_W, CELL_H, bg)

			// Draw the glyph if the cell is not empty (`chars[0] == 0` means space/blank).
			if cell.chars[0] != 0 {
				render.draw_glyph(render_ctx, rune(cell.chars[0]), px_x, px_y, fg, CELL_W, CELL_H)
			}

			col += width
		}
	}

	if term.cursor_visible {
		cx := f32(term.cursor_pos.col) * CELL_W
		cy := f32(term.cursor_pos.row) * CELL_H
		draw_cursor(renderer, cx, cy, CELL_W, CELL_H)
	}
}

// Scrolling:
terminal_scroll_up :: proc(term: ^Terminal, step: int = 1) {
	if len(term.scrollback) > 0 {
		if term.scrollback_index < (len(term.scrollback) - step) {
			term.scrollback_index += step
		}
	}
}

terminal_scroll_down :: proc(term: ^Terminal, step: int = 1) {
	if term.scrollback_index > step {
		term.scrollback_index -= step
	} else {
		term.scrollback_index = 0
	}
}

// Call when a character is sent.
terminal_scroll_reset :: proc(term: ^Terminal) {
	if term.scrollback_index > 0 {
		term.scrollback_index = 0
	}
}

// Page version for scrolling up.
terminal_scroll_page_up :: proc(term: ^Terminal) {
	terminal_scroll_up(term, int(term.rows))
}

terminal_scroll_page_down :: proc(term: ^Terminal) {
	terminal_scroll_down(term, int(term.rows))
}

// Init:
terminal_init :: proc(rows, cols: i32, tun: ^ipc.IpcTunnel = nil) -> (^Terminal, TerminalStatus) {
	term := new(Terminal)
	status := TerminalStatus.FAIL
	if term == nil do return term, status
	defer if status != .OK do free(term)

	// PTY setup.
	pfd := pty_init(rows, cols, tun)
	if pfd < 0 {
		log.errorf("Failed to init PTY: %d", pfd)
		os.exit(1)
	}
	defer if status != .OK do posix.close(pfd)

	// Init members.
	term.pty_fd = pfd
	term.poll_fds = [1]posix.pollfd{{fd = pfd, events = {.IN}}}

	term.scrollback_index = 0
	term.max_scrollback = 10000

	term.sh_props = sh.shell_properties_init()

	term.rows = rows
	term.cols = cols

	// Init vterm.
	term.vt = vterm.vterm_new(rows, cols)
	if term.vt == nil do return term, status

	vterm.vterm_set_utf8(term.vt, 1)

	// Obtan state.
	term.vt_state = vterm.vterm_obtain_state(term.vt)
	vterm.vterm_state_reset(term.vt_state, 1)

	// Obtain screen.
	term.vt_screen = vterm.vterm_obtain_screen(term.vt)
	vterm.vterm_screen_reset(term.vt_screen, 1)

	// Set callbacks.
	vterm.vterm_output_set_callback(term.vt, on_vterm_output, term)
	vterm.vterm_screen_set_callbacks(term.vt_screen, &VTERM_SCREEN_CALLBACKS, term)
	vterm.vterm_screen_set_unrecognised_fallbacks(term.vt_screen, &VTERM_STATE_FALLBACKS, term)

	status = .OK
	return term, status
}

terminal_destroy :: proc(term: ^Terminal) {
	if term == nil do return

	if term.vt != nil {
		vterm.vterm_free(term.vt)

		term.vt = nil
		term.vt_state = nil
		term.vt_screen = nil
	}

	if term.pty_fd > -1 {
		posix.close(term.pty_fd)
	}

	if term.sh_props != nil {
		sh.shell_properties_destroy(term.sh_props)
	}

	free(term)
}
