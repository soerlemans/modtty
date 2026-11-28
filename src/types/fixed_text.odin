package types

import "core:c"
import "core:c/libc"
import "core:encoding/hex"
import "core:fmt"
import "core:log"
import "core:os"
import "core:strings"
import "core:sys/posix"

FixedText :: struct($N: int) {
	buf: [N]u8,
	len: int,
}

set_text :: proc(ft: ^FixedText($N), src: string) -> bool {
	max_bytes := N - 1
	if len(src) > max_bytes {
		log.errorf("String (%s) exceeds max_bytes (%d)", src, max_bytes)
		return false
	}

	copied := copy(ft.buf[:max_bytes], src)
	ft.buf[copied] = 0
	ft.len = copied
	return true
}

max_bytes :: proc(ft: ^FixedText($N)) -> int {
	return N - 1
}

as_string :: proc(ft: ^FixedText($N)) -> string {
	return string(ft.buf[:ft.len])
}

as_cstring :: proc(ft: ^FixedText($N)) -> cstring {
	n := min(ft.len, N - 1)
	ft.buf[n] = 0

	return cstring(&ft.buf[0])
}
