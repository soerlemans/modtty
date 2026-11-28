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

set_text :: proc(t: ^FixedText($N), src: string) -> bool {
	max_bytes := N - 1
	if len(src) > max_bytes {
		return false
	}
	copied := copy(t.buf[:max_bytes], src)
	t.buf[copied] = 0
	t.len = copied
	return true
}

as_string :: proc(t: ^FixedText($N)) -> string {
	return string(t.buf[:t.len])
}

as_cstring :: proc(t: ^FixedText($N)) -> cstring {
	n := min(t.len, N - 1)
	t.buf[n] = 0
	return cstring(&t.buf[0])
}
