#!/usr/bin/env bash
# link-addons.sh — expose addon dirs from this git repo into WoW via NTFS
# directory junctions (Windows equivalent of a symlink, needs no admin rights,
# and unlike WSL-created symlinks the Windows WoW client understands it).
#
#   ./link-addons.sh                 link every addon folder in this repo
#   ./link-addons.sh abc def         link only abc and def
#   ./link-addons.sh --unlink        remove the junctions (repo files stay)
#
# If autodetection fails:
#   WOW_ADDONS=/mnt/d/Games/WoW/Interface/AddOns ./link-addons.sh

set -euo pipefail

REPO_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
MODE=link
NAMES=()

die()  { printf 'error: %s\n' "$*" >&2; exit 1; }
info() { printf '  %s\n' "$*"; }

for arg in "$@"; do
  case $arg in
    -r|--unlink|--remove) MODE=unlink ;;
    -h|--help) printf 'usage: %s [--unlink] [addon ...]\n' "$(basename "$0")"; exit 0 ;;
    --*) die "unknown option: $arg" ;;
    *)   NAMES+=("$arg") ;;
  esac
done

# --- the game client only understands real Windows paths ---------------------
case $REPO_DIR in
  /mnt/*) ;;
  *) die "this repo is in the WSL filesystem ($REPO_DIR).
       Move it onto a Windows drive (e.g. /mnt/d/dev/my_addons): junctions cannot
       point at \\\\wsl.localhost\\... and WoW cannot read /home/... at all." ;;
esac

# --- locate Interface/AddOns -------------------------------------------------
ADDONS_DIR=${WOW_ADDONS:-}
if [[ -z $ADDONS_DIR ]]; then
  for d in \
    "/mnt/c/Program Files (x86)/World of Warcraft/Interface/AddOns" \
    "/mnt/c/Program Files/World of Warcraft/Interface/AddOns" \
    /mnt/[c-h]/World\ of\ Warcraft/Interface/AddOns \
    /mnt/[c-h]/Games/World\ of\ Warcraft/Interface/AddOns \
    /mnt/[c-h]/Wow*/Interface/AddOns
  do
    [[ -d $d ]] && { ADDONS_DIR=$d; break; }
  done
fi
[[ -n $ADDONS_DIR ]] || die "could not find Interface/AddOns; set WOW_ADDONS=/mnt/.../Interface/AddOns"
[[ -d $ADDONS_DIR ]] || die "no such directory: $ADDONS_DIR"
ADDONS_DIR=$(cd -- "$ADDONS_DIR" && pwd -P)

printf 'repo:   %s\naddons: %s\n' "$REPO_DIR" "$ADDONS_DIR"

# --- helpers -----------------------------------------------------------------
win()      { wslpath -w -a -- "$1"; }
ps_quote() { local s=${1//\'/\'\'}; printf '%s' "$s"; }

WIN_ADDONS=$(wslpath -w -a -- "$ADDONS_DIR")
WIN_REPO=$(wslpath -w -a -- "$REPO_DIR")

# State of the entry in AddOns: MISSING | REAL | LINKED | OTHER <target>
link_state() {
  powershell.exe -NoProfile -NonInteractive -Command "
    \$p    = '$(ps_quote "$WIN_ADDONS\\$1")'
    \$want = '$(ps_quote "$WIN_REPO\\$1")'
    \$i = Get-Item -LiteralPath \$p -Force -ErrorAction SilentlyContinue
    if (-not \$i) { 'MISSING' }
    elseif (-not (\$i.Attributes -band [IO.FileAttributes]::ReparsePoint)) { 'REAL' }
    elseif (([string]\$i.Target).TrimEnd('\') -ieq \$want.TrimEnd('\')) { 'LINKED' }
    else { \$t = [string]\$i.Target; if (-not \$t) { \$t = '<unknown>' }; 'OTHER ' + \$t }" |
  tr -d '\r'
}

# Prints the junction target of a Windows path, or nothing if it's not a reparse point.
# Uses Get-Item (not Test-Path) so a *dangling* junction is still detected as a link.
reparse_target() {
  powershell.exe -NoProfile -NonInteractive -Command "
    \$i = Get-Item -LiteralPath '$(ps_quote "$1")' -Force -ErrorAction SilentlyContinue
    if (\$i -and (\$i.Attributes -band [IO.FileAttributes]::ReparsePoint)) { [string]\$i.Target }" \
    2>/dev/null | tr -d '\r\n'
}

do_link() {
  local name=$1 src="$REPO_DIR/$1" link="$ADDONS_DIR/$1" state got
  [[ -d $src ]] || die "no such folder in the repo: $name"
  [[ -n $(compgen -G "$src/$name.toc") ]] ||
    printf 'warn: %s/%s.toc missing — WoW will ignore that folder\n' "$name" "$name" >&2

  state=$(link_state "$name")
  case $state in
    LINKED)
      info "= $name (already linked)"; return 0 ;;
    OTHER*)
      # second opinion from WSL's own view of the reparse point
      got=$(readlink -f -- "$link" 2>/dev/null || true)
      if [[ -n $got && ${got,,} == "${src,,}" ]]; then
        info "= $name (already linked)"; return 0
      fi
      printf 'skip: %s is a junction to "%s", not to this repo\n' "$name" "${state#OTHER }" >&2
      return 0 ;;
    REAL)
      printf 'skip: %s in AddOns is a real folder, not a junction — rename/move it first\n' "$name" >&2
      return 0 ;;
    MISSING) ;;
    *) die "could not determine the state of $name (got: $state)" ;;
  esac

  powershell.exe -NoProfile -NonInteractive -Command "
    New-Item -ItemType Junction \`
      -Path ([WildcardPattern]::Escape('$(ps_quote "$WIN_ADDONS\\$name")')) \`
      -Target '$(ps_quote "$WIN_REPO\\$name")' | Out-Null" ||
    die "could not create junction for $name"
  info "+ $name -> $src"
}

do_unlink() {
  local name=$1 link="$ADDONS_DIR/$1" wlink
  if [[ ! -e $link && ! -L $link ]]; then info "- $name (not linked)"; return 0; fi
  wlink=$(win "$link")
  # .Delete() on a DirectoryInfo removes just the reparse point, never the contents.
  [[ -n $(reparse_target "$wlink") ]] ||
    die "$name in AddOns is a real directory — refusing to touch it"
  powershell.exe -NoProfile -NonInteractive -Command "
    (Get-Item -LiteralPath '$(ps_quote "$wlink")' -Force).Delete()" ||
    die "could not remove the junction for $name"
  info "- $name"
}

# --- pick addons: every subfolder of the repo that contains a .toc -----------
if [[ ${#NAMES[@]} -eq 0 ]]; then
  while IFS= read -r n; do NAMES+=("$n"); done < <(
    for d in "$REPO_DIR"/*/; do
      n=$(basename -- "$d")
      [[ $n == .* ]] && continue
      [[ -n $(compgen -G "$d*.toc") ]] && printf '%s\n' "$n"
    done
  )
fi
[[ ${#NAMES[@]} -gt 0 ]] || die "no addon folders (any dir containing a .toc) found in $REPO_DIR"

for n in "${NAMES[@]}"; do
  if [[ $MODE == link ]]; then do_link "$n"; else do_unlink "$n"; fi
done
