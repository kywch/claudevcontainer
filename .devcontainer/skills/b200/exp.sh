#!/usr/bin/env bash
# Generic experiment-tree helper. Runs ON the GPU host, fed through stdin after an
# optional project hooks file (which may also override the host variables below):
#   cat [<repo-or-subproject>/.exp/hooks.sh] exp.sh | ssh <host> bash -s -- <cmd> [args]
# Commands:
#   create NAME BASE                 hardlink copy of BASE (a tree root) into $E/NAME/tree
#   launchers NAME OLD_TREE OLD_TAG NEW_TAG
#                                    copy OLD_TAG launchers from OLD_TREE/$LAUNCHER_DIR into
#                                    $E/NAME as NEW_TAG, re-pointed; fails on leftover refs
#   verify NAME [ARGS...]            project checks + links leaving the tree + files not shared with base
#   status                           lock holder, waiting chains, live runs, VRAM hold
# Project hooks (all optional; see SKILL.md "Project hooks"):
#   EXCLUDES=() NOT_SHARED_EXCLUDES=() LINK_EXCLUDES=() LAUNCHER_DIR LEFTOVER_RE
#   hook_base_check BASE | hook_post_create TREE | hook_verify TREE ARGS... | hook_live_runs
# Never touches the GPU lock, running jobs, or other trees.
set -euo pipefail
R=${R:-/NHNHOME/WORKSPACE/26motir001_F}
E=${E:-$R/exp}
LOCK=${LOCK:-$R/.b200-gpu.lock}
HOLD_PID=${HOLD_PID:-$R/.vram-hold.pid}
EXCLUDES=("${EXCLUDES[@]-}" __pycache__/)
NOT_SHARED_EXCLUDES=("${NOT_SHARED_EXCLUDES[@]-}" '*/__pycache__/*')
LINK_EXCLUDES=("${LINK_EXCLUDES[@]-}")
LAUNCHER_DIR=${LAUNCHER_DIR:-.}
has() { declare -F "$1" >/dev/null; }
notpaths() { for p in "$@"; do [ -z "$p" ] || printf '! -path %q ' "$p"; done; }
cmd=${1:?cmd}; shift

case $cmd in
create)
  name=${1:?name}; base=$(readlink -f "${2:?base tree root}")
  H=$E/$name; T=$H/tree
  ! has hook_base_check || hook_base_check "$base"
  test ! -e "$H" || { echo "exists: $H" >&2; exit 1; }
  mkdir -p "$H"; s=$(date +%s)
  # --link-dest across filesystems silently does a full copy
  [ "$(stat -c %d "$base")" = "$(stat -c %d "$H")" ] \
    || { rmdir "$H"; echo "base and $E are on different filesystems" >&2; exit 1; }
  ex=(); for x in "${EXCLUDES[@]}"; do [ -z "$x" ] || ex+=(--exclude="$x"); done
  rsync -a --link-dest="$base" "${ex[@]}" "$base/" "$T/"
  ! has hook_post_create || hook_post_create "$T"
  printf '{"name":"%s","base":"%s","created":"%s","copy_secs":%d}\n' \
    "$name" "$base" "$(date -u +%FT%TZ)" $(( $(date +%s) - s )) > "$H/exp.json"
  echo "created $T in $(( $(date +%s) - s ))s"
  ;;
launchers)
  name=${1:?name}; oldtree=$(readlink -f "${2:?old tree root}"); old=${3:?old tag}; new=${4:?new tag}
  H=$E/$name; T=$H/tree; src=$(readlink -f "$oldtree/$LAUNCHER_DIR"); ou=${old//-/_}; nu=${new//-/_}
  n=0
  for f in "$src/$ou"_*.sh; do
    [ -e "$f" ] || continue; g=$H/$nu${f##*/"$ou"}
    test ! -e "$g" || { echo "exists: $g" >&2; exit 1; }
    sed -e "s#$src#$H#g" -e "s#$oldtree#$T#g" -e "s#\$R/${oldtree##*/}#$T#g" \
        -e "s#$old#$new#g" -e "s#$ou#$nu#g" "$f" > "$g"; n=$((n+1))
  done
  [ "$n" -gt 0 ] || { echo "no launchers $src/${ou}_*.sh" >&2; exit 1; }
  # Drop new-tag hits first: the old tag may be a prefix of the new one.
  if sed -e "s#$new##g" -e "s#$nu##g" "$H/$nu"_*.sh | grep -nE "${oldtree##*/}|$old|$ou${LEFTOVER_RE:+|$LEFTOVER_RE}"; then
    echo "^ leftover old refs: fix" >&2; exit 1; fi
  echo "launchers ok ($n)"
  ;;
verify)
  name=${1:?name}; shift; H=$E/$name; T=$H/tree
  base=$(sed -n 's/.*"base": *"\([^"]*\)".*/\1/p' "$H/exp.json")  # tolerate json.dump spacing
  ! has hook_verify || (cd "$T" && hook_verify "$T" "$@")
  echo "absolute links leaving this tree:"
  eval "find \"\$T\" -xdev -type l -lname '/*' ! -lname \"\$T/*\" $(notpaths "${LINK_EXCLUDES[@]}") -printf '%h -> %l\n'" \
    | sed "s#^$T/##; s#/[^/]*\$##" | sort | uniq -c | head -20
  echo "files not shared with base (overlays/new):"
  eval "find \"\$T\" -xdev -type f -links 1 $(notpaths "${NOT_SHARED_EXCLUDES[@]}") -printf '  %P\n'" | head -50
  [ -d "$base" ] || echo "WARN base $base is gone; link counts no longer mean anything"
  ;;
status)
  echo "== lock holder / waiters ($LOCK)"
  for p in $(pgrep -f "^flock $LOCK" || true); do
    kid=$(pgrep -P "$p" | head -1 || true)
    echo "  flock $p parent=$(ps -o ppid= -p "$p" | tr -d ' ') $([ -n "$kid" ] && echo RUNNING || echo waiting) cwd=$(readlink /proc/"$p"/cwd) $(tr '\0' ' ' < /proc/"$p"/cmdline | cut -c1-200)"
  done
  echo "== chains (items in order)"
  for c in $(pgrep -f "^bash -c .*flock $LOCK" || true); do
    echo "  chain $c: $(tr '\0' ' ' < /proc/"$c"/cmdline | grep -oE "flock $LOCK [^;>&]*" | sed "s#flock $LOCK ##" | tr '\n' '|')"
  done
  echo "== live runs"; ! has hook_live_runs || hook_live_runs
  hp=$(cat "$HOLD_PID" 2>/dev/null || true)
  echo "== vram hold pid ${hp:-none} alive=$([ -n "$hp" ] && kill -0 "$hp" 2>/dev/null && echo y || echo n)"
  ;;
*) echo "unknown cmd $cmd" >&2; exit 2 ;;
esac
