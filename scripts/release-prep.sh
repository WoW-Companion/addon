#!/bin/sh
# Release prep: folds changes/*.md into one release. Bumps the TOC ## Version (both TOCs), adds that version's
# What's-new lines (Locales/enUS.lua WHATS_NEW_<v>_<n>) and CHANGELOG entry (WhatsNew.lua), deletes the fragments.
# Mission ids (ABC-123) and internal file names (Panel.lua) are stripped from the What's-new lines, with a warning.
# Usage: scripts/release-prep.sh [root]      BUMP=patch (default) | minor
#        scripts/release-prep.sh --check [root]   only checks both TOCs carry the same ## Version and that it is
#                                                 the newest What's-new entry; changes nothing, never run by make verify.
# Commit the result with the trailer "Release-Prep: true". Refuses when there are no fragments.
set -eu
checkonly=0
if [ "${1:-}" = "--check" ]; then checkonly=1; shift; fi
root="${1:-$(dirname "$0")/..}"
cd "$root"
if [ "$checkonly" = 1 ]; then
  a=$(sed -n 's/^## Version: *//p' WoWCompanion/WoWCompanion.toc | tr -d '\r')
  b=$(sed -n 's/^## Version: *//p' WoWCompanion_Digest/WoWCompanion_Digest.toc | tr -d '\r')
  n=$(sed -n 's/^ *\["\([0-9][0-9.]*\)"\] = .*/\1/p' WoWCompanion/WhatsNew.lua | head -1)
  [ "$a" = "$b" ] || { echo "release-prep: the TOCs disagree on ## Version ($a vs $b)" >&2; exit 1; }
  [ "$a" = "$n" ] || { echo "release-prep: ## Version $a is not the newest What's-new entry ($n)" >&2; exit 1; }
  echo "release-prep: check ok ($a)"
  exit 0
fi
toc=WoWCompanion/WoWCompanion.toc
bump="${BUMP:-patch}"
set -- $(ls changes/*.md 2>/dev/null | LC_ALL=C sort) || true
[ "$#" -gt 0 ] && [ -f "$1" ] || { echo "release-prep: no changes/*.md fragments; nothing to release" >&2; exit 1; }
old=$(sed -n 's/^## Version: *//p' "$toc" | tr -d '\r')
case "$old" in [0-9]*.[0-9]*.[0-9]*) ;; *) echo "release-prep: bad ## Version '$old'" >&2; exit 1 ;; esac
major=${old%%.*}; rest=${old#*.}; minor=${rest%%.*}; patch=${rest#*.}
case "$bump" in
  patch) new="$major.$minor.$((patch + 1))" ;;
  minor) new="$major.$((minor + 1)).0" ;;
  *) echo "release-prep: BUMP must be patch or minor" >&2; exit 1 ;;
esac
key=$(echo "$new" | tr . _)
lines=$(mktemp); keys=$(mktemp); trap 'rm -f "$lines" "$keys"' EXIT
# Each non-blank line not starting with '#' is one player-facing line; a leading "- " is dropped.
# Player protection: mission ids and internal file names never reach a player, so they are cut here.
strip() {
  sed -E -e 's/[[:space:]]*\([A-Z][A-Z0-9]*-[0-9]+\)//g' \
    -e 's/(^|[[:space:]])[A-Za-z0-9_./-]+\.(lua|toc|md|sh|xml|json|ya?ml|txt|zip|tga|blp|ogg)[:,;.]?([[:space:]]|$)/\1\3/g' \
    -e 's/(^|[[:space:]])[A-Z][A-Z0-9]*-[0-9]+[:,;.]?([[:space:]]|$)/\1\2/g' \
    -e 's/(^|[[:space:]])[A-Z][A-Z0-9]*-[0-9]+[:,;.]?([[:space:]]|$)/\1\2/g' \
    -e 's/[[:space:]]+/ /g' -e 's/^ //' -e 's/ $//' -e 's/ ([,;.])/\1/g'
}
for f in "$@"; do
  sed -e 's/\r$//' -e '/^[[:space:]]*$/d' -e '/^#/d' -e 's/^- *//' "$f" > "$keys.raw"
  strip < "$keys.raw" | sed '/^$/d' > "$keys.cut"
  if ! cmp -s "$keys.raw" "$keys.cut"; then echo "release-prep: warning: $f: stripped a mission id or file name from a What's-new line" >&2; fi
  cat "$keys.cut" >> "$lines"
done
rm -f "$keys.raw" "$keys.cut"
[ -s "$lines" ] || { echo "release-prep: the fragments hold no What's-new lines" >&2; exit 1; }
n=0
: > "$keys"
while IFS= read -r line; do
  n=$((n + 1))
  esc=$(printf '%s' "$line" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')
  printf '    WHATS_NEW_%s_%s = "%s",\n' "$key" "$n" "$esc" >> "$keys.l"
  printf '"WHATS_NEW_%s_%s", ' "$key" "$n" >> "$keys"
done < "$lines"
list=$(sed 's/, $//' "$keys")
# enUS.lua: insert after the last existing WHATS_NEW line.
last=$(grep -n 'WHATS_NEW_[0-9_]* *=' WoWCompanion/Locales/enUS.lua | tail -1 | cut -d: -f1)
sed "${last}r $keys.l" WoWCompanion/Locales/enUS.lua > "$keys.e" && cat "$keys.e" > WoWCompanion/Locales/enUS.lua
# WhatsNew.lua: newest version first.
sed "/^WC.CHANGELOG = {/a\\
    [\"$new\"] = { $list }," WoWCompanion/WhatsNew.lua > "$keys.w" && cat "$keys.w" > WoWCompanion/WhatsNew.lua
rm -f "$keys.l" "$keys.e" "$keys.w"
for t in WoWCompanion/WoWCompanion.toc WoWCompanion_Digest/WoWCompanion_Digest.toc; do
  sed "s/^## Version:.*/## Version: $new/" "$t" > "$keys.t" && cat "$keys.t" > "$t"
done
rm -f "$keys.t"
rm -f "$@"
echo "release-prep: $old -> $new ($n line(s))"
