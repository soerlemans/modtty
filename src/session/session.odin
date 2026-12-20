package session

import "core:fmt"
import "core:log"
import "core:os"

import j "../ffi/janet"

import r "../render"
import scr "../scripting"
import t "../types"

import i "ipc"
import ml "modeline"
import p "preferences"
import tty "tty"

// TODO: Should contain win_w, and win_h
Session :: struct {
	env:        ^j.JanetTable,
	render_ctx: ^r.RenderContext,
	tun:        ^i.IpcTunnel,
	prefs:      ^p.Preferences,
	modeline:   ^ml.Modeline,
	sh_props:   ^i.ShellProperties,
	term:       ^tty.Terminal,
}


session_init :: proc(win_w, win_h: i32) -> ^Session {
	sesh := new(Session)

	// Initialize
	sesh.tun = i.ipc_init()
	if sesh.tun == nil {
		log.error("Shell IPC setup failed")
		return nil
	}

	// Sets preferences to gruvbox default.
	sesh.prefs = p.preferences_init()
	sesh.modeline = ml.modeline_init()
	sesh.sh_props = i.shell_properties_init()

	// TODO: Move behind window setup so we have access to the fonts cell height.
	// And can directly set the default window size correctly.

	// Libvterm setup
	cols, rows: i32 = 80, 24 // Defaults.
	state: tty.TerminalStatus
	sesh.term, state = tty.terminal_init(rows, cols, sesh.tun)
	if state != .OK {
		fmt.println("Failed to init Terminal!")
		return nil
	}

	// Initialize scripting backend, which can change preferences.
	sesh.env = scr.init_scripting(sesh.prefs, sesh.modeline, sesh.sh_props)

	// Initialize SDL3/TTF with window, etc.
	log.debugf("Window dimensions: %dx%d", win_w, win_h)
	sesh.render_ctx = r.render_ctx_init(win_w, win_h, sesh.prefs)
	if sesh.render_ctx == nil {
		return nil
	}

	return sesh
}


session_destroy :: proc(sesh: ^Session) {
	if sesh == nil do return

	if sesh.render_ctx != nil {
		r.render_ctx_destroy(sesh.render_ctx)
	}

	if sesh.tun != nil {
		i.ipc_destroy(sesh.tun)
	}

	if sesh.prefs != nil {
		free(sesh.prefs)
	}

	if sesh.modeline != nil {
		ml.modeline_destroy(sesh.modeline)
	}

	if sesh.sh_props != nil {
		i.shell_properties_destroy(sesh.sh_props)
	}

	if sesh.term != nil {
		tty.terminal_destroy(sesh.term)
	}

	scr.deinit_scripting()
	free(sesh)
}

poll_shell_ipc :: proc(sesh: ^Session) {
	// TODO: Figure out how to pass this stuff to the modeline.
	cmd_buf: i.IpcFixedBuf
	cwd_buf: i.IpcFixedBuf
	if i.ipc_recv_msg(sesh.tun, &cwd_buf, &cmd_buf) {
		cwd_str := t.as_string(&cwd_buf)
		i.update_cwd(sesh.sh_props, cwd_str)

		cmd_str := t.as_string(&cmd_buf)
		i.update_cmd(sesh.sh_props, cmd_str)

		log.infof("IPC CWD: %v, CMD %v", cmd_str, cwd_str)
	}
}
