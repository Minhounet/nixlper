#!/usr/bin/env bash
########################################################################################################################
# FILE: functions_ukey.sh
# DESCRIPTION: Custom key bindings (ukey) — CTRL+X, CTRL+<letter>, release, then a digit. A chord is only accepted when
#              nothing is already bound on it, whether by nixlper, readline, ~/.inputrc or an earlier custom binding.
########################################################################################################################

# Readline sequences currently bound (functions, macros and shell commands), refreshed by _i_ukey_refresh_live.
_UKEY_LIVE=()

#-----------------------------------------------------------------------------------------------------------------------
# _i_ukey_file: resolve the custom bindings file (one "CHORD|description|command" line per binding)
#-----------------------------------------------------------------------------------------------------------------------
function _i_ukey_file() {
  echo "${NIXLPER_UKEYS_FILE:-${HOME}/.config/nixlper/userkeys}"
}

#-----------------------------------------------------------------------------------------------------------------------
# _i_ukey_valid_chord: a chord is one letter followed by one digit, e.g. F1
#-----------------------------------------------------------------------------------------------------------------------
function _i_ukey_valid_chord() {
  [[ "$1" =~ ^[A-Za-z][0-9]$ ]]
}

#-----------------------------------------------------------------------------------------------------------------------
# _i_ukey_seq: readline key sequence of a chord (F1 -> \C-x\C-f1)
#-----------------------------------------------------------------------------------------------------------------------
function _i_ukey_seq() {
  local -r chord="${1,,}"
  printf '\\C-x\\C-%s%s' "${chord:0:1}" "${chord:1:1}"
}

#-----------------------------------------------------------------------------------------------------------------------
# _i_ukey_live_seqs: print the key sequence of every live readline binding, one per line.
# Overridden by the unit tests; bind -p lists unbound functions as comments, which the sed drops.
#-----------------------------------------------------------------------------------------------------------------------
function _i_ukey_live_seqs() {
  { bind -p; bind -s; bind -X; } 2>/dev/null | sed -n 's/^"\(\([^"\\]\|\\.\)*\)":.*/\1/p'
}

function _i_ukey_refresh_live() {
  mapfile -t _UKEY_LIVE < <(_i_ukey_live_seqs)
}

#-----------------------------------------------------------------------------------------------------------------------
# _i_ukey_conflict: print the live sequence that prevents binding SEQ and return 0; return 1 when SEQ is free.
# A binding on SEQ itself, on a prefix of it (it would fire first) or on an extension of it (SEQ would shadow it)
# all count.
#-----------------------------------------------------------------------------------------------------------------------
function _i_ukey_conflict() {
  local -r seq="$1"
  local live
  for live in "${_UKEY_LIVE[@]}"; do
    if [[ "${live}" == "${seq}" || "${seq}" == "${live}"* || "${live}" == "${seq}"* ]]; then
      echo "${live}"
      return 0
    fi
  done
  return 1
}

