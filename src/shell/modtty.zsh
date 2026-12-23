#!/usr/bin/env zsh


if ((! ${+functions[_modtty_preexec]})); then
	autoload -Uz add-zsh-hook

	typeset -g _modtty_last_cmd=""

	function _modtty_urlencode_path {
		local raw="$1"
		local out="" i byte hex
		local -a bytes

		# Split into UTF-8 bytes so non-ASCII paths encode cleanly as %XX
		bytes=("${(@s::)raw}")
		for b in "${bytes[@]}"; do
			case "$b" in
				[a-zA-Z0-9.~_/-])
					out+="$b"
					;;
				*)
					printf -v hex '%%%02X' "'$b"
					out+="$hex"
					;;
			esac
		done
		printf '%s' "$out"
	}

	function _modtty_emit_osc7 {
		local enc_cwd host
		host="${HOST:-${(%):-%m}}"
		enc_cwd="$(_modtty_urlencode_path "$PWD")"
		# OSC 7: file://<host><encoded-path> ST
		printf '\e]7;file://%s%s\e\\' "$host" "$enc_cwd"
	}

	function _modtty_preexec {
		local cmd_name="${2%% *}"
		_modtty_last_cmd="$cmd_name"

		# OSC 133 ; C marks command execution/output start.
		printf '\e]133;C\e\\'
	}

	function _modtty_precmd {
		local exit_code=$?

		# OSC 133 ; D;<exit_code> marks previous command completion, then A starts next prompt.
		printf '\e]133;D;%d\e\\\e]133;A\e\\' "$exit_code"
		_modtty_emit_osc7
	}

	add-zsh-hook preexec _modtty_preexec
	add-zsh-hook precmd _modtty_precmd
fi