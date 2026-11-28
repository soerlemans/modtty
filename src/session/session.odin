package session

import j "../ffi/janet"

import r "../render"

import ml "modeline"
import p "preferences"
import tty "tty"

Session :: struct {
	env:        ^j.JanetTable,
	render_ctx: ^r.RenderContext,
	prefs:      ^p.Preferences,
	term:       ^tty.Terminal,
	modeline:   ^ml.Modeline,
}