#-----------------------------------------------------------------------------------------------------------------------
# _i_ukey_label: readline sequence -> display form (\C-x\C-f1 -> CTRL+X+F+1)
#-----------------------------------------------------------------------------------------------------------------------
function _i_ukey_label() {
  local seq="$1"
  local -a parts=()
  while [[ -n "${seq}" ]]; do
    if [[ "${seq}" =~ ^\\C-(.) ]]; then
      if [[ ${#parts[@]} -eq 0 ]]; then parts+=("CTRL+${BASH_REMATCH[1]^^}"); else parts+=("${BASH_REMATCH[1]^^}"); fi
      seq="${seq:4}"
    elif [[ "${seq}" =~ ^\\M-(.) ]]; then
      parts+=("ALT+${BASH_REMATCH[1]^^}")
      seq="${seq:4}"
    elif [[ "${seq}" == '\e'* ]]; then
      parts+=("ESC")
      seq="${seq:2}"
    elif [[ "${seq}" =~ ^\\(.) ]]; then
      parts+=("\\${BASH_REMATCH[1]}")
      seq="${seq:2}"
    else
      parts+=("${seq:0:1}")
      seq="${seq:1}"
    fi
  done
  local IFS='+'
  echo "${parts[*]}"
}

#-----------------------------------------------------------------------------------------------------------------------
# Canonical forms used to match a palette annotation (CTRL+X+D) against a readline sequence (\C-x\C-d): the CTRL
# markers are dropped, so the two only need to agree on the keys pressed.
#-----------------------------------------------------------------------------------------------------------------------
function _i_ukey_canon_seq() {
  local -r seq="${1//\\C-/}"
  echo "${seq,,}"
}

function _i_ukey_canon_annotation() {
  local key="${1//CTRL+/}"
  key="${key//+/}"
  key="${key// /}"
  echo "${key,,}"
}

#-----------------------------------------------------------------------------------------------------------------------
# _i_ukey_owner: who is bound on the live sequence $1 (custom chord, nixlper command, or something else)
#-----------------------------------------------------------------------------------------------------------------------
function _i_ukey_owner() {
  local -r live="$1"
  local chord desc cmd name key rest
  local -r ukeys_file="$(_i_ukey_file)"
  if [[ -f "${ukeys_file}" ]]; then
    while IFS='|' read -r chord desc cmd; do
      _i_ukey_valid_chord "${chord}" || continue
      if [[ "$(_i_ukey_seq "${chord}")" == "${live}" ]]; then
        echo "your custom binding ${chord^^}"
        return
      fi
    done < "${ukeys_file}"
  fi
  if declare -F _build_command_registry > /dev/null; then
    local -r canon="$(_i_ukey_canon_seq "${live}")"
    while IFS='|' read -r name desc rest key rest; do
      [[ -z "${key}" || "${name}" == \#* ]] && continue
      if [[ "$(_i_ukey_canon_annotation "${key}")" == "${canon}" ]]; then
        echo "nixlper (${key}: ${desc})"
        return
      fi
    done < <(_build_command_registry)
  fi
  echo "readline or another tool"
}

#-----------------------------------------------------------------------------------------------------------------------
# _i_ukey_bind: bind a chord so that pressing it inserts the command and runs it
# (a bind -x binding cannot run read/fzf, see INTERNALS.md)
#-----------------------------------------------------------------------------------------------------------------------
function _i_ukey_bind() {
  local -r seq="$(_i_ukey_seq "$1")"
  local escaped="${2//\\/\\\\}"
  escaped="${escaped//\"/\\\"}"
  bind "\"${seq}\": \"${escaped}\\15\""
}

#-----------------------------------------------------------------------------------------------------------------------
# _i_ukey_load: bind every entry of the custom file at login, skipping (and reporting) any that now collides
#-----------------------------------------------------------------------------------------------------------------------
function _i_ukey_load() {
  local -r ukeys_file="$(_i_ukey_file)"
  [[ -f "${ukeys_file}" ]] || return 0
  local chord desc cmd seq conflict

  # Drop our own bindings first so that re-sourcing nixlper in the same shell is not read as a collision.
  while IFS='|' read -r chord desc cmd; do
    _i_ukey_valid_chord "${chord}" && bind -r "$(_i_ukey_seq "${chord}")" 2>/dev/null
  done < "${ukeys_file}"

  _i_ukey_refresh_live
  while IFS='|' read -r chord desc cmd; do
    _i_ukey_valid_chord "${chord}" && [[ -n "${cmd}" ]] || continue
    seq="$(_i_ukey_seq "${chord}")"
    if conflict="$(_i_ukey_conflict "${seq}")"; then
      _i_log_as_error "ukey: ${chord^^} skipped, $(_i_ukey_label "${conflict}") is already bound"
      continue
    fi
    _i_ukey_bind "${chord}" "${cmd}"
    _UKEY_LIVE+=("${seq}")
  done < "${ukeys_file}"
}

function _ukey_usage() {
  cat << 'EOF'
Usage: ukey <command>
  ukey add CHORD 'COMMAND' [DESCRIPTION]   bind CTRL+X, CTRL+<letter>, then <digit>   (CHORD = letter + digit, e.g. F1)
  ukey rm CHORD                            remove a custom binding
  ukey list                                table of nixlper, custom and other CTRL+X bindings
  ukey free                                chords that are still free
A chord is refused if anything is already bound on it. Press CTRL+X CTRL+F, release, then 1 for chord F1.
EOF
}

function _ukey_add() {
  if [[ $# -lt 2 ]]; then
    _i_log_as_error "ukey add: Usage: ukey add CHORD 'COMMAND' [DESCRIPTION]"
    return 1
  fi
  local chord="$1" cmd="$2"
  shift 2
  local desc="$*"
  if ! _i_ukey_valid_chord "${chord}"; then
    _i_log_as_error "ukey add: '${chord}' is not a chord: use one letter then one digit, e.g. F1"
    return 1
  fi
  chord="${chord^^}"
  if [[ -z "${cmd}" || "${cmd}" == *$'\n'* ]]; then
    _i_log_as_error "ukey add: the command must be a single non-empty line"
    return 1
  fi
  desc="${desc//|/\/}"
  desc="${desc//$'\n'/ }"

  local conflict
  _i_ukey_refresh_live
  if conflict="$(_i_ukey_conflict "$(_i_ukey_seq "${chord}")")"; then
    _i_log_as_error "ukey add: ${chord} is taken: $(_i_ukey_label "${conflict}") is bound to $(_i_ukey_owner "${conflict}")"
    return 1
  fi

  local -r ukeys_file="$(_i_ukey_file)"
  mkdir -p "$(dirname "${ukeys_file}")" || return 1
  printf '%s|%s|%s\n' "${chord}" "${desc}" "${cmd}" >> "${ukeys_file}" || return 1
  _i_ukey_bind "${chord}" "${cmd}" || return 1
  _i_log_as_info "Bound ${chord}: CTRL+X, CTRL+${chord:0:1}, release, then ${chord:1:1}"
}

function _ukey_rm() {
  if [[ $# -ne 1 ]] || ! _i_ukey_valid_chord "$1"; then
    _i_log_as_error "ukey rm: Usage: ukey rm CHORD (e.g. ukey rm F1)"
    return 1
  fi
  local -r chord="${1^^}"
  local -r ukeys_file="$(_i_ukey_file)"
  if [[ ! -f "${ukeys_file}" ]] || ! grep -q "^${chord}|" "${ukeys_file}"; then
    _i_log_as_error "ukey rm: no custom binding ${chord}"
    return 1
  fi
  local tmp
  tmp="$(mktemp "${ukeys_file}.XXXXXX")" || return 1
  grep -v "^${chord}|" "${ukeys_file}" > "${tmp}" || true
  mv -f "${tmp}" "${ukeys_file}" || return 1
  bind -r "$(_i_ukey_seq "${chord}")" 2>/dev/null
  _i_log_as_info "Removed ${chord}"
}

function _ukey_list() {
  _i_ukey_refresh_live
  local -A seen=()
  local -a rows=()
  local name desc rest key chord cmd canon live
  local -r ukeys_file="$(_i_ukey_file)"

  if declare -F _build_command_registry > /dev/null; then
    while IFS='|' read -r name desc rest key rest; do
      [[ -z "${key}" || "${name}" == \#* ]] && continue
      seen["$(_i_ukey_canon_annotation "${key}")"]=1
      rows+=("nixlper|${key}|${desc}")
    done < <(_build_command_registry | sort -t'|' -k4,4)
  fi

  if [[ -f "${ukeys_file}" ]]; then
    while IFS='|' read -r chord desc cmd; do
      _i_ukey_valid_chord "${chord}" || continue
      seen["$(_i_ukey_canon_seq "$(_i_ukey_seq "${chord}")")"]=1
      rows+=("custom|$(_i_ukey_label "$(_i_ukey_seq "${chord}")")|[${chord^^}] ${desc:+${desc} — }${cmd}")
    done < "${ukeys_file}"
  fi

  for live in "${_UKEY_LIVE[@]}"; do
    [[ "${live}" == '\C-x'* ]] || continue
    canon="$(_i_ukey_canon_seq "${live}")"
    [[ -n "${seen[${canon}]:-}" ]] && continue
    seen["${canon}"]=1
    rows+=("other|$(_i_ukey_label "${live}")|bound outside nixlper (readline default or ~/.inputrc)")
  done

  local row
  printf '%-8s %-18s %s\n' "SOURCE" "KEYS" "WHAT"
  for row in "${rows[@]}"; do
    IFS='|' read -r name key desc <<< "${row}"
    printf '%-8s %-18s %s\n' "${name}" "${key}" "${desc}"
  done
}

function _ukey_free() {
  _i_ukey_refresh_live
  local letter digit free any=0
  for letter in {a..z}; do
    # CTRL+I, CTRL+M and CTRL+H are Tab, Enter and Backspace: a stray CTRL+X then one of them would wait for a digit.
    [[ "${letter}" == [imh] ]] && continue
    free=""
    for digit in {0..9}; do
      _i_ukey_conflict "$(_i_ukey_seq "${letter}${digit}")" > /dev/null || free+=" ${digit}"
    done
    [[ -z "${free}" ]] && continue
    any=1
    printf '%s:%s\n' "${letter^^}" "${free}"
  done
  if [[ ${any} -eq 0 ]]; then
    echo "No chord is free."
  else
    echo "(letter + digit: ukey add F1 'command' binds CTRL+X, CTRL+F, then 1)"
  fi
}

# @cmd-palette
# @description: Bind your own command to CTRL+X, CTRL+<letter>, then a digit (never over an existing binding)
# @category: Custom Keys
# @alias: ukey
# @args: add CHORD COMMAND, rm CHORD, list or free
function _ukey() {
  local -r sub="${1:-}"
  [[ $# -gt 0 ]] && shift
  case "${sub}" in
    add) _ukey_add "$@" ;;
    rm) _ukey_rm "$@" ;;
    list) _ukey_list ;;
    free) _ukey_free ;;
    -h | --help | help | "") _ukey_usage ;;
    *)
      _i_log_as_error "ukey: unknown command '${sub}'"
      _ukey_usage
      return 1
      ;;
  esac
}

alias ukey='_ukey'
