package janet

import "core:c"
import "core:strconv"
import "base:runtime"
import "core:log"
import "core:fmt"
import "core:strings"

import t "../../types"

// FIXME: No Windows compilation at the moment.
when ODIN_OS == .Windows {
		foreign import libjanet {
				"../../../deps/build/janet.lib"
		}
} else when ODIN_OS == .Darwin || ODIN_OS == .Linux {
		foreign import libjanet {
				// "../../../deps/build/libjanet.a",
				"system:janet"
		}
}

// Janet's primary 64-bit tagged value type.
// Janet :: u64
Janet :: struct #raw_union {
    u64:     u64,
    i64:     i64,
    number:  f64,
    pointer: rawptr,
}

#assert(size_of(Janet) == 8)

JanetString :: cstring
JanetSymbol :: cstring
JanetKeyword :: cstring
JanetTuple :: []^Janet

JanetCFunction :: #type proc "c" (argc: i32, argv: [^]Janet) -> Janet

// Opaque pointer types for Janet VM constructs.
// TODO: Define fully.
JanetTable :: struct {}
JanetFunction :: struct {}
JanetEvalFlags :: c.int

/* All possible types */
JanetType :: enum c.int {
	JANET_NUMBER,
	JANET_NIL,
	JANET_BOOLEAN,
	JANET_FIBER,
	JANET_STRING,
	JANET_SYMBOL,
	JANET_KEYWORD,
	JANET_ARRAY,
	JANET_TUPLE,
	JANET_TABLE,
	JANET_STRUCT,
	JANET_BUFFER,
	JANET_FUNCTION,
	JANET_CFUNCTION,
	JANET_ABSTRACT,
	JANET_POINTER,
}

/* Fiber signals */
JanetSignal :: enum c.int {
    JANET_SIGNAL_OK,
    JANET_SIGNAL_ERROR,
    JANET_SIGNAL_DEBUG,
    JANET_SIGNAL_YIELD,
    JANET_SIGNAL_USER0,
    JANET_SIGNAL_USER1,
    JANET_SIGNAL_USER2,
    JANET_SIGNAL_USER3,
    JANET_SIGNAL_USER4,
    JANET_SIGNAL_USER5,
    JANET_SIGNAL_USER6,
    JANET_SIGNAL_USER7,
    JANET_SIGNAL_USER8,
    JANET_SIGNAL_USER9,
    JANET_SIGNAL_INTERRUPT = JANET_SIGNAL_USER8,
    JANET_SIGNAL_EVENT = JANET_SIGNAL_USER9,
}

JanetFiberStatus :: enum c.int {
    JANET_STATUS_DEAD,
    JANET_STATUS_ERROR,
    JANET_STATUS_DEBUG,
    JANET_STATUS_PENDING,
    JANET_STATUS_USER0,
    JANET_STATUS_USER1,
    JANET_STATUS_USER2,
    JANET_STATUS_USER3,
    JANET_STATUS_USER4,
    JANET_STATUS_USER5,
    JANET_STATUS_USER6,
    JANET_STATUS_USER7,
    JANET_STATUS_USER8,
    JANET_STATUS_USER9,
    JANET_STATUS_NEW,
    JANET_STATUS_ALIVE
}

// TODO: REFCOUNT UT SIZE DIFFERS PER PLATFORM WE NEED TO ACCOUNT FOR THIS LATER.
JanetGCObjectData :: struct #raw_union {
		next: ^JanetGCObject,
    refcount: i32, // For threaded abstract types.
}

JanetGCObject :: struct {
    flags: i32,
		data: JanetGCObjectData
}

JanetBuffer :: struct {
    gc: JanetGCObject,
    count: i32,
    capacity: i32,
    data: ^u8,
}

JanetStringHead  :: struct {
    gc : JanetGCObject,
    length, i32,
    hash: i32,
    data: ^u8,
}

