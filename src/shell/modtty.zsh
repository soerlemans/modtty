#!/usr/bin/env zsh

if ((! ${+functions[_modtty_preexec]})); then
	autoload -Uz add-zsh-hook

	function _json_escape {
		local s="$1"
		s="${s//\\/\\\\}"
		s="${s//\"/\\\"}"
		s="${s//$'\n'/\\n}"
		s="${s//$'\r'/\\r}"
		s="${s//$'\t'/\\t}"
		printf '%s' "$s"
	}

	function _modtty_send_json {
		[[ -n "$MODTTY_SOCKET" && -S "$MODTTY_SOCKET" ]] || return 0
		local payload="$1"
		echo "$1"
		printf '%s\n' "$payload" | nc -U -w 0 "$MODTTY_SOCKET" 2>/dev/null || true
	}

	function _modtty_preexec {
		local cmd_esc cwd_esc
		cmd_esc="$(_json_escape "${2%% *}")"
		cwd_esc="$(_json_escape "$PWD")"
		_modtty_send_json "{\"event\":\"preexec\",\"cmd\":\"$cmd_esc\",\"cwd\":\"$cwd_esc\"}"
	}

	function _modtty_precmd {
		local exit_code=$?
		local cmd_esc cwd_esc
		cmd_esc="$(_json_escape "$_modtty_last_cmd")"
		cwd_esc="$(_json_escape "$PWD")"
		_modtty_send_json "{\"event\":\"precmd\",\"code\":$exit_code,\"cmd\":\"$cmd_esc\",\"cwd\":\"$cwd_esc\"}"
	}

	add-zsh-hook preexec _modtty_preexec
	add-zsh-hook precmd _modtty_precmd
fi
