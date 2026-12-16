#!/usr/bin/env bash
# Apple Firefox - userChrome.css theme installer for macOS and Linux.
# (Windows users: use Install.cmd or install.ps1 instead.)
#
# The theme is designed and tested on Windows Firefox. On macOS and Linux the
# Safari tab layout, address bar and surfaces work, but the traffic-light
# window buttons are Windows-only and will not appear.
set -euo pipefail

THEME_NAME="Apple Firefox"
THEME_VERSION="1.0.0"
MARKER=".apple-firefox"
PREF_NAME="toolkit.legacyUserProfileCustomizations.stylesheets"
BLOCK_START="// >>> apple-firefox"
BLOCK_END="// <<< apple-firefox"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_CHROME="$SCRIPT_DIR/chrome"

UNINSTALL=0
ALL_PROFILES=0
DRY_RUN=0
SKIP_PREF=0
FORCE=0
PROFILES_INI=""
PROFILE_ARGS=()

ok()   { printf '  [ok] %s\n' "$*"; }
step() { printf '  %s\n' "$*"; }
warn() { printf '  [!!] %s\n' "$*" >&2; }
die()  { printf '\nError: %s\n\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: ./install.sh [options]

  --uninstall            remove the theme and restore the backups
  --profile DIR          profile folder (repeatable; default: default profile)
  --all-profiles         install into every profile in profiles.ini
  --profiles-ini PATH    override the profiles.ini location
  --skip-pref            do not touch user.js
  --dry-run              show what would happen, write nothing
  --force                continue even if Firefox is running
  -h, --help             show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --uninstall) UNINSTALL=1 ;;
    --all-profiles) ALL_PROFILES=1 ;;
    --skip-pref) SKIP_PREF=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --force) FORCE=1 ;;
    --profile) shift; [[ $# -gt 0 ]] || die "--profile needs a folder"; PROFILE_ARGS+=("$1") ;;
    --profiles-ini) shift; [[ $# -gt 0 ]] || die "--profiles-ini needs a path"; PROFILES_INI="$1" ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option: $1 (try --help)" ;;
  esac
  shift
done

# --------------------------------------------------------------- utilities

if command -v sha256sum >/dev/null 2>&1; then
  hash_file() { sha256sum "$1" | cut -d' ' -f1; }
elif command -v shasum >/dev/null 2>&1; then
  hash_file() { shasum -a 256 "$1" | cut -d' ' -f1; }
else
  die "need sha256sum or shasum to verify files"
fi

is_profile_dir() {
  [[ -d "$1" ]] && { [[ -f "$1/prefs.js" ]] || [[ -f "$1/times.json" ]]; }
}

find_profiles_ini() {
  local candidates=(
    "$HOME/.mozilla/firefox/profiles.ini"
    "$HOME/Library/Application Support/Firefox/profiles.ini"
    "$HOME/snap/firefox/common/.mozilla/firefox/profiles.ini"
    "$HOME/.var/app/org.mozilla.firefox/.mozilla/firefox/profiles.ini"
  )
  local c
  for c in "${candidates[@]}"; do
    [[ -f "$c" ]] && { printf '%s\n' "$c"; return 0; }
  done
  return 1
}

# print: name<TAB>absolute-path<TAB>isDefault
read_profiles() {
  local ini="$1" base
  base="$(cd -- "$(dirname -- "$ini")" && pwd)"
  awk -v base="$base" '
    function flush() {
      if (sec ~ /^Profile[0-9]+$/ && path != "") {
        if (rel) full = base "/" path; else full = path
        printf "%s\t%s\t%s\n", (name == "" ? path : name), full, def
      }
      path = ""; rel = 0; def = 0; name = ""
    }
    /^[[:space:]]*\[/ {
      flush()
      s = $0
      sub(/^[[:space:]]*\[/, "", s); sub(/\][[:space:]]*$/, "", s)
      sec = s
      next
    }
    {
      i = index($0, "="); if (i == 0) next
      key = substr($0, 1, i - 1); val = substr($0, i + 1)
      gsub(/^[ \t]+|[ \t]+$/, "", key); gsub(/^[ \t]+|[ \t]+$/, "", val)
      if (sec ~ /^Profile[0-9]+$/) {
        if (key == "Path") path = val
        else if (key == "IsRelative") rel = (val == "1")
        else if (key == "Default") def = (val == "1")
        else if (key == "Name") name = val
      }
    }
    END { flush() }
  ' "$ini"
}

# ------------------------------------------------------------------- prefs

pref_enabled() {
  local dir="$1" f
  for f in "$dir/prefs.js" "$dir/user.js"; do
    [[ -f "$f" ]] || continue
    if grep -Eq "\"${PREF_NAME}\"[[:space:]]*,[[:space:]]*true" "$f" 2>/dev/null; then
      return 0
    fi
  done
  return 1
}

add_pref_block() {
  local dir="$1" userjs="$1/user.js"
  if [[ -f "$userjs" ]] && grep -qF "$BLOCK_START" "$userjs"; then return 0; fi
  if [[ $DRY_RUN -eq 1 ]]; then step "would append the stylesheet pref to user.js"; return 0; fi
  {
    [[ -f "$userjs" ]] && cat "$userjs"
    printf '%s\nuser_pref("%s", true);\n%s\n' "$BLOCK_START" "$PREF_NAME" "$BLOCK_END"
  } > "$userjs.tmp"
  mv -f "$userjs.tmp" "$userjs"
  ok "enabled the userChrome stylesheet pref in user.js"
}

remove_pref_block() {
  local dir="$1" userjs="$1/user.js" tmp="$1/user.js.tmp"
  [[ -f "$userjs" ]] || return 0
  grep -qF "$BLOCK_START" "$userjs" || return 0
  if [[ $DRY_RUN -eq 1 ]]; then step "would remove the managed pref block from user.js"; return 0; fi
  awk -v s="$BLOCK_START" -v e="$BLOCK_END" '
    start == 0 && index($0, s) { start = 1; next }
    start == 1 && index($0, e) { start = 0; next }
    start == 0 { print }
  ' "$userjs" > "$tmp"
  if [[ -s "$tmp" ]] && grep -q '[^[:space:]]' "$tmp"; then
    mv -f "$tmp" "$userjs"
    ok "removed the managed pref block from user.js"
  else
    rm -f "$tmp" "$userjs"
    ok "removed the pref block (user.js deleted, it only held our block)"
  fi
}

# ---------------------------------------------------------------- install

install_profile() {
  local name="$1" profile="$2"
  local chrome="$profile/chrome"
  local marker="$chrome/$MARKER"
  local backup="" rel src dest hash action created=0 overwrote=0 unchanged=0
  local stamp manifest prev_manifest="" prev_action dest_hash needs_copy

  printf '\nProfile: %s\n' "$name"
  step "$profile"

  if [[ ! -d "$SOURCE_CHROME" ]]; then die "payload folder missing: $SOURCE_CHROME"; fi

  # Reinstalling must not replace the original backup with a copy of our own files.
  if [[ -f "$marker/manifest.tsv" ]]; then
    prev_manifest="$marker/manifest.tsv"
    backup="$(awk -F'\t' '$1 == "# backup" { print $2; exit }' "$prev_manifest")"
  fi

  if [[ -n "$backup" ]]; then
    step "reusing the backup from the previous install: $backup"
  elif [[ -d "$chrome" ]]; then
    stamp="$(date +%Y%m%d-%H%M%S)"
    backup="$chrome.backup.$stamp"
    if [[ $DRY_RUN -eq 1 ]]; then
      step "would back up the existing chrome folder to $backup"
    else
      cp -R -p "$chrome" "$backup"
      ok "backed up the existing chrome folder to $(basename "$backup")"
    fi
  fi

  manifest=""
  while IFS= read -r -d '' src; do
    rel="${src#"$SOURCE_CHROME"/}"
    hash="$(hash_file "$src")"
    dest="$chrome/$rel"
    needs_copy=1
    dest_hash=""
    if [[ -f "$dest" ]]; then
      dest_hash="$(hash_file "$dest")"
      [[ "$dest_hash" == "$hash" ]] && needs_copy=0
    fi

    prev_action=""
    if [[ -n "$prev_manifest" ]]; then
      prev_action="$(awk -F'\t' -v r="$rel" '$1 != "#" && $3 == r { print $1; exit }' "$prev_manifest")"
    fi

    if [[ -n "$prev_action" ]]; then
      # Keep the ownership recorded by the previous install so uninstall still works.
      action="$prev_action"
    elif [[ ! -f "$dest" ]]; then
      action="create"
    elif [[ "$dest_hash" == "$hash" ]]; then
      action="same"
    else
      action="overwrite"
    fi

    if [[ $needs_copy -eq 1 ]]; then
      if [[ -f "$dest" ]]; then overwrote=$((overwrote + 1)); else created=$((created + 1)); fi
    else
      unchanged=$((unchanged + 1))
    fi

    manifest+="${action}"$'\t'"${hash}"$'\t'"${rel}"$'\n'
    if [[ $DRY_RUN -eq 0 && $needs_copy -eq 1 ]]; then
      mkdir -p "$(dirname "$dest")"
      cp -p "$src" "$dest"
    fi
  done < <(find "$SOURCE_CHROME" -type f -print0)

  step "files: $created new, $overwrote replaced, $unchanged unchanged"

  if [[ $DRY_RUN -eq 1 ]]; then
    if [[ $SKIP_PREF -eq 0 ]] && ! pref_enabled "$profile"; then add_pref_block "$profile"; fi
    return 0
  fi

  mkdir -p "$marker"
  {
    printf '# %s install manifest v1\n' "$THEME_NAME"
    printf '# backup\t%s\n' "$backup"
    printf '%s' "$manifest"
  } > "$marker/manifest.tsv"

  local pref_added=false
  if [[ $SKIP_PREF -eq 0 ]]; then
    if pref_enabled "$profile"; then
      ok "userChrome stylesheet pref is already enabled"
    else
      add_pref_block "$profile"
      pref_added=true
    fi
  else
    warn "skipped the pref (enable it yourself in about:config)"
  fi

  printf '{\n  "theme": "%s",\n  "version": "%s",\n  "installedAt": "%s",\n  "backup": "%s",\n  "prefAdded": %s\n}\n' \
    "$THEME_NAME" "$THEME_VERSION" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$backup" "$pref_added" \
    > "$marker/install.json"
}

# -------------------------------------------------------------- uninstall

uninstall_profile() {
  local name="$1" profile="$2"
  local chrome="$profile/chrome"
  local marker="$chrome/$MARKER"
  local manifest="$marker/manifest.tsv"
  local line action hash rel dest original backup="" kept=0

  printf '\nProfile: %s\n' "$name"
  step "$profile"

  if [[ ! -f "$manifest" ]]; then
    warn "no install manifest found; nothing removed"
    return 0
  fi

  while IFS=$'\t' read -r key value _; do
    case "$key" in
      '# backup') backup="$value" ;;
    esac
  done < <(grep '^#' "$manifest" || true)

  while IFS=$'\t' read -r action hash rel; do
    [[ "$action" == "#"* || -z "${action:-}" ]] && continue
    dest="$chrome/$rel"
    if [[ "$action" == "create" ]]; then
      [[ -f "$dest" ]] || continue
      if [[ "$(hash_file "$dest")" == "$hash" ]]; then
        if [[ $DRY_RUN -eq 1 ]]; then step "would delete $rel"; else rm -f "$dest"; fi
      else
        warn "kept $rel (modified since install)"; kept=$((kept + 1))
      fi
    elif [[ "$action" == "overwrite" ]]; then
      if [[ -z "$backup" ]]; then warn "no backup recorded for $rel"; kept=$((kept + 1)); continue; fi
      original="$backup/$rel"
      if [[ -f "$original" ]]; then
        if [[ $DRY_RUN -eq 1 ]]; then step "would restore $rel from the backup"
        else cp -p "$original" "$dest"; fi
      else
        warn "backup copy of $rel is missing; left in place"; kept=$((kept + 1))
      fi
    fi
  done < "$manifest"

  # Remove our managed block even when this install reused an existing pref.
  remove_pref_block "$profile"

  if [[ $DRY_RUN -eq 1 ]]; then
    step "would remove the install marker and empty theme folders"
    return 0
  fi

  rm -rf "$marker"
  rmdir "$chrome/themes" "$chrome/icons" 2>/dev/null || true
  rmdir "$chrome" 2>/dev/null || true

  [[ $kept -gt 0 ]] && warn "$kept file(s) differ from what was installed and were kept."
  ok "theme removed"
  [[ -n "$backup" ]] && step "Your original chrome folder is still at: $backup"
  return 0
}

# -------------------------------------------------------------------- main

if [[ $FORCE -eq 0 ]] && command -v pgrep >/dev/null 2>&1; then
  if pgrep -x firefox >/dev/null 2>&1; then
    die "Firefox is running. Fully quit it, then run this again (or pass --force)."
  fi
fi

TARGET_NAMES=()
TARGETS=()
if [[ ${#PROFILE_ARGS[@]} -gt 0 ]]; then
  for p in "${PROFILE_ARGS[@]}"; do
    p="$(cd -- "$p" 2>/dev/null && pwd)" || die "no such folder: $p"
    is_profile_dir "$p" || die "not a Firefox profile (no prefs.js): $p"
    TARGET_NAMES+=("$(basename "$p")")
    TARGETS+=("$p")
  done
else
  [[ -n "$PROFILES_INI" ]] || PROFILES_INI="$(find_profiles_ini)" || die "could not find profiles.ini; pass --profile <folder>"

  ALL_NAMES=()
  ALL_PATHS=()
  ALL_DEFAULT=()
  while IFS=$'\t' read -r pname ppath pdef; do
    is_profile_dir "$ppath" || continue
    ALL_NAMES+=("$pname")
    ALL_PATHS+=("$ppath")
    ALL_DEFAULT+=("$pdef")
  done < <(read_profiles "$PROFILES_INI")

  [[ ${#ALL_PATHS[@]} -gt 0 ]] || die "no usable Firefox profiles found in $PROFILES_INI"

  if [[ $ALL_PROFILES -eq 1 || ${#ALL_PATHS[@]} -eq 1 ]]; then
    TARGET_NAMES=("${ALL_NAMES[@]}")
    TARGETS=("${ALL_PATHS[@]}")
  else
    # Never guess when several profiles exist: make the user choose.
    # Suggest the profile Firefox most recently used.
    mtime() {
      local value
      value="$(stat -c %Y "$1" 2>/dev/null)" || value="$(stat -f %m "$1" 2>/dev/null)" || value=0
      printf '%s' "${value:-0}"
    }
    suggested=0
    newest=0
    for i in "${!ALL_PATHS[@]}"; do
      [[ "${ALL_DEFAULT[$i]}" == "1" ]] && suggested=$i
      for stamp in prefs.js times.json; do
        if [[ -f "${ALL_PATHS[$i]}/$stamp" ]]; then
          t="$(mtime "${ALL_PATHS[$i]}/$stamp")"
          if [[ $t -gt $newest ]]; then newest=$t; suggested=$i; fi
        fi
      done
    done
    printf '\nMultiple Firefox profiles found:\n'
    for i in "${!ALL_PATHS[@]}"; do
      hint=""
      [[ $i -eq $suggested ]] && hint="  (suggested)"
      printf '  [%s] %s%s\n' "$((i + 1))" "${ALL_NAMES[$i]}" "$hint"
      printf '      %s\n' "${ALL_PATHS[$i]}"
    done
    printf '  [a] all of them\n'
    [[ -t 0 ]] || die "Multiple Firefox profiles found. Re-run with --profile <folder> or --all-profiles."
    printf 'Choose a profile [1-%s, default %s, or a]: ' "${#ALL_PATHS[@]}" "$((suggested + 1))"
    read -r answer || answer=""
    case "$answer" in
      a|A|all|ALL) TARGET_NAMES=("${ALL_NAMES[@]}"); TARGETS=("${ALL_PATHS[@]}") ;;
      "") TARGET_NAMES+=("${ALL_NAMES[$suggested]}"); TARGETS+=("${ALL_PATHS[$suggested]}") ;;
      *[!0-9]*|"") die "Not a valid choice: $answer" ;;
      *)
        if [[ $answer -lt 1 || $answer -gt ${#ALL_PATHS[@]} ]]; then die "Not a valid choice: $answer"; fi
        TARGET_NAMES+=("${ALL_NAMES[$((answer - 1))]}")
        TARGETS+=("${ALL_PATHS[$((answer - 1))]}")
        ;;
    esac
  fi
fi

if [[ $UNINSTALL -eq 1 ]]; then verb="Uninstalling"; else verb="Installing"; fi
suffix=""; [[ $DRY_RUN -eq 1 ]] && suffix=" (dry run)"
printf '\n%s %s %s%s\n' "$verb" "$THEME_NAME" "$THEME_VERSION" "$suffix"
step "source: $SOURCE_CHROME"

for i in "${!TARGETS[@]}"; do
  if [[ $UNINSTALL -eq 1 ]]; then
    uninstall_profile "${TARGET_NAMES[$i]}" "${TARGETS[$i]}"
  else
    install_profile "${TARGET_NAMES[$i]}" "${TARGETS[$i]}"
  fi
done

if [[ $UNINSTALL -eq 1 ]]; then
  printf '\nDone. Restart Firefox to return to its default appearance.\n\n'
else
  printf '\nDone. Fully quit Firefox and open it again to load the theme.\n\n'
fi
