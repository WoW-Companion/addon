-- A schema 1.7 plan: the same steps, no areas (an older app).
WoWCompanionPlan = {
  schema = "1.7", generated = 1795363811,
  characters = {
    ["Thrall"] = {
      steps = {
        { n = 1, kind = "pickup", questID = 101, quest = "Tigers", label = "Pick up Tigers", map = 7001, x = 20.0, y = 20.0, area = "A" },
        { n = 2, kind = "objective", questID = 101, quest = "Tigers", label = "Kill 8 tigers", map = 7001, x = 24.0, y = 18.0, area = "A" },
        { n = 3, kind = "objective", questID = 102, quest = "Raptors", label = "Kill 6 raptors", map = 7001, x = 22.0, y = 24.0, area = "A" },
        { n = 4, kind = "turnin", questID = 101, quest = "Tigers", label = "Turn in Tigers", map = 7001, x = 20.0, y = 21.0, area = "A" },
        { n = 5, kind = "objective", questID = 201, quest = "Ruins", label = "Explore ruins", map = 7001, x = 50.0, y = 40.0, area = "B" },
        { n = 6, kind = "objective", questID = 301, quest = "Trolls", label = "Kill 10 trolls", map = 7001, x = 70.0, y = 30.0, area = "C" },
        { n = 7, kind = "turnin", questID = 301, quest = "Trolls", label = "Turn in Trolls", map = 7001, x = 80.0, y = 80.0, area = "D" },
      },
    },
  },
}
