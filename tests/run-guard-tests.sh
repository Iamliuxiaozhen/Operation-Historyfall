#!/bin/sh
# run-guard-tests.sh - replay the incident shape against the installed guards.
#
# Every case builds a throwaway repository under a temp directory, installs
# the guards, and asserts whether the operation is refused or allowed.
# Nothing here touches a real repository.
set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root="$here/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

pass=0
fail=0

report() {
  case "$1" in
    ok) pass=$((pass + 1)); printf '  ok    %s\n' "$2" ;;
    *)  fail=$((fail + 1)); printf '  FAIL  %s\n        %s\n' "$2" "$3" ;;
  esac
}

# A repository with published history plus a merge commit, and a clone of it.
# The clone has the guards installed and signing off (no key needed in tests).
make_pair() {
  base="$work/$1"
  mkdir -p "$base"
  git init -q "$base/origin"
  (
    cd "$base/origin" || exit 1
    git config user.name T; git config user.email t@e.x
    git config commit.gpgsign false
    i=1
    while [ "$i" -le 6 ]; do
      printf '%s\n' "$i" > "f$i"; git add "f$i"
      git commit -qm "published-$i" -s
      i=$((i + 1))
    done
    git checkout -qb side
    printf 's\n' > s; git add s; git commit -qm "side-1" -s
    git checkout -q main
    git merge -q --no-ff -m "Merge branch 'side'" side
    git branch -M main
  )
  git clone -q "$base/origin" "$base/work"
  (
    cd "$base/work" || exit 1
    git config user.name T; git config user.email t@e.x
    git config commit.gpgsign false
  )
  "$root/tools/install-guards.sh" "$base/work" >/dev/null
  printf '%s' "$base/work"
}

echo "pre-rebase: a rebase spanning published commits"
repo=$(make_pair pre1)
(
  cd "$repo" || exit 1
  printf 'l\n' > loc; git add loc; git commit -qm "local-only" -s
  if git rebase --exec 'true' HEAD~3 >/dev/null 2>&1; then printf 'ALLOWED'; else printf 'REFUSED'; fi
) > "$work/out1"
if [ "$(cat "$work/out1")" = "REFUSED" ]; then
  report ok "refused when it would rewrite published commits"
else
  report fail "refused when it would rewrite published commits" "the rebase was allowed"
fi

echo "pre-rebase: a rebase of unpublished commits only"
repo=$(make_pair pre2)
(
  cd "$repo" || exit 1
  printf 'l\n' > loc; git add loc; git commit -qm "local-only" -s
  printf 'm\n' > loc2; git add loc2; git commit -qm "local-only-2" -s
  if git rebase --exec 'true' origin/main >/dev/null 2>&1; then printf 'ALLOWED'; else printf 'REFUSED'; fi
) > "$work/out2"
if [ "$(cat "$work/out2")" = "ALLOWED" ]; then
  report ok "allowed when it only rewrites local commits"
else
  report fail "allowed when it only rewrites local commits" "the rebase was refused"
fi

echo "reference-transaction: reset --hard over published commits"
repo=$(make_pair rt1)
(
  cd "$repo" || exit 1
  if git reset --hard HEAD~3 >/dev/null 2>&1; then printf 'ALLOWED'; else printf 'REFUSED'; fi
) > "$work/out3"
if [ "$(cat "$work/out3")" = "REFUSED" ]; then
  report ok "refused"
else
  report fail "refused" "the reset was allowed"
fi

echo "reference-transaction: deleting a backup branch"
repo=$(make_pair rt2)
(
  cd "$repo" || exit 1
  git branch backup/keep
  if git branch -D backup/keep >/dev/null 2>&1; then printf 'ALLOWED'; else printf 'REFUSED'; fi
) > "$work/out4"
if [ "$(cat "$work/out4")" = "REFUSED" ]; then
  report ok "refused"
else
  report fail "refused" "the branch was deleted"
fi

echo "reference-transaction: deletion with the documented escape"
repo=$(make_pair rt4)
(
  cd "$repo" || exit 1
  git branch backup/keep
  if ALLOW_REF_DELETE=1 git branch -D backup/keep >/dev/null 2>&1; then printf 'ALLOWED'; else printf 'REFUSED'; fi
) > "$work/out4b"
if [ "$(cat "$work/out4b")" = "ALLOWED" ]; then
  report ok "deletion proceeds when ALLOW_REF_DELETE=1"
else
  report fail "deletion proceeds when ALLOW_REF_DELETE=1" "the escape did not work; the guard has become a trap"
fi

echo "reference-transaction: an ordinary fast-forward commit"
repo=$(make_pair rt3)
(
  cd "$repo" || exit 1
  printf 'n\n' > new; git add new
  if git commit -qm "ordinary-commit" -s >/dev/null 2>&1; then printf 'ALLOWED'; else printf 'REFUSED'; fi
) > "$work/out5"
if [ "$(cat "$work/out5")" = "ALLOWED" ]; then
  report ok "allowed"
else
  report fail "allowed" "a plain commit was refused"
fi

echo "pre-commit: signing disabled inline"
repo=$(make_pair pc1)
(
  cd "$repo" || exit 1
  printf 'x\n' > x; git add x
  if git -c commit.gpgsign=false commit -qm "no-sign" -s >/dev/null 2>&1; then printf 'ALLOWED'; else printf 'REFUSED'; fi
) > "$work/out6"
if [ "$(cat "$work/out6")" = "REFUSED" ]; then
  report ok "refused"
else
  report fail "refused" "the commit was created unsigned"
fi

echo "commit-msg: a message without a sign-off trailer"
repo=$(make_pair pc2)
(
  cd "$repo" || exit 1
  printf 'x\n' > x; git add x
  if git commit -qm "no-trailer" >/dev/null 2>&1; then printf 'ALLOWED'; else printf 'REFUSED'; fi
) > "$work/out7"
if [ "$(cat "$work/out7")" = "REFUSED" ]; then
  report ok "refused"
else
  report fail "refused" "the commit landed without a trailer"
fi

echo "commit-msg: a message with a sign-off trailer"
repo=$(make_pair pc3)
(
  cd "$repo" || exit 1
  printf 'x\n' > x; git add x
  if git commit -qm "with-trailer" -s >/dev/null 2>&1; then printf 'ALLOWED'; else printf 'REFUSED'; fi
) > "$work/out8"
if [ "$(cat "$work/out8")" = "ALLOWED" ]; then
  report ok "allowed"
else
  report fail "allowed" "a signed-off commit was refused"
fi

echo
printf 'passed %s, failed %s\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
