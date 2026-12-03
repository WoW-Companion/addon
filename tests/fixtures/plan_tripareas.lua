-- A schema 1.9 plan: the run's areas are on map 7001, a trip zone (map 7002) brings its own areas.
WoWCompanionPlan = {
  schema = "1.9", generated = 1795363811,
  characters = {
    ["Thrall"] = {
      steps = {
        { n = 1, kind = "objective", questID = 101, quest = "Tigers", label = "Kill 8 tigers", map = 7001, x = 24.0, y = 18.0, area = "A" },
        { n = 2, kind = "objective", questID = 401, quest = "Heads", label = "Kill ogres", map = 7002, x = 60.0, y = 50.0, area = "A" },
        { n = 3, kind = "turnin", questID = 402, quest = "Anyone Can Cook", label = "Turn in Anyone Can Cook", map = 7002, x = 57.7, y = 74.7, area = "A", level = 40 },
        { n = 4, kind = "turnin", questID = 403, quest = "Trophies", label = "Turn in Trophies", map = 7002, x = 20.0, y = 20.0, area = "F" },
      },
      areas = {
        { id = "A", name = "North Camp", map = 7001, x = 21.0, y = 21.0, radius = 400,
          tasks = { { kind = "hunt", label = "Kill 8 tigers", questIDs = { 101 }, n = 8, x = 24.0, y = 18.0, radius = 250 } } },
      },
      zones = {
        [7002] = {
          arrival = { kind = "walk", map = 7002, x = 50.0, y = 50.0, text = "Walk in" },
          order = { 2, 3, 4 },
          areas = {
            { id = "A", name = "Skonk", map = 7002, x = 57.7, y = 74.7, radius = 1.0,
              tasks = { { kind = "turnin", label = "Turn in Anyone Can Cook", questIDs = { 402 }, n = 1 } } },
            { id = "B", name = "Boulderfist west", map = 7002, x = 30.0, y = 60.0, radius = 200,
              tasks = { { kind = "hunt", label = "Kill ogres", questIDs = { 401 }, n = 5, x = 30.0, y = 60.0, radius = 150 },
                        { kind = "hunt", label = "Bloodstone Amulet", questIDs = { 404 }, n = 1, x = 31.0, y = 61.0, radius = 100 } } },
            { id = "F", name = "Tor'gan", map = 7002, x = 20.0, y = 20.0, radius = 200,
              tasks = { { kind = "turnin", label = "Turn in Trophies", questIDs = { 403 }, n = 1 } } },
          },
        },
      },
    },
  },
}
