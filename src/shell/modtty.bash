#!/usr/bin/env bash

function _modtty_json_escape {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

function _modtty_send_json {
  [[ -n "${MODTTY_SOCKET:-}" && -S "$MODTTY_SOCKET" ]] || return 0
  printf '%s\n' "$1" | nc -U -w 0 "$MODTTY_SOCKET" 2>/dev/null || true
}

_modtty_in_hook=0

function _modtty_preexec {
  # Skip when interactive prompt is not active or while inside our own hook
  [[ -n "${COMP_LINE:-}" || "${_modtty_in_hook}" -eq 1 ]] && return 0
  # Skip firing on the PROMPT_COMMAND itself
  [[ "$BASH_COMMAND" == "$PROMPT_COMMAND" ]] && return 0

  _modtty_in_hook=1
  local raw_cmd="${1:-$BASH_COMMAND}"
  local cmd_first="${raw_cmd%% *}"
  local cmd_esc cwd_esc
  cmd_esc="$(_modtty_json_escape "$cmd_first")"
  cwd_esc="$(_modtty_json_escape "$PWD")"
  _modtty_send_json "{\"event\":\"preexec\",\"cmd\":\"$cmd_esc\",\"cwd\":\"$cwd_esc\"}"
  _modtty_in_hook=0
}

function _modtty_precmd {
  local exit_code=$?
  _modeline_in_hook=1

  if [[ "$(trap -p DEBUG)" != *"_modeline_preexec"* ]]; then
    _modeline_install_debug_trap
  fi

  local cwd_esc
  cwd_esc="$(_modeline_json_escape "$PWD")"
  _modeline_send_json "{\"event\":\"precmd\",\"code\":$exit_code,\"cwd\":\"$cwd_esc\"}"
  _modeline_in_hook=0
}

function _modtty_install_debug_trap {
  local existing
  existing="$(trap -p DEBUG)"
  # Extract command between outer single quotes if present
  existing="${existing#trap -- \'}"
  existing="${existing%\' DEBUG}"

  if [[ -z "$existing" || "$existing" == *"trap -p DEBUG"* ]]; then
    trap '_modtty_preexec "$BASH_COMMAND"' DEBUG
  elif [[ "$existing" != *"_modtty_preexec"* ]]; then
    trap "_modtty_preexec \"\$BASH_COMMAND\"; ${existing}" DEBUG
  fi
}

if [[ $- == *i* ]] && (( ! ${#trap_set_debug:-0} )); then
  trap '_modtty_preexec "$BASH_COMMAND"' DEBUG
  if [[ -z "${PROMPT_COMMAND:-}" ]]; then
    PROMPT_COMMAND="_modtty_precmd"
  elif [[ "$PROMPT_COMMAND" != *"_modtty_precmd"* ]]; then
    PROMPT_COMMAND="_modtty_precmd;${PROMPT_COMMAND#;}"
  fi
fi
