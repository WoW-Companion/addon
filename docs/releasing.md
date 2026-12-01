# Changes and releases

**A normal change never edits the TOC `## Version`, the What's-new lines (`WHATS_NEW_*` in
`WoWCompanion/Locales/enUS.lua`), the `WC.CHANGELOG` table in `WoWCompanion/WhatsNew.lua`, or any CHANGELOG.**
Two branches that bump the version conflict; fragments never do.

## A change

Add `changes/<MISSION-ID>.md` with its player-facing What's-new lines: one change per line, each a bullet
(`- text`), plain words for a player, no `/reload` advice. Blank lines and lines starting with `#` are ignored.
Each bullet becomes its own What's-new line, shown with a bullet mark and a hanging indent. A purely internal
change adds no fragment.

Writing advice (a warning, never a failure): keep a bullet to about 100 characters and split a long change into
several bullets. `scripts/check-changes.sh` (in `make verify`) prints a warning for a line that is not a bullet or
is over 100 characters, naming the file and line. Mission ids and file names do not belong in a What's-new line;
release-prep cuts them out anyway.

`make verify` runs `scripts/check-changes.sh`, which fails a branch whose commits change the version or What's
new outside a release-prep commit, with "use changes/<ID>.md".

## A release

`make release-prep` (a maintainer, once, on main or a release branch) reads `changes/*.md` in id order, bumps
`## Version` in both TOCs to the next patch (`BUMP=minor make release-prep` for a minor), adds the
`WHATS_NEW_<version>_<n>` lines and the `WC.CHANGELOG` entry, and deletes the fragments. It refuses when there
are none. Commit the result with the trailer `Release-Prep: true` in the message (a commit that deletes a
`changes/*.md` file also counts). `release.yml` publishes when the TOC version changes on main.

Versions belong to release-prep alone: it writes the same `## Version` into
`WoWCompanion/WoWCompanion.toc` and `WoWCompanion_Digest/WoWCompanion_Digest.toc` and uses it as the What's-new
key. `make verify` does not compare the two TOC versions or the newest What's-new entry. To check a release
commit, run `scripts/release-prep.sh --check`: it fails when the TOCs disagree or the version is not the newest
What's-new entry. It changes nothing.

Release-prep also cuts mission ids (`ABC-123`) and file names (`Panel.lua`) out of the What's-new lines, with a
warning, so they never reach a player.
