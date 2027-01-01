#!/bin/bash
# join.sh <name> <tip> [text]: brings the state of a Chennai branch onto the branch checked out here (next/chennai), as one commit.
#
#   bash tools/chennai/join.sh map next/chn-map
#
# R137 came as one squashed commit, so an ordinary merge has no common ground and shows false conflicts. Here the branches are merged
# with each other where they were made (on 68681b78, real history), and only the difference to what was joined before is laid over HEAD:
#   old = the branches' own merge at the last join (line "Chennai-state:" of the newest join commit; at first 68681b78)
#   new = old merged with <tip>;   HEAD's next tree = three-way merge of old -> new and old -> HEAD.
# Run it again with a later tip and only what is new comes in; mendings made on next/chennai in between stay.
# Conflicts: it stops, names the files and leaves everything as it was. Put the mended whole files under $FIX/<stage>/<path>
# (stage: branches or main, as it says) and run it again.
set -e
NAME=$1; TIP=$(git rev-parse --verify "$2^{commit}"); TEXT=${3:-"The state of $2"}; START=68681b78
FIX=${FIX:-/c/w/appdata/chn-join/work/fix}; ME=(-c user.name=gj94 -c user.email=30393864+gj94@users.noreply.github.com)
[ -z "$(git status --porcelain)" ] || { echo "The working tree is not clean."; exit 1; }
OLD=$(git log -1 --grep='^Chennai-state: ' --format='%(trailers:key=Chennai-state,valueonly)' | head -1); OLD=$(git rev-parse --verify "${OLD:-$START}^{commit}")
git merge-base --is-ancestor $TIP $OLD && { echo "$NAME: $(git rev-parse --short $TIP) is in already."; exit 0; }
merged() { # stage, arguments of merge-tree -> prints a tree, or stops at conflicts nobody has mended
	local stage=$1 out tree idx f bad=0; shift
	out=$(git merge-tree --write-tree --name-only --no-messages "$@") && { echo "$out" | head -1; return 0; }
	tree=$(echo "$out" | head -1); idx=$(mktemp); GIT_INDEX_FILE=$idx git read-tree $tree
	while read -r f; do [ -z "$f" ] && continue
		if [ -f "$FIX/$stage/$f" ]; then GIT_INDEX_FILE=$idx git update-index --add --cacheinfo 100644,$(git hash-object -w "$FIX/$stage/$f"),"$f"
		else echo "CONFLICT ($stage): $f   (with marks: git show $tree:$f)" >&2; bad=1; fi
	done < <(echo "$out" | sed 1d | sort -u)
	[ $bad = 0 ] || { rm -f $idx; return 1; }
	GIT_INDEX_FILE=$idx git write-tree; rm -f $idx
}
if git merge-base --is-ancestor $OLD $TIP; then NEW=$TIP
else T=$(merged branches $OLD $TIP); NEW=$(git "${ME[@]}" commit-tree $T -p $OLD -p $TIP -m "Chennai branches together: $NAME $(git rev-parse --short $TIP)"); fi
T=$(merged main --merge-base=$OLD HEAD $NEW)
git update-ref refs/chennai/state $NEW   # (keeps the merged state from being tidied away)
C=$(git "${ME[@]}" commit-tree $T -p HEAD -F - <<M
Into Chennai: $NAME

$TEXT
Source: $(git rev-parse --short=10 $TIP) ($(git log -1 --format=%s $TIP))

Chennai-state: $NEW
Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>
M
)
git merge --ff-only -q $C; git log -1 --stat --format='%h %s' | sed -n '1p;$p'
