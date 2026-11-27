#!/bin/sh
# Builds a copy of qt-port without the files that are only for working on this
# port (qt/PLAN.md, qt/PROGRESS.md, qt/upstream/ and CLAUDE.md), for a pull
# request to qmk/qmk_toolbox from the company fork. Re-runnable: the same input
# gives the same commits (authors, committers and dates are kept), so pushing a
# newer copy over an older one is a fast-forward.
#
# usage: make-upstream-copy.sh <source repo> <work dir>
#
# <work dir> is deleted and recreated; it must not exist yet, or be a copy made
# by this script from the same <source repo>. The result is the branch
# upstream-qt-port in <work dir>, e.g.:
#   git -C <work dir> push https://github.com/dimitrix-llc/qmk_toolbox.git upstream-qt-port:refs/heads/qt-port
set -eu

if [ $# -ne 2 ]; then
  echo "usage: $0 <source repo> <work dir>" >&2
  exit 2
fi
SRC=$(cd "$1" && pwd -P)
WORK=$2

if [ -e "$WORK" ]; then
  work_abs=$(cd "$WORK" && pwd -P)
  if [ "$work_abs" = "$SRC" ] || [ "$(git -C "$WORK" config --get remote.origin.url 2>/dev/null)" != "$SRC" ]; then
    echo "$WORK exists and is not a copy of $SRC made by this script; not deleting it" >&2
    exit 1
  fi
  rm -rf "$WORK"
fi

git clone --quiet --no-local "$SRC" "$WORK"
cd "$WORK"
git checkout --quiet -B upstream-qt-port origin/qt-port
git branch --quiet -f master origin/master

# Index-only rewrite (no checkout), so text=auto cannot touch line endings.
index_filter='
set -e
git rm -r -q --cached --ignore-unmatch qt/PLAN.md qt/PROGRESS.md qt/upstream CLAUDE.md
if git cat-file -e :qt/README.md 2>/dev/null; then
  blob=$(git cat-file blob :qt/README.md \
    | perl -0pe "s/Design decisions are in \\[PLAN\\.md\\][^\\n]*\\n\\n//" \
    | git hash-object -w --no-filters --stdin)
  if git cat-file blob "$blob" | grep -q -E "PLAN\.md|PROGRESS\.md"; then
    echo "qt/README.md still mentions PLAN.md or PROGRESS.md" >&2
    exit 1
  fi
  git update-index --cacheinfo "100644,$blob,qt/README.md"
fi
'

msg_filter='sed -e "/^- PLAN\.md and PROGRESS\.md track the remaining steps$/d" -e "/^- CLAUDE\.md: the CI job and the qt\/ side of bootloader changes$/d"'

FILTER_BRANCH_SQUELCH_WARNING=1 git filter-branch -f --prune-empty \
  --index-filter "$index_filter" \
  --msg-filter "$msg_filter" \
  -- master..upstream-qt-port

git for-each-ref --format='%(refname)' refs/original | xargs -n1 git update-ref -d

echo "upstream-qt-port in $WORK: $(git rev-parse --short HEAD), $(git rev-list --count master..HEAD) commits on top of master"
