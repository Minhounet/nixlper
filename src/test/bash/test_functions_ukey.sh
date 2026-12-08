#!/usr/bin/env bash
########################################################################################################################
# FILE: test_functions_ukey.sh
# DESCRIPTION: Unit tests for the custom key bindings feature (functions_ukey.sh).
#
# Pure bash, no framework. Collision logic is tested against a mocked list of live bindings; the real readline parsing
# (bind -p / -s / -X) is exercised too, in emacs mode, without a terminal.
# Run locally with:  bash src/test/bash/test_functions_ukey.sh
########################################################################################################################
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"

TMPDIR_TEST="$(mktemp -d)"
trap 'rm -rf "${TMPDIR_TEST}"' EXIT
export NIXLPER_INSTALL_DIR="${REPO_ROOT}"
export NIXLPER_UKEYS_FILE="${TMPDIR_TEST}/userkeys"
set -o emacs

# shellcheck source=/dev/null
source "${REPO_ROOT}/src/main/bash/functions_logging.sh"
source "${REPO_ROOT}/src/main/bash/functions_command_palette.sh"
source "${REPO_ROOT}/src/main/bash/functions_ukey.sh"

PASS=0
FAIL=0

_expect_eq() {
  local -r name="$1" got="$2" want="$3"
  if [[ "${got}" == "${want}" ]]; then
    echo "  ✅ ${name}"
    PASS=$((PASS + 1))
  else
    echo "  ❌ ${name}: got '${got}', want '${want}'"
    FAIL=$((FAIL + 1))
  fi
}

_expect_contains() {
  local -r name="$1" got="$2" want="$3"
  if [[ "${got}" == *"${want}"* ]]; then
    echo "  ✅ ${name}"
    PASS=$((PASS + 1))
  else
    echo "  ❌ ${name}: '${got}' does not contain '${want}'"
    FAIL=$((FAIL + 1))
  fi
}

# Run a command in the current shell (a $(...) subshell would drop its bind calls); output in $out, status in $rc.
_run() {
  "$@" > "${TMPDIR_TEST}/out" 2>&1
  rc=$?
  out="$(< "${TMPDIR_TEST}/out")"
}

_expect_rc() {
  local -r name="$1" got="$2" want="$3"
  _expect_eq "${name} (exit code)" "${got}" "${want}"
}

# Mocked readline state: nixlper-like bindings plus a readline default and a bare prefix binding.
_mock_live() {
  _i_ukey_live_seqs() {
    printf '%s\n' '\C-x\C-d' '\C-x\C-e' '\C-x\C-g' '\C-p' '\C-p\C-l' '\C-q'
  }
}

_reset() {
  rm -f "${NIXLPER_UKEYS_FILE}"
  _mock_live
}

echo "== chord and sequence helpers"
_i_ukey_valid_chord "F1"; _expect_rc "F1 is a chord" "$?" "0"
_i_ukey_valid_chord "f9"; _expect_rc "f9 is a chord" "$?" "0"
_i_ukey_valid_chord "FF"; _expect_rc "FF is not a chord" "$?" "1"
_i_ukey_valid_chord "F10"; _expect_rc "F10 is not a chord" "$?" "1"
_i_ukey_valid_chord "1F"; _expect_rc "1F is not a chord" "$?" "1"
_i_ukey_valid_chord ""; _expect_rc "empty is not a chord" "$?" "1"
_expect_eq "F1 sequence" "$(_i_ukey_seq F1)" '\C-x\C-f1'
_expect_eq "lower-case chord sequence" "$(_i_ukey_seq m7)" '\C-x\C-m7'
_expect_eq "label of a custom sequence" "$(_i_ukey_label '\C-x\C-f1')" 'CTRL+X+F+1'
_expect_eq "label of a macro-style sequence" "$(_i_ukey_label '\C-p\C-l')" 'CTRL+P+L'
_expect_eq "label with escape" "$(_i_ukey_label '\eb')" 'ESC+b'

echo "== collision detection (mocked live bindings)"
_reset; _i_ukey_refresh_live
out="$(_i_ukey_conflict '\C-x\C-f1')"; _expect_rc "F1 is free" "$?" "1"
out="$(_i_ukey_conflict '\C-x\C-d1')"; rc=$?
_expect_rc "D1 conflicts: CTRL+X+D is bound and would fire first" "${rc}" "0"
_expect_eq "D1 conflict names the prefix" "${out}" '\C-x\C-d'
out="$(_i_ukey_conflict '\C-q')"; _expect_rc "an exact match conflicts" "$?" "0"
_i_ukey_live_seqs() { printf '%s\n' '\C-x\C-f1x'; }
_i_ukey_refresh_live
out="$(_i_ukey_conflict '\C-x\C-f1')"; _expect_rc "binding that would shadow a longer sequence conflicts" "$?" "0"

