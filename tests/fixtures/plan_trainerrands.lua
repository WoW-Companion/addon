-- A turn-in, a class-train errand and a profession errand, the last two with no map spot (Thunder Bluff).
WoWCompanionPlan = {
  schema = "1.7", generated = 1795363809,
  characters = {
    ["Thrall"] = {
      steps = {
        { n = 1, kind = "turnin", questID = 30, quest = "In Nightmares", label = "Turn in In Nightmares to Tarn", map = 7001, x = 40, y = 40 },
        { n = 2, kind = "errand", questID = 0, label = "Train now at your class trainer", map = 7001, x = -1.0, y = -1.0, place = "Thunder Bluff", errand = "train" },
        { n = 3, kind = "errand", questID = 0, label = "Train now at your class trainer", map = 7001, x = -1.0, y = -1.0, errand = "profession" },
      },
      errands = { { n = 2, kind = "train", label = "Train now at your class trainer", map = 7001, npc = "Class trainer" }, { n = 3, kind = "profession", label = "Learn Cured Heavy Hide", map = 7001, npc = "Tarn" } },
    },
  },
}
