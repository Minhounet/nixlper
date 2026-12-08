#!/usr/bin/env bash
########################################################################################################################
#                                           FILE: nixlper.sh                                                           #
#                                           DESCRIPTION: the bash helper in an linux environment                       #
########################################################################################################################

# nixlper requires bash; silently skip when sourced by a POSIX sh (dash, ksh, etc.) at login
[ -z "$BASH_VERSION" ] && return 0

#***********************************************************************************************************************
# INITIALIZATION
#***********************************************************************************************************************
#-----------------------------------------------------------------------------------------------------------------------
# General initialization
#-----------------------------------------------------------------------------------------------------------------------
function _i_init() {
  _i_load_broadcast_message
  if [[ "${NIXLPER_DISABLE_WELCOME_MESSAGE:-false}" != "true" ]]; then
    _i_check_tools
  fi
  _i_create_bookmarks_file_if_not_existing
  _i_create_snapshot_folder
  _i_load_bookmarks
  _i_recent_dirs_init
  _i_load_bindings
  _i_load_custom_libraries
  _i_load_tips
  _i_check_for_updates
}

function _i_test_prerequisites() {
  if [[ -z "${NIXLPER_INSTALL_DIR:-}" ]]; then
    _i_log_as_error "NIXLPER_INSTALL_DIR is not defined, please run \"install\" command"
    return 1
  fi
  if [[ -z "${NIXLPER_BOOKMARKS_FILE:-}" ]]; then
    _i_log_as_error "NIXLPER_BOOKMARKS_FILE is not defined, please run \"install\" command"
    return 1
  fi
}

