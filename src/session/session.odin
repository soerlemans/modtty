package session

import j "../ffi/janet"

import p "preferences"
import ml "modeline"
import tty "tty"

Session :: struct {
	env:      ^j.JanetTable,
	prefs:    ^p.Preferences,
	term:     ^tty.Terminal,
	modeline: ^ml.Modeline,
}
