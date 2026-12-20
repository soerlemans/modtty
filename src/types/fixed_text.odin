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
	data: [N]u8,
	len:  int,
}

set_text :: proc(ft: ^FixedText($N), src: string) -> bool {
	max_bytes := N - 1
	if len(src) > max_bytes {
		log.errorf("String (%s) exceeds max_bytes (%d)", src, max_bytes)
		return false
	}

	copied := copy(ft.data[:max_bytes], src)
	ft.data[copied] = 0
	ft.len = copied
	return true
}

max_bytes :: proc(ft: ^FixedText($N)) -> int {
	return N - 1
}

copy_to_buf :: proc(buf: []u8, src: string) -> string {
	if len(buf) == 0 {
		return ""
	}
	max_len := len(buf) - 1
	n := min(len(src), max_len)
	copy(buf[:n], src[:n])
	buf[n] = 0
	return string(buf[:n])
}

as_string :: proc(ft: ^FixedText($N)) -> string {
	return string(ft.data[:ft.len])
}

as_cstring :: proc(ft: ^FixedText($N)) -> cstring {
	n := min(ft.len, N - 1)
	ft.data[n] = 0

	return cstring(&ft.data[0])
}

copy_fixed_text :: proc(src: ^FixedText($N)) -> FixedText(N) {
	dst: FixedText($N)
	copy(dst.data[:src.len], src.data[:src.len])
	dst.len = src.len

	return dst
}

is_empty :: proc(src: ^FixedText($N)) -> bool {
	return ft.len == 0
}
