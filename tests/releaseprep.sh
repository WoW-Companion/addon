#!/bin/sh
# Runs scripts/release-prep.sh on a throwaway copy and checks the result.
set -eu
src=$(cd "$(dirname "$0")/.." && pwd)
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
mkdir -p "$d/scripts" "$d/changes" "$d/WoWCompanion/Locales" "$d/WoWCompanion_Digest"
cp "$src/scripts/release-prep.sh" "$d/scripts/"
cp "$src/WoWCompanion/WoWCompanion.toc" "$src/WoWCompanion/WhatsNew.lua" "$d/WoWCompanion/"
cp "$src/WoWCompanion/Locales/enUS.lua" "$d/WoWCompanion/Locales/"
cp "$src/WoWCompanion_Digest/WoWCompanion_Digest.toc" "$d/WoWCompanion_Digest/"
fail() { echo "releaseprep: $*" >&2; exit 1; }
old=$(sed -n 's/^## Version: *//p' "$d/WoWCompanion/WoWCompanion.toc")
if sh "$d/scripts/release-prep.sh" "$d" 2>/dev/null; then fail "ran with no fragments"; fi
printf -- '- Second "quoted" line.\n' > "$d/changes/ADDON-2.md"
printf -- '# note\n- First line.\n\n' > "$d/changes/ADDON-1.md"
sh "$d/scripts/release-prep.sh" "$d" >/dev/null || fail "failed with fragments"
new="${old%.*}.$(( ${old##*.} + 1 ))"; key=$(echo "$new" | tr . _)
grep -q "^## Version: $new\$" "$d/WoWCompanion/WoWCompanion.toc" || fail "TOC not bumped"
grep -q "^## Version: $new\$" "$d/WoWCompanion_Digest/WoWCompanion_Digest.toc" || fail "Digest TOC not bumped"
grep -q "^    WHATS_NEW_${key}_1 = \"First line.\",\$" "$d/WoWCompanion/Locales/enUS.lua" || fail "line 1 (id order)"
grep -q "^    WHATS_NEW_${key}_2 = \"Second \\\\\"quoted\\\\\" line.\",\$" "$d/WoWCompanion/Locales/enUS.lua" || fail "line 2"
grep -q "\[\"$new\"\] = { \"WHATS_NEW_${key}_1\", \"WHATS_NEW_${key}_2\" }," "$d/WoWCompanion/WhatsNew.lua" || fail "CHANGELOG"
[ -z "$(ls "$d/changes")" ] || fail "fragments not deleted"
# Three bullets in one fragment become three keys, "- " stripped.
printf -- '- One.\n- Two.\n- Three.\n' > "$d/changes/ADDON-4.md"
sh "$d/scripts/release-prep.sh" "$d" >/dev/null || fail "three bullets failed"
v=$(sed -n 's/^## Version: *//p' "$d/WoWCompanion/WoWCompanion.toc"); k=$(echo "$v" | tr . _)
[ "$(grep -c "^    WHATS_NEW_${k}_[0-9]* = " "$d/WoWCompanion/Locales/enUS.lua")" = 3 ] || fail "three bullets, three keys"
grep -q "^    WHATS_NEW_${k}_3 = \"Three.\",\$" "$d/WoWCompanion/Locales/enUS.lua" || fail "bullet dash not stripped"
# Mission ids and internal file names are stripped from What's-new lines.
printf -- '- Fixed a crash in Panel.lua (ADDON-12).\n- ADDON-189: Quests load faster.\n' > "$d/changes/ADDON-5.md"
sh "$d/scripts/release-prep.sh" "$d" >/dev/null 2>&1 || fail "strip run failed"
v=$(sed -n 's/^## Version: *//p' "$d/WoWCompanion/WoWCompanion.toc"); k=$(echo "$v" | tr . _)
grep -q "^    WHATS_NEW_${k}_1 = \"Fixed a crash in\",\$" "$d/WoWCompanion/Locales/enUS.lua" || fail "file name or id not stripped"
grep -q "^    WHATS_NEW_${k}_2 = \"Quests load faster.\",\$" "$d/WoWCompanion/Locales/enUS.lua" || fail "leading id not stripped"
grep -q "ADDON-\|Panel.lua" "$d/WoWCompanion/Locales/enUS.lua" && fail "id or file name left in the What's new"
# Both TOCs get the same version even when they disagreed; --check reports a mismatch and a stale What's new.
sed "s/^## Version:.*/## Version: 0.0.1/" "$d/WoWCompanion_Digest/WoWCompanion_Digest.toc" > "$d/t" && cat "$d/t" > "$d/WoWCompanion_Digest/WoWCompanion_Digest.toc"
sh "$d/scripts/release-prep.sh" --check "$d" >/dev/null 2>&1 && fail "--check accepted differing TOCs"
echo "- Again." > "$d/changes/ADDON-6.md"
sh "$d/scripts/release-prep.sh" "$d" >/dev/null || fail "run with differing TOCs failed"
a=$(sed -n 's/^## Version: *//p' "$d/WoWCompanion/WoWCompanion.toc"); b=$(sed -n 's/^## Version: *//p' "$d/WoWCompanion_Digest/WoWCompanion_Digest.toc")
[ "$a" = "$b" ] && [ "$a" != "$v" ] || fail "TOCs differ after release-prep ($a vs $b)"
sh "$d/scripts/release-prep.sh" --check "$d" >/dev/null 2>&1 || fail "--check rejected a consistent release"
sed "s/^## Version:.*/## Version: 9.9.9/" "$d/WoWCompanion/WoWCompanion.toc" > "$d/t" && cat "$d/t" > "$d/WoWCompanion/WoWCompanion.toc"
sh "$d/scripts/release-prep.sh" --check "$d" >/dev/null 2>&1 && fail "--check accepted a TOC ahead of What's new"
sed "s/^## Version:.*/## Version: $a/" "$d/WoWCompanion/WoWCompanion.toc" > "$d/t" && cat "$d/t" > "$d/WoWCompanion/WoWCompanion.toc"
BUMP=minor; export BUMP
echo "- Minor." > "$d/changes/ADDON-3.md"
sh "$d/scripts/release-prep.sh" "$d" >/dev/null || fail "minor failed"
grep -q "^## Version: ${old%%.*}.$(( $(echo "$old" | cut -d. -f2) + 1 )).0\$" "$d/WoWCompanion/WoWCompanion.toc" || fail "minor bump"
echo "releaseprep: ok"
