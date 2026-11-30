-- A schema 1.8 plan: five areas on one map (north camp, hills, troll camp, a port, an outpost).
WoWCompanionPlan = {
  schema = "1.8", generated = 1795363811,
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
      areas = {
        { id = "A", name = "North Camp", map = 7001, x = 21.0, y = 21.0, radius = 400, eta = 12, travel = "start here",
          tasks = {
            { kind = "pickup", label = "Pick up Tigers", questIDs = { 101 }, n = 1 },
            { kind = "hunt", label = "Kill 8 tigers", questIDs = { 101 }, n = 8, x = 24.0, y = 18.0, radius = 250 },
            { kind = "hunt", label = "Kill 6 raptors", questIDs = { 102 }, n = 6, x = 22.0, y = 24.0, radius = 250 },
            { kind = "turnin", label = "Turn in Tigers", questIDs = { 101 }, n = 1 },
          } },
        { id = "B", name = "The Hills", map = 7001, x = 50.0, y = 40.0, radius = 150, eta = 8, travel = "2 min walk",
          tasks = { { kind = "hunt", label = "Explore ruins", questIDs = { 201 }, n = 1, x = 50.0, y = 40.0, radius = 150 } } },
        { id = "C", name = "Troll Camp", map = 7001, x = 70.0, y = 30.0, radius = 300, eta = 10,
          tasks = { { kind = "hunt", label = "Kill 10 trolls", questIDs = { 301 }, n = 10, x = 70.0, y = 30.0, radius = 200 } } },
        { id = "D", name = "Booty Bay", map = 7001, x = 80.0, y = 80.0, radius = 250, eta = 5, travel = "boat out",
          tasks = { { kind = "turnin", label = "Turn in Trolls", questIDs = { 301 }, n = 1 },
                    { kind = "errand", label = "Restock", questIDs = {}, n = 1 } } },
        { id = "E", name = "The Outpost", map = 7001, x = 90.0, y = 10.0, radius = 200, eta = 6, travel = "walk ~820 yd",
          tasks = { { kind = "hunt", label = "Kill 4 scouts", questIDs = { 401 }, n = 4, x = 90.0, y = 10.0, radius = 150 },
                    { kind = "turnin", label = "Turn in Scouts", questIDs = { 401 }, n = 1 } } },
      },
    },
  },
}
