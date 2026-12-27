package scripting

import "base:runtime"
import "core:c"
import "core:fmt"
import "core:log"
import "core:sys/posix"

import j "../ffi/janet"

import ml "../session/modeline"
import p "../session/preferences"
import u "../util"

when ODIN_OS == .Windows {
	foreign import kernel32 "system:kernel32.lib"
	foreign kernel32 {
		GetCurrentProcessId :: proc "stdcall" () -> u32 ---
	}
} else {
	// foreign import libc "system:c"
	// foreign libc {
	// 	getpid :: proc "c" () -> c.int ---
	// }
}

cfun_getpid :: proc "c" (argc: c.int, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 0)

	pid: c.int
	when ODIN_OS == .Windows {
		pid = c.int(GetCurrentProcessId())
	} else {
		pid = c.int(posix.getpid())
	}

	return j.janet_wrap_integer(pid)
}

register_cfun_os :: proc(env: ^j.JanetTable) {
	j.janet_def(env, "getpid", j.janet_wrap_cfunction(cfun_getpid), "(getpid)\n\nGet PID.")
}