JanetFiber :: struct {
		gc: JanetGCObject, // GC Object stuff.
    flags: i32, // More flags.
    frame: i32, // Index of the stack frame.
    stackstart: i32, // Beginning of next args.
    stacktop: i32, // Top of stack. Where values are pushed and popped from.
    capacity: i32, // How big is the stack memory.
    maxstack: i32, // Arbitrary defined limit for stack overflow.
    env: ^JanetTable, // Dynamic bindings table (usually current environment).
    data: ^Janet, // Dynamically resized stack memory.
    child: ^JanetFiber, // Keep linked list of fibers for restarting pending fibers.
		last_value: Janet, // Last returned value from a fiber.
}

@(default_calling_convention = "c")
foreign libjanet {
	// Janet VM:
	janet_init :: proc "c" () -> c.int ---
	janet_deinit :: proc "c" () ---
	janet_core_env :: proc "c" (replacements: rawptr) -> ^JanetTable ---
	janet_continue :: proc(fiber: ^JanetFiber, input: Janet, output: ^Janet) -> JanetSignal ---


	// Call a function.
	janet_pcall :: proc(fun: ^JanetFunction, argn: i32, argv: ^Janet, out: ^Janet, f: ^^JanetFiber) -> JanetSignal ---
	janet_call :: proc(fun: ^JanetFunction, argn: i32, argv: ^Janet) -> Janet ---
	janet_mcall :: proc(name: cstring, argn: i32, argv: ^Janet) -> Janet ---
	janet_stacktrace :: proc(fiber: ^JanetFiber, err: Janet) -> Janet ---

	// String functions:
	janet_string_head ::proc(s: JanetString) -> ^JanetStringHead  ---

	// Typing:
	janet_type :: proc "c" (x: Janet) -> JanetType ---
	janet_checktype :: proc "c" (x: Janet, type: JanetType ) -> c.int ---
	janet_truthy :: proc "c" (x: Janet) -> c.int ---

	// Environment:
	janet_gcroot :: proc "c" (root: Janet) ---
	janet_gcunroot :: proc "c" (root: Janet) -> c.int ---

	janet_fiber :: proc "c"(callee: ^JanetFunction, capacity: i32, argc: i32, argv: ^Janet) -> ^JanetFiber ---
	janet_fiber_reset :: proc "c"(fiber: ^JanetFiber, callee: ^JanetFunction, argc: i32, argv: ^Janet) -> ^JanetFiber ---
	janet_fiber_status :: proc "c"(fiber: ^JanetFiber) -> JanetFiberStatus ---
	janet_fiber_can_resume :: proc "c"(fiber: ^JanetFiber) -> c.int ---
	janet_current_fiber :: proc "c"() -> ^JanetFiber ---
	janet_root_fiber :: proc "c"() -> ^JanetFiber ---

	janet_setdyn :: proc "c" (name: cstring, val: Janet) ---
	janet_dyn :: proc "c" (name: cstring) -> Janet ---
	janet_def :: proc "c" (env: ^JanetTable, name: cstring, val: Janet, documentation: cstring) ---

	// Execution:
	janet_dobytes :: proc "c" (env: ^JanetTable, str: ^u8, len: i32, sourcePath: cstring, out: ^Janet) -> c.int ---
	janet_dostring :: proc "c" (env: ^JanetTable, str: cstring, sourcePath: cstring, out: ^Janet) -> c.int ---

	// String:
	janet_string :: proc "c" (buf: cstring, len: i32) -> JanetString ---

	// C types:
	janet_symbol :: proc "c" (str: cstring, len: i32) -> JanetSymbol ---
	janet_csymbol :: proc "c" (str: cstring) -> JanetSymbol ---
	janet_cstring :: proc "c" (str: cstring) -> JanetString ---

	// Table
	janet_table :: proc "c" (cap: i32) -> ^JanetTable ---
	janet_table_get :: proc "c" (t: ^JanetTable, key: Janet) -> Janet ---
	janet_table_put :: proc "c" (t: ^JanetTable, key: Janet, val: Janet) ---

	// Wrap:
	janet_wrap_nil :: proc "c" () -> Janet ---
	// janet_wrap_number :: proc "c" (x: f64) -> Janet ---
	janet_wrap_true :: proc "c" () -> Janet ---
	janet_wrap_false :: proc "c" () -> Janet ---
	janet_wrap_boolean :: proc "c" (val: c.bool) -> Janet ---
	janet_wrap_string :: proc "c" (s: JanetString) -> Janet ---
	janet_wrap_keyword :: proc "c" (sym: JanetKeyword) -> Janet ---
  	janet_wrap_function :: proc "c" (fn: ^JanetFunction) -> Janet ---
  	janet_wrap_cfunction :: proc "c" (fn: JanetCFunction) -> Janet ---
	janet_wrap_table :: proc "c" (x: ^JanetTable) -> Janet ---
	janet_wrap_pointer :: proc "c" (x: rawptr) -> Janet ---
	// janet_wrap_integer :: proc "c" (x: c.int) -> Janet ---

	// TODO explain.
	when ODIN_OS != .Darwin {
		janet_wrap_number :: proc "c" (x: f64) -> Janet ---
        janet_wrap_integer :: proc(x: c.int) -> Janet ---
    }
	
	// TODO: Figure out.
    // janet_nanbox_from_double :: proc(d: f64) -> Janet ---

	// Unwrap:
	janet_unwrap_integer :: proc "c" (x: Janet) -> i32 ---
	janet_unwrap_number :: proc "c" (x: Janet) -> f64 ---
	janet_unwrap_table :: proc "c" (x: Janet) -> ^JanetTable ---
	janet_unwrap_buffer :: proc "c" (x: Janet) -> ^JanetBuffer ---
	janet_unwrap_string :: proc "c" (x: Janet) -> JanetString ---
	janet_unwrap_symbol :: proc "c" (x: Janet) -> JanetSymbol ---
	janet_unwrap_keyword :: proc "c" (x: Janet) -> JanetKeyword ---
	janet_unwrap_function :: proc "c" (x: Janet) -> ^JanetFunction ---
	janet_unwrap_pointer :: proc "c" (x: Janet) -> rawptr ---
	janet_unwrap_boolean :: proc "c" (x: Janet) -> c.int ---

	janet_arity :: proc "c" (arity: i32, min: i32, max: i32) ---
	janet_fixarity :: proc "c" (arity: i32, fix: i32) ---

	// Error:
  janet_panic         :: proc "c" (format: cstring) ---
  janet_panicf         :: proc "c" (format: cstring, #c_vararg args: ..any) ---
}

// JANET_NANBOX fixes.
when ODIN_OS == .Darwin {
	janet_wrap_number :: proc "c" (r: f64) -> Janet {
	    return Janet{number = r}
	}
	
	janet_wrap_integer :: proc "c" (x: i32) -> Janet {
	    return Janet{number = f64(x)}
	}	

}

// Janet helpers.
janet_keywordv :: proc(str: string) -> Janet {
	cstr:= strings.clone_to_cstring(str)
	defer delete(cstr)

	sym := janet_symbol(cstr, i32(len(str)))
	return janet_wrap_keyword(sym)
}

janet_ckeywordv :: proc(cstr: cstring) -> Janet {
	sym := janet_csymbol(cstr)
	return janet_wrap_keyword(sym)
}

janet_stringv :: proc(str: string) -> Janet {
	assert(len(str) < int(max(i32)), "String to large to marshal to Janet.")

	cstr:= strings.clone_to_cstring(str)
	defer delete(cstr)

	return janet_wrap_string(janet_cstring(cstr))
}

janet_cstringv :: proc(cstr: cstring) -> Janet {
	assert(len(cstr) < int(max(i32)), "String to large to marshal to Janet.")

	return janet_wrap_string(janet_cstring(cstr))
}

// Absolute setdyn by directly setting the value in env.
janet_absolute_setdyn :: proc(env: ^JanetTable, key: cstring, ptr: rawptr) {
		janet_table_put(env, janet_ckeywordv(key), janet_wrap_pointer(ptr))
}

// TODO: Move the helpers somewhere logical?
// Table utility functions.
janet_set_table_bool :: proc(tbl: ^JanetTable, key: string, val: bool) {
	j_key := janet_keywordv(key)
	j_val := janet_wrap_boolean(val)

	janet_table_put(tbl, j_key, j_val)
}

janet_set_table_i32 :: proc(tbl: ^JanetTable, key: string, val: i32) {
	j_key := janet_keywordv(key)
	j_val := janet_wrap_integer(c.int(val))

	janet_table_put(tbl, j_key, j_val)
}

janet_set_table_str :: proc(tbl: ^JanetTable, key: string, val: string) {
		cstr:= strings.clone_to_cstring(val)
		defer delete(cstr)

		j_key := janet_keywordv(key)
		j_val := janet_wrap_string(janet_string(cstr, i32(len(val))))

		janet_table_put(tbl, j_key, j_val)
}

janet_istype :: proc(x: Janet, type: JanetType ) -> bool {
		// janet_checktype returns non zero integer when types match.
		return janet_checktype(x, type) != 0
}

janet_value_to_string :: proc(val: Janet, allocator := context.allocator) -> (string, runtime.Allocator_Error) {
	b := strings.builder_make(allocator)
	defer if b.buf.allocator.procedure == nil {
		strings.builder_destroy(&b)
	}

	switch janet_type(val) {
	case .JANET_NIL:
		return strings.clone("nil", allocator)
	case .JANET_BOOLEAN:
		s := janet_unwrap_boolean(val) != 0 ? "true" : "false"
		return strings.clone(s, allocator)
	case .JANET_NUMBER:
		strings.write_f64(&b, janet_unwrap_number(val), 'g')
		return strings.to_string(b), nil
	case .JANET_STRING:
		return strings.clone(string(janet_unwrap_string(val)), allocator)
	case .JANET_SYMBOL:
		strings.write_byte(&b, '\'')
		strings.write_string(&b, string(janet_unwrap_symbol(val)))
		return strings.to_string(b), nil
	case .JANET_KEYWORD:
		strings.write_byte(&b, ':')
		strings.write_string(&b, string(janet_unwrap_keyword(val)))
		return strings.to_string(b), nil
	case .JANET_BUFFER:
			/* FIXME: Make working.
		buf := janet_unwrap_buffer(val)
		if buf != nil && buf.data != nil && buf.count > 0 {
			return strings.clone(string(buf.data[:buf.count]), allocator)
		}
			*/
		return strings.clone("<buffer>", allocator)
	case .JANET_ARRAY:
		return strings.clone("<array>", allocator)
	case .JANET_TUPLE:
		return strings.clone("<tuple>", allocator)
	case .JANET_TABLE:
		return strings.clone("<table>", allocator)
	case .JANET_STRUCT:
		return strings.clone("<struct>", allocator)
	case .JANET_FUNCTION:
		return strings.clone("<function>", allocator)
	case .JANET_CFUNCTION:
		return strings.clone("<cfunction>", allocator)
	case .JANET_FIBER:
		return strings.clone("<fiber>", allocator)
	case .JANET_POINTER:
			/* FIXME: Make working.
		strings.write_string(&b, "<pointer 0x")
		strconv.write_uint(&b, uintptr(janet_unwrap_pointer(val)), 16)
		strings.write_byte(&b, '>')
*/
		return strings.to_string(b), nil
	case .JANET_ABSTRACT:
		return strings.clone("<abstract>", allocator)
	case:
		return strings.clone("<unknown>", allocator)
	}
}

panic_janet_fmt :: proc(prefix: string, val: Janet) {
	err_buf: t.FixedText(512)

	str, err := janet_value_to_string(val)
	if err != nil {
		log.errorf("Failed to convert Janet value to string (%v)!", err)
		janet_panic("Faile to diagnose!")
	}

	written := fmt.bprintf(err_buf.data[:], "%s: %s", prefix, str)
	delete(str)
	janet_panic(t.as_cstring(&err_buf))
}

janet_string_length :: proc(str: JanetString) -> i32 {
		head := janet_string_head(str)
		return head.length
}
