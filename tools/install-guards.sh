#!/bin/sh
# install-guards.sh - copy the ref and commit guards into a repository.
#
#   ./tools/install-guards.sh /path/to/repo        # install
#   ./tools/install-guards.sh --check /path/to/repo
#
# The hooks are plain POSIX sh with no dependencies beyond git. They are
# installed into .git/hooks, which git never commits and never overwrites
# silently; --check reports what is currently in place.
set -eu

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
hooks="$here/../hooks"

check=0
if [ "${1:-}" = "--check" ]; then
  check=1
  shift
fi

repo="${1:-}"
[ -n "$repo" ] || { printf 'usage: %s [--check] <repo>\n' "$0" >&2; exit 2; }
[ -d "$repo/.git" ] || { printf '%s is not a git repository\n' "$repo" >&2; exit 2; }

hooks_dir=$(git -C "$repo" rev-parse --git-path hooks)
case "$hooks_dir" in
  /*) ;;
  *) hooks_dir="$repo/$hooks_dir" ;;
esac
mkdir -p "$hooks_dir"

for h in pre-rebase reference-transaction pre-commit commit-msg post-commit; do
  src="$hooks/$h"
  dst="$hooks_dir/$h"
  [ -f "$src" ] || { printf 'missing source hook: %s\n' "$src" >&2; exit 1; }

  if [ "$check" -eq 1 ]; then
    if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
      printf 'ok       %s\n' "$h"
    elif [ -f "$dst" ]; then
      printf 'DIFFERS  %s (local edits present)\n' "$h"
    else
      printf 'MISSING  %s\n' "$h"
    fi
    continue
  fi

  if [ -f "$dst" ] && ! cmp -s "$src" "$dst"; then
    backup="$dst.pre-guard.$(date +%Y%m%d%H%M%S)"
    cp "$dst" "$backup"
    printf 'note     %s existed and differed; kept a copy at %s\n' "$h" "$backup"
  fi
  cp "$src" "$dst"
  chmod +x "$dst"
  printf 'installed %s\n' "$h"
done

[ "$check" -eq 1 ] && exit 0
printf '\nInstalled. Verify with: %s --check %s\n' "$0" "$repo"
