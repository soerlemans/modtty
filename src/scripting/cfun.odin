package scripting

import j "../ffi/janet"

// Register native j.Janet functions.
register_cfun :: proc(env: ^j.JanetTable) {
	register_cfun_preferences(env)
	register_cfun_modeline(env)
	register_cfun_shell(env)
	register_cfun_os(env)
}
