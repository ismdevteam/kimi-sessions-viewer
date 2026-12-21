#!/usr/bin/env bash
#
# kimi-code uninstaller for macOS and Linux.
#
# Reverts everything the official install.sh created:
#   1. The installed binary      ${KIMI_INSTALL_DIR}/bin/kimi (and kimi.bak)
#   2. The PATH block            "# kimi-code" + export line in your shell rc
#   3. The region marker         ${KIMI_HOME_DIR}/region
#   4. Data (config, sessions)   ${KIMI_HOME_DIR}  (kept with --keep-data)
#   5. The legacy kimi-cli migration is reversed: a shim preserved as
#      `kimi-legacy` is restored to `kimi` (deleted with --remove-legacy).
#
# Usage:
#   curl -fsSL https://code.kimi.com/kimi-code/uninstall.sh | bash
#   curl -fsSL https://code.kimi.com/kimi-code/uninstall.sh | bash -s -- --keep-data
#   curl -fsSL https://code.kimi.com/kimi-code/uninstall.sh | bash -s -- --remove-legacy
#   sudo env KIMI_INSTALL_DIR=/usr/local curl -fsSL https://code.kimi.com/kimi-code/uninstall.sh | bash
#
# Optional env (same names as install.sh):
#   KIMI_INSTALL_DIR     Installation directory to remove, default $HOME/.kimi-code
#   KIMI_CODE_HOME       Data home (config/sessions/region), default $HOME/.kimi-code
#   KIMI_NO_MODIFY_PATH  Skip shell rc edits when set to a non-empty value
#
# Optional args:
#   --keep-data          Keep config.toml, credentials and session history
#   --remove-legacy      Delete preserved legacy `kimi-legacy` shims instead
#                        of restoring them to `kimi`
#   -h, --help           Show this help

set -euo pipefail

KIMI_INSTALL_DIR="${KIMI_INSTALL_DIR:-$HOME/.kimi-code}"
KIMI_HOME_DIR="${KIMI_CODE_HOME:-$HOME/.kimi-code}"
KIMI_NO_MODIFY_PATH="${KIMI_NO_MODIFY_PATH:-}"

KEEP_DATA=0
REMOVE_LEGACY=0
KIMI_RC_UPDATED=""

# ---------- helpers ----------

_have() { command -v "$1" >/dev/null 2>&1; }

_log() {
  if [ -t 1 ]; then
    printf '\033[1;36m==>\033[0m %s\n' "$*"
  else
    printf '==> %s\n' "$*"
  fi
}

_warn() {
  if [ -t 1 ]; then
    printf '\033[1;33m==> %s\033[0m\n' "$*"
  else
    printf '==> %s\n' "$*"
  fi
}

_err() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

_usage() {
  cat <<'EOF'
Usage:
  curl -fsSL https://code.kimi.com/kimi-code/uninstall.sh | bash
  curl -fsSL https://code.kimi.com/kimi-code/uninstall.sh | bash -s -- --keep-data
  curl -fsSL https://code.kimi.com/kimi-code/uninstall.sh | bash -s -- --remove-legacy
  sudo env KIMI_INSTALL_DIR=/usr/local bash uninstall.sh

Options:
  --keep-data          Keep config.toml, credentials and session history
  --remove-legacy      Delete preserved legacy kimi-legacy shims instead of restoring
  -h, --help           Show this help

Environment:
  KIMI_INSTALL_DIR     Installation directory, default $HOME/.kimi-code
  KIMI_CODE_HOME       Data home, default $HOME/.kimi-code
  KIMI_NO_MODIFY_PATH  Skip shell rc edits when set
EOF
}

_parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      -h|--help)
        _usage
        exit 0
        ;;
      --keep-data)
        KEEP_DATA=1
        shift
        ;;
      --remove-legacy)
        REMOVE_LEGACY=1
        shift
        ;;
      -*)
        _err "unknown option: $1"
        ;;
      *)
        _err "unexpected extra argument: $1"
        ;;
    esac
  done
}

_detect_shell_rc() {
  local shell_name
  shell_name="$(basename "${SHELL:-/bin/bash}")"
  case "$shell_name" in
    zsh)  echo "$HOME/.zshrc" ;;
    bash)
      if [ -f "$HOME/.bashrc" ]; then echo "$HOME/.bashrc"
      elif [ -f "$HOME/.bash_profile" ]; then echo "$HOME/.bash_profile"
      elif [ -f "$HOME/.profile" ]; then echo "$HOME/.profile"
      else echo "$HOME/.bashrc"; fi
      ;;
    fish) echo "$HOME/.config/fish/config.fish" ;;
    *)    echo "$HOME/.profile" ;;
  esac
}

