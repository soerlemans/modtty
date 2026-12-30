package shell

import "core:strings"

ShellProperties :: struct {
	cwd:       string, // Current working directory for active shell.
	cmd:       string, // Last command of the active shell.
	exit_code: i32, // Last command exit code.
}

shell_properties_init :: proc() -> ^ShellProperties {
	props := new(ShellProperties)

	props.cwd = strings.clone("")
	props.cmd = strings.clone("")

	return props
}

shell_properties_destroy :: proc(props: ^ShellProperties) {
	delete(props.cwd)
	delete(props.cmd)

	free(props)
}

update_cwd :: proc(props: ^ShellProperties, cwd: string) {
	if len(cwd) == 0 {
		return
	}

	delete(props.cwd)
	props.cwd = strings.clone(cwd)
}

update_cmd :: proc(props: ^ShellProperties, cmd: string) {
	if len(cmd) == 0 {
		return
	}

	delete(props.cmd)
	props.cmd = strings.clone(cmd)
}

update_exit_code :: proc(props: ^ShellProperties, code: i32) {
	props.exit_code = code
}
