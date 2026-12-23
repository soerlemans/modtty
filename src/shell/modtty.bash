#!/usr/bin/env bash


if [[ -z "${_modtty_bash_loaded:-}" ]]; then
	_modtty_bash_loaded=1
	_modtty_in_hook=0
	_modtty_last_cmd=""

	_modtty_urlencode_path() {
		local raw="$1"
		local out="" i ch byte hex
		local old_lc="${LC_ALL:-}"

		# Force C locale so indexing and printf '%02X' operate on raw bytes (UTF-8 safe)
		LC_ALL=C
		for ((i = 0; i < ${#raw}; i++)); do
			ch="${raw:i:1}"
			case "$ch" in
				[a-zA-Z0-9.~_/-])
					out+="$ch"
					;;
				*)
					printf -v hex '%%%02X' "'$ch"
					out+="$hex"
					;;
			esac
		done
		if [[ -n "$old_lc" ]]; then
			export LC_ALL="$old_lc"
		else
			unset LC_ALL
		fi

		printf '%s' "$out"
	}

	_modtty_emit_osc7() {
		local enc_cwd host
		host="${HOSTNAME:-$(hostname 2>/dev/null || printf 'localhost')}"
		enc_cwd="$(_modtty_urlencode_path "$PWD")"
		printf '\e]7;file://%s%s\e\\' "$host" "$enc_cwd"
	}

	_modtty_preexec() {
		# Skip during completion, inside our own hooks, or on PROMPT_COMMAND itself
		[[ -n "${COMP_LINE:-}" || "${_modtty_in_hook}" -eq 1 ]] && return 0
		[[ -n "${PROMPT_COMMAND:-}" && "$BASH_COMMAND" == "$PROMPT_COMMAND" ]] && return 0

		_modtty_in_hook=1
		local raw_cmd="${1:-$BASH_COMMAND}"
		local cmd_first="${raw_cmd%% *}"
		_modtty_last_cmd="$cmd_first"

		# OSC 133 ; C marks command start / output beginning
		printf '\e]133;C\e\\'

		_modtty_in_hook=0
	}

	_modtty_precmd() {
		local exit_code=$?

		# Guard against re-entry when PROMPT_COMMAND runs
		if [[ "${_modtty_in_hook}" -eq 1 ]]; then
			return 0
		fi
		_modtty_in_hook=1

		# OSC 133 ; D;<exit_code> then A (next prompt) + OSC 7 (encoded CWD)
		printf '\e]133;D;%d\e\\\e]133;A\e\\' "$exit_code"
		_modtty_emit_osc7

		_modtty_in_hook=0
	}

	if [[ $- == *i* ]]; then
		trap '_modtty_preexec "$BASH_COMMAND"' DEBUG
		if [[ -z "${PROMPT_COMMAND:-}" ]]; then
			PROMPT_COMMAND="_modtty_precmd"
		elif [[ "$PROMPT_COMMAND" != *"_modtty_precmd"* ]]; then
			PROMPT_COMMAND="_modtty_precmd;${PROMPT_COMMAND#;}"
		fi
	fi
fi