echo "== ukey add"
_reset
_run _ukey_add F1 'echo hello' 'say hello'; _expect_rc "add F1" "${rc}" "0"
_expect_contains "add confirms" "${out}" "Bound F1"
_expect_eq "file line" "$(cat "${NIXLPER_UKEYS_FILE}")" 'F1|say hello|echo hello'
_expect_contains "binding is live in readline" "$(bind -s)" '"\C-x\C-f1": "echo hello\C-m"'

out="$(_ukey_add f2 'ls | wc -l' 'count | files' 2>&1)"; _expect_rc "add with pipes in command and description" "$?" "0"
_expect_eq "pipe in description is replaced, command kept" "$(grep '^F2|' "${NIXLPER_UKEYS_FILE}")" 'F2|count / files|ls | wc -l'

_run _ukey_add H3 'echo "quoted" \n'; _expect_rc "add with quotes and backslash" "${rc}" "0"
_expect_contains "quotes and backslash survive readline" "$(bind -s)" '"\C-x\C-h3": "echo \"quoted\" \\n\C-m"'

echo "== ukey add refuses what is taken"
_reset
out="$(_ukey_add D1 'echo x' 2>&1)"; rc=$?
_expect_rc "D1 under bound CTRL+X+D is refused" "${rc}" "1"
_expect_contains "refusal explains" "${out}" "D1 is taken"
_expect_eq "nothing written" "$([[ -f "${NIXLPER_UKEYS_FILE}" ]] && echo yes || echo no)" "no"
_ukey_add F1 'echo one' > /dev/null 2>&1
_i_ukey_live_seqs() { printf '%s\n' '\C-x\C-d' '\C-x\C-e' '\C-x\C-f1'; }
out="$(_ukey_add F1 'echo two' 2>&1)"; rc=$?
_expect_rc "same chord twice is refused" "${rc}" "1"
_expect_contains "owner is the custom binding" "${out}" "your custom binding F1"
_expect_eq "file still has one F1" "$(grep -c '^F1|' "${NIXLPER_UKEYS_FILE}")" "1"
out="$(_ukey_add E1 'echo e' 2>&1)"; rc=$?
_expect_rc "E1 under CTRL+X+E (nixlper annotation) is refused" "${rc}" "1"
_expect_contains "owner is nixlper" "${out}" "nixlper ("

echo "== ukey add input validation"
_reset
out="$(_ukey_add 2>&1)"; _expect_rc "no args" "$?" "1"
out="$(_ukey_add F1 2>&1)"; _expect_rc "no command" "$?" "1"
out="$(_ukey_add FF 'echo x' 2>&1)"; _expect_rc "bad chord" "$?" "1"
_expect_contains "bad chord message" "${out}" "not a chord"
out="$(_ukey_add F1 '' 2>&1)"; _expect_rc "empty command" "$?" "1"
out="$(_ukey_add F1 $'a\nb' 2>&1)"; _expect_rc "multi-line command" "$?" "1"
_expect_eq "no file after invalid input" "$([[ -f "${NIXLPER_UKEYS_FILE}" ]] && echo yes || echo no)" "no"

echo "== ukey rm"
_reset
_ukey_add F1 'echo one' > /dev/null 2>&1
_ukey_add F2 'echo two' > /dev/null 2>&1
_run _ukey_rm f1; _expect_rc "rm F1" "${rc}" "0"
_expect_eq "only F2 left" "$(cat "${NIXLPER_UKEYS_FILE}")" 'F2||echo two'
_expect_eq "F1 unbound in readline" "$(bind -s | grep -c 'C-x\\C-f1')" "0"
_expect_eq "F2 still bound" "$(bind -s | grep -c 'C-x\\C-f2')" "1"
out="$(_ukey_rm F1 2>&1)"; _expect_rc "rm unknown chord" "$?" "1"
out="$(_ukey_rm 2>&1)"; _expect_rc "rm without chord" "$?" "1"
out="$(_ukey_rm F12 2>&1)"; _expect_rc "rm invalid chord" "$?" "1"
rm -f "${NIXLPER_UKEYS_FILE}"
out="$(_ukey_rm F1 2>&1)"; _expect_rc "rm with no file" "$?" "1"