# Custom scripts can be put in custom folder if specific things are needed
function _i_load_custom_libraries() {
  local -r custom_dir="${NIXLPER_CUSTOM_DIR:-${NIXLPER_INSTALL_DIR}/custom}"
  if [[ -d "${custom_dir}" ]] ; then
    local -r nb_of_scripts=$(find "${custom_dir}" -type f | wc -l)
    if [[ ${nb_of_scripts} -gt 0 ]]; then
      if [[ "${NIXLPER_DISABLE_WELCOME_MESSAGE:-false}" != "true" ]]; then
        echo "Custom scripts detect under ${custom_dir}:"
      fi
      for i in "${custom_dir}"/* ; do
        if [[ "${NIXLPER_DISABLE_WELCOME_MESSAGE:-false}" != "true" ]]; then
          echo "Load $i"
        fi
        # shellcheck source=/dev/null
        # shellcheck disable=SC2086
        # (putting " " does not expand correctly for my purpose)
        source $i
    done
    fi
  else
    if [[ "${NIXLPER_DISABLE_WELCOME_MESSAGE:-false}" != "true" ]]; then
      echo "custom directory does not exist, create it. All scripts put in this folder will be sourced during next login"
    fi
    mkdir -p "${custom_dir}"
    local -r script_template_path="${custom_dir}/script_template.sh"
    touch "${script_template_path}"
    echo "alias iversion=\"cat ${NIXLPER_INSTALL_DIR}/version\"" > "${script_template_path}"
  fi
}

function _i_create_snapshot_folder() {
  local -r snapshot_dir="${NIXLPER_SNAPSHOT_DIR:-${NIXLPER_INSTALL_DIR}/snapshots}"
  if [[ ! -d "${snapshot_dir}" ]] ; then
    echo "Snapshots directory does not exist, create it"
    mkdir -p "${snapshot_dir}"
  fi
}
#-----------------------------------------------------------------------------------------------------------------------

#-----------------------------------------------------------------------------------------------------------------------
# Bookmarks initialization
#-----------------------------------------------------------------------------------------------------------------------
function _i_create_bookmarks_file_if_not_existing() {
  if [[ ! -f $NIXLPER_BOOKMARKS_FILE ]]; then
    echo "Bookmarks file does not exist, create ${NIXLPER_BOOKMARKS_FILE}"
    mkdir -p "$(dirname "${NIXLPER_BOOKMARKS_FILE}")"
    touch "${NIXLPER_BOOKMARKS_FILE}"
    chmod 777 "${NIXLPER_BOOKMARKS_FILE}"
  fi
}
function _i_load_bookmarks() {
  # shellcheck disable=SC1090
  source "${NIXLPER_BOOKMARKS_FILE}"
}
#-----------------------------------------------------------------------------------------------------------------------
#***********************************************************************************************************************

#***********************************************************************************************************************
# INSTALL/UPDATE/UNINSTALL
#***********************************************************************************************************************
function _i_install() {
  echo "---------------------------------------------------------------------------------------------------------------"
  echo "Install Nixlper"
  touch ~/.bashrc
  if grep "nixlper.sh" ~/.bashrc; then
    echo ".bashrc has already a reference nixlper, action is skipped"
    echo "-> SKIPPED (Install Nixlper)"
  else
    echo "Backup existing .bashrc"
    cp ~/.bashrc ~/.bashrc.ori
    _i_set_bashrc_config
    echo "Please execute one the following commands to finalize the installation:
    - source ~/.bashrc
    - logout then login again"
    echo "-> DONE (Install Nixlper)"
  fi
  echo "---------------------------------------------------------------------------------------------------------------"
}

function _i_update() {
  echo "---------------------------------------------------------------------------------------------------------------"
  echo "Update Nixlper configuration"
  # Before wiping the bashrc block, preserve any NIXLPER_ settings that haven't been
  # migrated to ~/.config/nixlper/nixlper.conf yet.
  local user_conf="${HOME}/.config/nixlper/nixlper.conf"
  if grep -q "^export NIXLPER_" "${HOME}/.bashrc" 2>/dev/null && [[ ! -f "$user_conf" ]]; then
    echo "  Preserving existing nixlper settings to ${user_conf}"
    mkdir -p "${HOME}/.config/nixlper"
    {
      printf "# nixlper user configuration — preserved during update on %s\n" "$(date)"
      printf "# Edit interactively: nconf\n\n"
      grep "^export NIXLPER_" "${HOME}/.bashrc"
    } > "$user_conf"
  fi
  _i_delete_bashrc_config
  _i_set_bashrc_config
  echo "-> DONE (Update Nixlper configuration)"
  echo "---------------------------------------------------------------------------------------------------------------"
}

function _i_uninstall() {
  echo "---------------------------------------------------------------------------------------------------------------"
  echo "Uninstall Nixlper"
  local -r install_dir="${NIXLPER_INSTALL_DIR}"
  echo "Delete ${NIXLPER_BOOKMARKS_FILE} file"
  rm -rf "${NIXLPER_BOOKMARKS_FILE}"
  _i_delete_bashrc_config
  echo "Delete environment variables"
  unset NIXLPER_INSTALL_DIR
  unset NIXLPER_BOOKMARKS_FILE
  echo "To permanently remove Nixlper, please remove all items from ${install_dir} with command below:
  rm -rf ${install_dir}"
  echo "-> DONE (Uninstall Nixlper)"
  echo "---------------------------------------------------------------------------------------------------------------"
}

function _i_install_system() {
  echo "---------------------------------------------------------------------------------------------------------------"
  echo "Install Nixlper system-wide"
  if [[ ${EUID} -ne 0 ]]; then
    _i_log_as_error "System install requires root. Run: sudo ./install.sh --system"
    return 1
  fi

  local install_dir
  if [[ -z "${NIXLPER_INSTALL_DIR:-}" ]]; then
    cd "$(dirname "$0")" || return 1
    install_dir="$(pwd)"
  else
    install_dir="${NIXLPER_INSTALL_DIR}"
  fi

  mkdir -p /etc/nixlper
  cat > /etc/nixlper/nixlper.conf <<EOF
# nixlper system configuration — edit to set system-wide defaults.
# Users can override any value in ~/.config/nixlper/nixlper.conf.

export NIXLPER_INSTALL_DIR="\${NIXLPER_INSTALL_DIR:-${install_dir}}"
export NIXLPER_NAVIGATE_MODE="\${NIXLPER_NAVIGATE_MODE:-tree}"
export NIXLPER_EDITOR="\${NIXLPER_EDITOR:-vim}"
export NIXLPER_DISABLE_WELCOME_MESSAGE="\${NIXLPER_DISABLE_WELCOME_MESSAGE:-false}"
export NIXLPER_DISABLE_TIPS="\${NIXLPER_DISABLE_TIPS:-false}"
export NIXLPER_DEBUG="\${NIXLPER_DEBUG:-false}"
export NIXLPER_JOKE_LANG="\${NIXLPER_JOKE_LANG:-auto}"
export NIXLPER_UPDATE_CHANNEL="\${NIXLPER_UPDATE_CHANNEL:-${NIXLPER_INSTALL_CHANNEL:-stable}}"
export NIXLPER_UPDATE_CHECK="\${NIXLPER_UPDATE_CHECK:-true}"
export NIXLPER_UPDATE_AUTO="\${NIXLPER_UPDATE_AUTO:-false}"
export NIXLPER_UPDATE_CHECK_INTERVAL="\${NIXLPER_UPDATE_CHECK_INTERVAL:-86400}"
export NIXLPER_UPDATE_TIMEOUT="\${NIXLPER_UPDATE_TIMEOUT:-2}"
export NIXLPER_DISABLE_BROADCAST_MESSAGE="\${NIXLPER_DISABLE_BROADCAST_MESSAGE:-false}"
export NIXLPER_BROADCAST_MESSAGE_FILE="\${NIXLPER_BROADCAST_MESSAGE_FILE:-/etc/nixlper/broadcast_message}"
export NIXLPER_TARGET_DIR="\${NIXLPER_TARGET_DIR:-/tmp/nixlper_target}"
export NIXLPER_TARGET_CHMOD="\${NIXLPER_TARGET_CHMOD:-777}"

# Per-user paths — \$HOME expands at login time for each user.
export NIXLPER_BOOKMARKS_FILE="\${NIXLPER_BOOKMARKS_FILE:-\${HOME}/.local/share/nixlper/bookmarks}"
export NIXLPER_BOOKMARKS_FUZZY="\${NIXLPER_BOOKMARKS_FUZZY:-true}"
export NIXLPER_LAST_MACRO_BINDING_FILE="\${NIXLPER_LAST_MACRO_BINDING_FILE:-\${HOME}/.local/share/nixlper/last_macro_binding}"
export NIXLPER_SNAPSHOT_DIR="\${NIXLPER_SNAPSHOT_DIR:-\${HOME}/.local/share/nixlper/snapshots}"
export NIXLPER_CUSTOM_DIR="\${NIXLPER_CUSTOM_DIR:-\${HOME}/.config/nixlper/custom}"
export NIXLPER_UPDATE_CACHE_FILE="\${NIXLPER_UPDATE_CACHE_FILE:-\${HOME}/.local/share/nixlper/update_check}"
export NIXLPER_RECENT_DIRS_MAX="\${NIXLPER_RECENT_DIRS_MAX:-20}"
export NIXLPER_RECENT_DIRS_FILE="\${NIXLPER_RECENT_DIRS_FILE:-\${HOME}/.local/share/nixlper/recent_dirs}"
export NIXLPER_RECENT_DIRS_FUZZY="\${NIXLPER_RECENT_DIRS_FUZZY:-true}"
export NIXLPER_LAST_COMMAND_MAX="\${NIXLPER_LAST_COMMAND_MAX:-50}"
export NIXLPER_LAST_COMMAND_FUZZY="\${NIXLPER_LAST_COMMAND_FUZZY:-true}"
export NIXLPER_NAVIGATE_FUZZY="\${NIXLPER_NAVIGATE_FUZZY:-true}"
export NIXLPER_KILL_FUZZY="\${NIXLPER_KILL_FUZZY:-true}"
export NIXLPER_KILL_EXACT="\${NIXLPER_KILL_EXACT:-false}"
export NIXLPER_HEALTH_WARN_PCT="\${NIXLPER_HEALTH_WARN_PCT:-80}"
export NIXLPER_HEALTH_CRIT_PCT="\${NIXLPER_HEALTH_CRIT_PCT:-90}"
export NIXLPER_HEALTH_TOP_N="\${NIXLPER_HEALTH_TOP_N:-3}"
export NIXLPER_LOGTAIL_IGNORE_CASE="\${NIXLPER_LOGTAIL_IGNORE_CASE:-false}"
export NIXLPER_LOGTAIL_LINES="\${NIXLPER_LOGTAIL_LINES:-10}"
export NIXLPER_REPLACE_SNAPSHOT="\${NIXLPER_REPLACE_SNAPSHOT:-true}"
export NIXLPER_PORT_CHECK_SHOW_CMDLINE="\${NIXLPER_PORT_CHECK_SHOW_CMDLINE:-true}"
export NIXLPER_SSH_CONNECTIONS_FILE="\${NIXLPER_SSH_CONNECTIONS_FILE:-\${HOME}/.config/nixlper/ssh_connections}"
export NIXLPER_SSH_IDENTITY_FILE="\${NIXLPER_SSH_IDENTITY_FILE:-\${HOME}/.ssh/nixlper_id_rsa}"
export NIXLPER_UKEYS_FILE="\${NIXLPER_UKEYS_FILE:-\${HOME}/.config/nixlper/userkeys}"
EOF
  chmod 644 /etc/nixlper/nixlper.conf

  printf 'source %s/nixlper.sh\n' "${install_dir}" > /etc/profile.d/nixlper.sh
  chmod 644 /etc/profile.d/nixlper.sh

  echo "-> DONE (Install Nixlper system-wide)"
  echo "Nixlper will be activated for all users at next login."
  echo "---------------------------------------------------------------------------------------------------------------"
}

function _i_update_system() {
  echo "---------------------------------------------------------------------------------------------------------------"
  echo "Update Nixlper system-wide"
  if [[ ${EUID} -ne 0 ]]; then
    _i_log_as_error "System update requires root. Run: sudo ./install.sh --system"
    return 1
  fi
  # The new nixlper.sh is already in place (extracted by install.sh).
  # /etc/profile.d/nixlper.sh and /etc/nixlper/nixlper.conf are left untouched.
  echo "-> DONE (Update Nixlper system-wide)"
  echo "---------------------------------------------------------------------------------------------------------------"
}

function _i_uninstall_system() {
  echo "---------------------------------------------------------------------------------------------------------------"
  echo "Uninstall Nixlper system-wide"
  if [[ ${EUID} -ne 0 ]]; then
    _i_log_as_error "System uninstall requires root. Run: sudo ./nixlper.sh uninstall-system"
    return 1
  fi
  rm -f /etc/profile.d/nixlper.sh
  rm -f /etc/nixlper/nixlper.conf
  rmdir /etc/nixlper 2>/dev/null || true
  echo "-> DONE (Uninstall Nixlper system-wide)"
  echo "---------------------------------------------------------------------------------------------------------------"
}

function _i_set_bashrc_config() {
  echo "  Update .bashrc with nixlper"
  local install_dir
  if [[ -z "${NIXLPER_INSTALL_DIR:-}" ]]; then
    cd "$(dirname "$0")" || return 1
    install_dir="$(pwd)"
  else
    install_dir="${NIXLPER_INSTALL_DIR}"
  fi
  echo "" >> ~/.bashrc
  echo "################################ nixlper start #################################################" >> ~/.bashrc
  echo "# nixlper installation" >> ~/.bashrc
  sed 's/^/# /g' "${install_dir}/version" 2>/dev/null | grep -v PROJECT >> ~/.bashrc || true
  echo "################################################################################################" >> ~/.bashrc
  # Only the source line goes into .bashrc — all settings live in ~/.config/nixlper/nixlper.conf
  echo "source ${install_dir}/nixlper.sh" >> ~/.bashrc
  echo "################################ nixlper stop ##################################################" >> ~/.bashrc
  _nconf_create_user_conf "${install_dir}"
  source ~/.bashrc
  echo "  -> DONE (Update .bashrc with nixlper)"
}

function _i_delete_bashrc_config() {
  echo "  Remove installation from .bashrc file"
  sed -i  '/nixlper start/,/nixlper stop/d' ~/.bashrc
  echo "  -> DONE (Remove installation from .bashrc file)"
}
#***********************************************************************************************************************

#***********************************************************************************************************************
# BINDINGS
#***********************************************************************************************************************
function _i_load_bindings() {
  if [[ $- == *i* ]]; then
    # bookmarks - annotations already in functions_bookmarks.sh
    # bookmark_dirs may call fzf/read, which cannot work inside a bind -x raw-mode callback —
    # like recent_dirs (CTRL+X+J), sc (CTRL+X+S), and last_command (CTRL+X+L), it must be
    # inserted onto the command line and run in the normal shell, not invoked directly via bind -x.
    bind  '"\C-x\C-d": "bookmark_dirs\15"'
    bind  '"\C-x\C-b": "_add_or_remove_bookmark\15"'

    # help - annotation already in functions_help.sh
    bind '"\C-x\C-h": "_help\15"'

    # version and logo - annotation already in functions_version.sh
    bind -x '"\C-x\C-v": _display_logo_and_version'

    # update check - annotation already in functions_update.sh
    bind -x '"\C-x\C-w": _check_update'
    bind -x '"\C-x\C-g": show_ongoing_work'

    # files
    # @cmd-palette
    # @description: Display safe rm command to delete current folder
    # @category: Utilities
    # @keybind: CTRL+X+E
    # @template
    bind '"\C-x\C-e":"rm -rf $(pwd)/\33\5 && cd .."' #\33\5 is ESC then CTRL+E
    # @cmd-palette
    # @description: Display safe rm command to delete folder contents
    # @category: Utilities
    # @keybind: CTRL+X+R
    # @template
    bind '"\C-x\C-r":"rm -rf $(pwd)/\33\5*"' #\33\5 is ESC then CTRL+R

    # navigation
    # @cmd-palette
    # @description: Go up one directory
    # @category: Navigation
    # @keybind: CTRL+X+U
    bind '"\C-x\C-u": "cd ..\15"'
    # navigate - annotation already in functions_navigation.sh
    bind '"\C-x\C-n": "navigate\15"'

    # instant access to this file
    # @cmd-palette
    # @description: Open nixlper.sh in editor
    # @category: Utilities
    # @keybind: CTRL+X+O
    bind -x '"\C-x\C-o": $NIXLPER_EDITOR ${NIXLPER_INSTALL_DIR}/nixlper.sh'

    # macros - annotations already in functions_macros.sh
    bind -x '"\C-p":start_recording'
    bind -x  '"\C-p\C-p": finalize_recording'
    bind -x  '"\C-p\C-l": bind_last_macro'

    # tips - annotation already in functions_tips.sh
    bind -x '"\C-x\C-t": show_random_tip'

    # jokes - annotation already in functions_jokes.sh
    bind -x '"\C-x\C-k": show_joke'

    # target - annotations already in functions_target.sh
    bind -x '"\C-x\C-y": target_pack'

    # command palette - annotation already in functions_command_palette.sh
    bind -x '"\C-x\C-a": find_action'

    # config editor - annotation already in functions_config.sh
    bind '"\C-x\C-c": "nconf\15"'

    # debug - annotation already in functions_debug.sh
    bind -x '"\C-x\C-z": nixlper_debug_toggle'

    # SSH connection picker - annotation already in functions_ssh.sh
    bind '"\C-x\C-s": "sc\15"'

    # recent dirs - annotation already in functions_recent_dirs.sh
    bind '"\C-x\C-j": "recent_dirs\15"'

    # last command - annotation already in functions_last_command.sh
    bind '"\C-x\C-l": "last_command\15"'

    # custom bindings (ukey) - loaded last so that any chord colliding with a nixlper binding is skipped, not overridden
    _i_ukey_load
  fi
}

#***********************************************************************************************************************

function _refresh_current_directory() {
  echo "✨ Refreshing current directory..."
  if [[ -d "$(pwd)" ]]; then
    # Current directory still exists
    cd - > /dev/null && cd - > /dev/null
    ls -l --color=auto
    echo "Directory refreshed: $(pwd)"
  else
    # Current directory might have been deleted
    echo "⚠️ Warning: Current directory '$(pwd)' no longer exists or is inaccessible."
    cd ~ || return 1 # Attempt to move to home, exit if even that fails
    echo "Moved to home directory: $(pwd)"
    ls -l --color=auto
  fi
}

#***********************************************************************************************************************
# CONFIGURATION LOADING
# 1. System config (/etc/nixlper/nixlper.conf) — managed by RPM/DEB, uses :- so already-set
#    vars from ~/.bashrc (manual install) are not overridden.
# 2. User config (~/.config/nixlper/nixlper.conf) — personal overrides, plain export wins
#    over system defaults.
#***********************************************************************************************************************
[[ -f /etc/nixlper/nixlper.conf ]] && source /etc/nixlper/nixlper.conf
[[ -f "${HOME}/.config/nixlper/nixlper.conf" ]] && source "${HOME}/.config/nixlper/nixlper.conf"

#***********************************************************************************************************************
# ALIASES
#***********************************************************************************************************************
# Double-load guard: only skip when the script is being *sourced* (interactive shell loading
# nixlper) and it is already loaded. When the script is *executed* (e.g. `./nixlper.sh update`
# from build.sh) BASH_SOURCE[0] equals $0, so we never `return` at top level — that would both
# raise "return: can only return from a function or sourced script" and skip `main`.
if [[ "${BASH_SOURCE[0]}" != "${0}" && "${NIXLPER_LOADED:-false}" == "true" ]]; then
  return 0
fi
export NIXLPER_LOADED=true
alias c=_mark_folder_as_current
alias cdf=_change_directory_from_filepath
alias cf=_mark_file_as_current
alias cpcb=_copy_fullpath_to_clipboard
alias cpdcb=_copy_directory_to_clipboard
alias ik=_interactive_kill
alias pc=_port_check
alias sucd=_su_to_current_directory
alias sn=_snapshot_file
alias re=_restore_file
alias rp=_replace_in_file
alias fan=_find_and_navigate
alias fag=_grep_and_navigate
alias olf=_open_latest_file
alias rn=_rename_file_pattern
alias rf=_refresh_current_directory
# Prepend current path in PATH variable updating the .bashrc if not already done
# @cmd-palette
# @description: Prepend current path to PATH in .bashrc
# @category: Utilities
# @alias: ap
alias ap='DIR=$(pwd); if ! grep -q "$DIR" ~/.bashrc; then echo "export PATH=$DIR:\$PATH" >> ~/.bashrc && echo "Prepended $DIR to PATH in .bashrc"; else echo "$DIR is already in .bashrc"; fi; source ~/.bashrc'
alias sr=start_recording
alias fr=finalize_recording
alias fa=find_action
alias tip=show_random_tip
alias joke=show_joke
alias nu=_check_update
alias nw=show_ongoing_work
alias health=nixlper_health_check
alias ndebug=nixlper_debug_exec
alias ndbconf=nixlper_debug_show_config
alias bset=set_broadcast_message
alias bclear=clear_broadcast_message
alias bshow=show_broadcast_message
alias logtail=_logtail

#***********************************************************************************************************************
########################################################################################################################
# ENTRY POINT                                                                                                          #
########################################################################################################################
function main() {
  if [[ $# -eq 0 ]]; then
    if _i_test_prerequisites; then
      _i_init
    fi
  else
    local -r command=$1
    case ${command} in
    install)
      _i_install
      ;;
    update)
      _i_update
      ;;
    uninstall)
      _i_uninstall
      ;;
    install-system)
      _i_install_system
      ;;
    update-system)
      _i_update_system
      ;;
    uninstall-system)
      _i_uninstall_system
      ;;
    *)
      echo "command ${command} is unknown, use one the following ones:
            install: to install NIXLPER (current user)
            update: to update NIXLPER (current user)
            uninstall: to uninstall NIXLPER (current user)
            install-system: to install NIXLPER for all users (requires root)
            update-system: to update NIXLPER for all users (requires root)
            uninstall-system: to uninstall NIXLPER for all users (requires root)"
    esac
  fi
}

main "$@"
########################################################################################################################
