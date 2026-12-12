-- A pinned copy of the NAMES upstream's deprecations.lua lists (names only, no upstream code), read by the
-- report-only deprecation watch in tests/run.lua. A name is the path below LibQuestieDB ("Quest.disabledByQuest",
-- "RequireContract"). Upstream's list is empty at the pinned release: its entries are commented examples. Update
-- `pinned` and `names` when the questie-upstream-change issue reports a change to that list.
return {
    pinned = "v1.1.13",
    names = {},
}
