package session

import j "../ffi/janet"

import r "../render"

import ipc "ipc"
import ml "modeline"
import p "preferences"
import tty "tty"

Session :: struct {
	env:        ^j.JanetTable,
	render_ctx: ^r.RenderContext,
	tun:        ^ipc.IpcTunnel,
	prefs:      ^p.Preferences,
	term:       ^tty.Terminal,
	modeline:   ^ml.Modeline,
}
