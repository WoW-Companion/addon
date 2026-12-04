-- A schema 1.8 plan: area A joins two hunts far apart (naga kills, a book); area B is a later stop.
WoWCompanionPlan = {
  schema = "1.8", generated = 1795363811,
  characters = {
    ["Thrall"] = {
      steps = {
        { n = 1, kind = "objective", questID = 6143, quest = "Naga", label = "Kill naga", map = 7001, x = 34.0, y = 21.0, area = "A" },
        { n = 2, kind = "objective", questID = 6143, quest = "Naga", label = "Kill more naga", map = 7001, x = 32.0, y = 23.0, area = "A" },
        { n = 3, kind = "objective", questID = 6027, quest = "Book", label = "Collect Book", map = 7001, x = 28.2, y = 6.7, area = "A" },
        { n = 4, kind = "objective", questID = 301, quest = "Trolls", label = "Kill trolls", map = 7001, x = 70.0, y = 30.0, area = "B" },
      },
      areas = {
        { id = "A", name = "Statue", map = 7001, x = 32.8, y = 17.9, radius = 400, eta = 12, travel = "start here",
          tasks = {
            { kind = "hunt", label = "Kill naga", questIDs = { 6143 }, n = 7, x = 33.0, y = 22.0, radius = 120 },
            { kind = "hunt", label = "Collect Book", questIDs = { 6027 }, n = 1, x = 28.2, y = 6.7, radius = 60 },
          } },
        { id = "B", name = "Troll Camp", map = 7001, x = 70.0, y = 30.0, radius = 300, eta = 10,
          tasks = { { kind = "hunt", label = "Kill trolls", questIDs = { 301 }, n = 10, x = 70.0, y = 30.0, radius = 200 } } },
      },
    },
  },
}