echo "== loading at login"
_reset
printf '# comment\n\nF1|one|echo one\nbad|x|y\nD2|taken|echo d\nF3||echo three\n' > "${NIXLPER_UKEYS_FILE}"
_run _i_ukey_load
_expect_contains "colliding entry is reported" "${out}" "D2 skipped"
_expect_eq "F1 bound" "$(bind -s | grep -c 'C-x\\C-f1')" "1"
_expect_eq "F3 bound (empty description)" "$(bind -s | grep -c 'C-x\\C-f3')" "1"
_expect_eq "D2 not bound" "$(bind -s | grep -c 'C-x\\C-d2')" "0"
printf 'F1|one|echo one\nF3||echo three\n' > "${NIXLPER_UKEYS_FILE}"
_run _i_ukey_load
_run _i_ukey_load
_expect_eq "loading twice reports no collision with itself" "${out}" ""
_expect_eq "missing file is fine" "$(NIXLPER_UKEYS_FILE=/nonexistent/x _i_ukey_load 2>&1; echo rc=$?)" "rc=0"

echo "== ukey list"
_reset
_ukey_add F1 'echo one' 'first' > /dev/null 2>&1
_i_ukey_live_seqs() { printf '%s\n' '\C-x\C-d' '\C-x\C-f1' '\C-x\C-u' '\C-y'; }
out="$(_ukey_list 2>&1)"
_expect_contains "header" "${out}" "SOURCE"
_expect_contains "nixlper row from an annotation" "${out}" "nixlper"
_expect_contains "custom row with description and command" "${out}" "[F1] first — echo one"
_expect_contains "custom row keys" "${out}" "CTRL+X+F+1"
_expect_eq "one row for the custom chord" "$(grep -c 'CTRL+X+F+1' <<< "${out}")" "1"
_expect_eq "annotated chord is not repeated as 'other'" "$(grep -c '^other .*CTRL+X+D ' <<< "${out}")" "0"
_expect_eq "non CTRL+X live bindings are left out" "$(grep -c 'CTRL+Y' <<< "${out}")" "0"
_i_ukey_live_seqs() { printf '%s\n' '\C-x\C-i' '\C-x\C-f1'; }
out="$(_ukey_list 2>&1)"
_expect_contains "unknown live CTRL+X binding shows as other" "${out}" "other    CTRL+X+I"

echo "== ukey free"
_reset
_i_ukey_live_seqs() { printf '%s\n' '\C-x\C-d' '\C-x\C-f1'; }
out="$(_ukey_free 2>&1)"
_expect_eq "D has no free digit" "$(grep -c '^D:' <<< "${out}")" "0"
_expect_eq "F has every digit but 1" "$(grep '^F:' <<< "${out}")" "F: 0 2 3 4 5 6 7 8 9"
_expect_eq "an untouched letter has all digits" "$(grep '^A:' <<< "${out}")" "A: 0 1 2 3 4 5 6 7 8 9"
_expect_eq "I, M and H (Tab, Enter, Backspace) are never suggested" "$(grep -c '^[IMH]:' <<< "${out}")" "0"
_expect_eq "J is still suggested" "$(grep -c '^J:' <<< "${out}")" "1"
out="$(_ukey_add M1 'echo m' 2>&1)"; _expect_eq "add still accepts M1 when asked explicitly" "$?" "0"
_i_ukey_live_seqs() { printf '%s\n' '\C-x'; }
_expect_eq "everything blocked when CTRL+X itself is bound" "$(_ukey_free 2>&1)" "No chord is free."

echo "== dispatcher"
_reset
out="$(_ukey 2>&1)"; _expect_contains "no args shows usage" "${out}" "Usage: ukey"
out="$(_ukey help 2>&1)"; _expect_contains "help shows usage" "${out}" "ukey add CHORD"
out="$(_ukey bogus 2>&1)"; rc=$?
_expect_rc "unknown subcommand" "${rc}" "1"
_expect_contains "unknown subcommand message" "${out}" "unknown command 'bogus'"
out="$(_ukey add F1 'echo hi' 2>&1)"; _expect_contains "add through the dispatcher" "${out}" "Bound F1"

echo "== real readline state (no mock)"
unset -f _i_ukey_live_seqs
source "${REPO_ROOT}/src/main/bash/functions_ukey.sh"
bind '"\C-x\C-m9": "echo real\15"'
_i_ukey_refresh_live
printf '%s\n' "${_UKEY_LIVE[@]}" | grep -qxF '\C-x\C-m9'; _expect_rc "bind -s binding is read back" "$?" "0"
printf '%s\n' "${_UKEY_LIVE[@]}" | grep -qxF '\C-x\C-u'; _expect_rc "readline default (undo) is read back" "$?" "0"
out="$(_ukey_add U1 'echo x' 2>&1)"; _expect_rc "chord under a real readline default is refused" "$?" "1"
_expect_contains "owner is reported" "${out}" "U1 is taken"
bind -r '\C-x\C-m9'
out="$(_ukey_add Q1 'echo x' 2>&1)"; _expect_rc "a really free chord is accepted" "$?" "0"

echo
echo "Passed: ${PASS}  Failed: ${FAIL}"
[[ ${FAIL} -eq 0 ]]