# Try to resolve symlinks. macOS pre-Monterey lacks GNU `realpath` and its
# `readlink` has no `-f`; in that case fall back to the original path.
_realpath_safe() {
  local p="$1"
  if _have realpath; then
    realpath "$p" 2>/dev/null || printf '%s' "$p"
  elif _have readlink && readlink -f / >/dev/null 2>&1; then
    readlink -f "$p" 2>/dev/null || printf '%s' "$p"
  else
    printf '%s' "$p"
  fi
}

# ---------- legacy kimi-cli restore ----------
#
# Mirror of the marker sniff from install.sh: a file is a legacy Python
# `kimi-cli` shim iff its first bytes contain the marker. Realpath-resolves
# first so we read the real binary, not a symlink stub.

LEGACY_BIN="kimi"
LEGACY_RENAME="kimi-legacy"
PYTHON_MARKER="kimi_cli"
SHIM_SNIFF_BYTES=4096

_is_legacy_shim() {
  local p="$1"
  [ -f "$p" ] || return 1
  local real
  real="$(_realpath_safe "$p")"
  # Never classify our own install dir as legacy, same as install.sh.
  local own_real
  own_real="$(_realpath_safe "$KIMI_INSTALL_DIR")"
  case "$real" in
    "${own_real}"/*) return 1 ;;
  esac
  head -c "$SHIM_SNIFF_BYTES" "$real" 2>/dev/null \
    | grep -q "$PYTHON_MARKER"
}

# Walk $PATH and print every preserved legacy shim (kimi-legacy), one per
# line, in PATH order. Skips our own install dir and dedups dirs.
_detect_legacy_shims() {
  local own_bin="${KIMI_INSTALL_DIR}/bin"
  local IFS=':'
  local seen=":"
  local dir
  for dir in $PATH; do
    [ -n "$dir" ] || continue
    case "$seen" in
      *":${dir}:"*) continue ;;
    esac
    seen="${seen}${dir}:"
    [ "$dir" = "$own_bin" ] && continue

    local shim="${dir}/${LEGACY_RENAME}"
    [ -f "$shim" ] || continue
    [ -x "$shim" ] || continue
    if _is_legacy_shim "$shim"; then
      printf '%s\n' "$shim"
    fi
  done
}

# True iff the parent dir of $1 is owned by uid 0 (sudo-installed shim).
# GNU `stat -c` first so Linux gets a clean answer; macOS BSD stat falls
# through to `stat -f`.
_is_system_owned_dir() {
  local dir uid
  dir="$(dirname "$1")"
  uid="$(stat -c '%u' "$dir" 2>/dev/null \
        || stat -f '%u' "$dir" 2>/dev/null \
        || printf '')"
  [ "$uid" = "0" ]
}

# Classify one preserved shim. Emits "<kind>\t<target>" where kind is:
#   restoreable — dir writable and `kimi` slot free: mv should succeed.
#   foreign     — `kimi` slot occupied by a non-legacy file: leave it alone.
#   blocked     — parent dir not writable (sudo/admin needed).
_classify_restore() {
  local shim="$1"
  local dir target
  dir="$(dirname "$shim")"
  target="${dir}/${LEGACY_BIN}"

  if [ ! -w "$dir" ] || [ ! -x "$dir" ]; then
    printf 'blocked\t%s\n' "$target"
    return
  fi

  if [ -e "$target" ] || [ -L "$target" ]; then
    if _is_legacy_shim "$target"; then
      printf 'restoreable\t%s\n' "$target"
    else
      printf 'foreign\t%s\n' "$target"
    fi
    return
  fi

  printf 'restoreable\t%s\n' "$target"
}

# Reverse the migration install.sh performed: restore each preserved
# kimi-legacy shim to its original `kimi` name (or delete it with
# --remove-legacy), with the same detailed per-outcome report.
_restore_legacy_shims() {
  local shims
  shims="$(_detect_legacy_shims)"
  if [ -z "$shims" ]; then
    _log "No preserved legacy kimi-cli shims (kimi-legacy) found on PATH"
    return 0
  fi

  local restored="" removed="" skipped_foreign="" blocked_paths="" errors=""
  local shim class_line kind target

  while IFS= read -r shim; do
    [ -n "$shim" ] || continue

    if [ "$REMOVE_LEGACY" -eq 1 ]; then
      if rm -f -- "$shim" 2>/dev/null; then
        removed="${removed}${shim}"$'\n'
      elif [ -w "$(dirname "$shim")" ]; then
        errors="${errors}${shim} (delete failed)"$'\n'
      else
        blocked_paths="${blocked_paths}${shim}"$'\n'
      fi
      continue
    fi

    class_line="$(_classify_restore "$shim")"
    kind="${class_line%%	*}"
    target="${class_line#*	}"

    case "$kind" in
      restoreable)
        if mv -- "$shim" "$target" 2>/dev/null; then
          restored="${restored}${shim} -> ${target}"$'\n'
        else
          errors="${errors}${shim} (restore failed)"$'\n'
        fi
        ;;
      foreign)
        skipped_foreign="${skipped_foreign}${shim} (${LEGACY_BIN} slot occupied by a non-legacy file)"$'\n'
        ;;
      blocked)
        blocked_paths="${blocked_paths}${shim}"$'\n'
        ;;
    esac
  done <<< "$shims"

  if [ "$REMOVE_LEGACY" -eq 1 ]; then
    _log "Removed preserved legacy kimi-cli shims:"
  else
    _log "Reversed legacy kimi-cli migration:"
  fi
  local line
  if [ -n "$restored" ]; then
    printf '    Restored (kimi-legacy back to kimi):\n'
    while IFS= read -r line; do
      [ -n "$line" ] && printf '      %s\n' "$line"
    done <<< "$restored"
  fi
  if [ -n "$removed" ]; then
    printf '    Deleted (--remove-legacy):\n'
    while IFS= read -r line; do
      [ -n "$line" ] && printf '      %s\n' "$line"
    done <<< "$removed"
  fi
  if [ -n "$skipped_foreign" ]; then
    printf '    Left in place (kimi slot occupied by a user-managed file):\n'
    while IFS= read -r line; do
      [ -n "$line" ] && printf '      %s\n' "$line"
    done <<< "$skipped_foreign"
  fi
  if [ -n "$blocked_paths" ]; then
    printf '    Note: could not modify these (no write permission):\n'
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      printf '      %s\n' "$line"
      if [ "$REMOVE_LEGACY" -eq 1 ]; then
        if _is_system_owned_dir "$line"; then
          printf "        Remove manually: sudo rm '%s'\n" "$line"
        else
          printf "        Remove manually: rm '%s'\n" "$line"
        fi
      else
        if _is_system_owned_dir "$line"; then
          printf "        Restore manually: sudo mv '%s' '%s'\n" "$line" "$(dirname "$line")/${LEGACY_BIN}"
        else
          printf "        Restore manually: mv '%s' '%s'\n" "$line" "$(dirname "$line")/${LEGACY_BIN}"
        fi
      fi
    done <<< "$blocked_paths"
  fi
  if [ -n "$errors" ]; then
    printf '    The following operations failed unexpectedly:\n'
    while IFS= read -r line; do
      [ -n "$line" ] && printf '      %s\n' "$line"
    done <<< "$errors"
  fi
}

# ---------- PATH block removal ----------

# Remove the two-line block install.sh appended to the shell rc:
#   # kimi-code
#   export PATH="<install-dir>/bin:$PATH"        (or fish_add_path for fish)
_remove_path_block() {
  if [ -n "$KIMI_NO_MODIFY_PATH" ]; then
    _log "Skipping shell rc cleanup (KIMI_NO_MODIFY_PATH set)"
    return
  fi

  local rc
  rc="$(_detect_shell_rc)"

  if [ ! -f "$rc" ]; then
    _log "Shell rc $rc not found — nothing to clean"
    return
  fi

  if ! grep -qsF "${KIMI_INSTALL_DIR}/bin" "$rc"; then
    _log "No kimi-code PATH entry found in $rc — nothing to clean"
    return
  fi

  # Safety backup before editing the user's rc.
  local backup="${rc}.kimi-uninstall.bak"
  cp "$rc" "$backup"

  # Drop the marker comment line and the PATH line that follows it, but only
  # when that PATH line actually references our install dir — never touch a
  # user's unrelated edits.
  local tmp
  tmp="$(mktemp 2>/dev/null || mktemp -t kimi-uninstall)"
  awk -v dir="${KIMI_INSTALL_DIR}/bin" '
    $0 == "# kimi-code"            { marker = 1; next }
    marker && index($0, dir) == 0  { print "# kimi-code"; print; marker = 0; next }
    marker && index($0, dir)      { marker = 0; next }
    { print }
  ' "$rc" > "$tmp"
  cat "$tmp" > "$rc"
  rm -f "$tmp"

  _log "Removed kimi-code PATH block from $rc (backup: $backup)"
  KIMI_RC_UPDATED="$rc"
}

# ---------- main ----------

main() {
  _parse_args "$@"

  _log "Kimi Code CLI uninstaller"
  _log "Install dir: ${KIMI_INSTALL_DIR}"
  _log "Data home:   ${KIMI_HOME_DIR}"
  [ "$KEEP_DATA" -eq 1 ]     && _log "Mode: keeping config/credentials/session data (--keep-data)"
  [ "$REMOVE_LEGACY" -eq 1 ] && _log "Mode: deleting preserved legacy shims (--remove-legacy)"

  # 1. Remove the installed binary (and the installer's own backup).
  if [ -f "${KIMI_INSTALL_DIR}/bin/kimi" ]; then
    rm -f "${KIMI_INSTALL_DIR}/bin/kimi"
    _log "Removed ${KIMI_INSTALL_DIR}/bin/kimi"
  else
    _warn "${KIMI_INSTALL_DIR}/bin/kimi not found — already removed?"
  fi
  if [ -f "${KIMI_INSTALL_DIR}/bin/kimi.bak" ]; then
    rm -f "${KIMI_INSTALL_DIR}/bin/kimi.bak"
    _log "Removed ${KIMI_INSTALL_DIR}/bin/kimi.bak (installer backup)"
  fi

  # 2. Remove the PATH block from the shell rc.
  _remove_path_block

  # 3. Reverse the legacy kimi-cli migration (restore or remove kimi-legacy).
  _restore_legacy_shims

  # 4. Region marker and data home.
  if [ "$KEEP_DATA" -eq 1 ]; then
    if [ -f "${KIMI_HOME_DIR}/region" ]; then
      _log "Kept ${KIMI_HOME_DIR}/region (--keep-data)"
    fi
    [ -d "$KIMI_HOME_DIR" ] && _log "Kept data home ${KIMI_HOME_DIR} (config, credentials, sessions)"
  else
    if [ -f "${KIMI_HOME_DIR}/region" ]; then
      rm -f "${KIMI_HOME_DIR}/region"
      _log "Removed ${KIMI_HOME_DIR}/region (region marker)"
    fi
    if [ -d "$KIMI_HOME_DIR" ]; then
      rm -rf "$KIMI_HOME_DIR"
      _log "Removed data home ${KIMI_HOME_DIR} (config, credentials, sessions)"
    fi
  fi

  # 5. Clean up now-empty directories left behind.
  if [ -d "${KIMI_INSTALL_DIR}/bin" ] && [ -z "$(ls -A "${KIMI_INSTALL_DIR}/bin" 2>/dev/null)" ]; then
    rmdir "${KIMI_INSTALL_DIR}/bin"
    _log "Removed empty ${KIMI_INSTALL_DIR}/bin"
  fi
  if [ -d "$KIMI_INSTALL_DIR" ] && [ -z "$(ls -A "$KIMI_INSTALL_DIR" 2>/dev/null)" ]; then
    rmdir "$KIMI_INSTALL_DIR"
    _log "Removed empty ${KIMI_INSTALL_DIR}"
  fi

  _log "Done. Kimi Code CLI has been uninstalled."

  if [ -n "$KIMI_RC_UPDATED" ]; then
    if [ -t 1 ]; then
      printf '\033[1;33m==> If your shell still remembers `kimi`, restart it or run:\033[0m \033[1;4msource %s\033[0m\n' "$KIMI_RC_UPDATED"
    else
      printf '==> If your shell still remembers `kimi`, restart it or run: source %s\n' "$KIMI_RC_UPDATED"
    fi
  fi
  printf '==> Verify with: command -v kimi || echo "kimi not found"\n'
}

main "$@"
