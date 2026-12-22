#!/usr/bin/env bash


function _modtty_send_osc {
  printf '\e]%d;%s\e\\' "${1:?Requires OSC command!}" "${2:?Require OSC payload!}"
}

_modtty_in_hook=0

function _modtty_preexec {
  # Skip when interactive prompt is not active or while inside our own hook.
  [[ -n "${COMP_LINE:-}" || "${_modtty_in_hook}" -eq 1 ]] && return 0
  # Skip firing on the PROMPT_COMMAND itself.
  [[ "$BASH_COMMAND" == "$PROMPT_COMMAND" ]] && return 0

  _modtty_in_hook=1
  local raw_cmd="${1:-$BASH_COMMAND}"
  local cmd_first="${raw_cmd%% *}"
  
  # TODO: Send cmd_first aswell.
  _modtty_send_osc 7 "${HOSTNAME:-$(hostname)}${PWD}"

  _modtty_in_hook=0
}

function _modtty_precmd {
  local exit_code=$?
  _modeline_in_hook=1

  # if [[ "$(trap -p DEBUG)" != *"_modeline_preexec"* ]]; then
  #   _modeline_install_debug_trap
  # fi

  _modtty_send_osc 7 "${HOSTNAME:-$(hostname)}${PWD}"
}

function _modtty_install_debug_trap {
  local existing
  existing="$(trap -p DEBUG)"
  # Extract command between outer single quotes if present.
  existing="${existing#trap -- \'}"
  existing="${existing%\' DEBUG}"

  if [[ -z "$existing" || "$existing" == *"trap -p DEBUG"* ]]; then
    trap '_modtty_preexec "$BASH_COMMAND"' DEBUG
  elif [[ "$existing" != *"_modtty_preexec"* ]]; then
    trap "_modtty_preexec \"\$BASH_COMMAND\"; ${existing}" DEBUG
  fi
}

if [[ $- == *i* ]]; then
  trap '_modtty_preexec "$BASH_COMMAND"' DEBUG
  if [[ -z "${PROMPT_COMMAND:-}" ]]; then
    PROMPT_COMMAND="_modtty_precmd"
  elif [[ "$PROMPT_COMMAND" != *"_modtty_precmd"* ]]; then
    PROMPT_COMMAND="_modtty_precmd;${PROMPT_COMMAND#;}"
  fi
fi
