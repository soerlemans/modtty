package util

import "base:runtime"

/*
 * Retrieve context to enable logging and default context configuration.
 */

@(private)
g_ctx: runtime.Context

capture_rt_ctx :: proc() {
	g_ctx = context
}

obtain_rt_ctx :: proc() -> runtime.Context {
    return g_ctx
}