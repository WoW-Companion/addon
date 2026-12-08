-- A schema 1.8 plan for Ashenvale (map 7001): A is a hunt in the north, B the turn-in town on the coast (three ready
-- dungeon turn-ins), C a hunt in the south. The player stands far from all three.
WoWCompanionPlan = {
  schema = "1.8", generated = 1795363811,
  basis = { captured = 1795363800 },
  characters = {
    ["Thrall"] = {
      steps = {
        { n = 1, kind = "objective", questID = 6501, quest = "Thistlefur Shaman", label = "Kill Thistlefur Shaman", map = 7001, x = 37.5, y = 35.3, area = "A" },
        { n = 2, kind = "objective", questID = 6502, quest = "Troll Charm", label = "Collect Troll Charm", map = 7001, x = 37.0, y = 35.0, area = "A" },
        { n = 3, kind = "objective", questID = 6503, quest = "Thistlefur Avenger", label = "Kill Thistlefur Avenger", map = 7001, x = 38.0, y = 35.5, area = "A" },
        { n = 4, kind = "turnin", questID = 6504, quest = "Between a Rock and a Thistlefur", label = "Turn in Between a Rock and a Thistlefur", map = 7001, x = 11.8, y = 34.6, area = "B" },
        { n = 5, kind = "pickup", questID = 6505, quest = "King of the Foulweald", label = "Pick up King of the Foulweald", map = 7001, x = 11.8, y = 34.6, area = "B" },
        { n = 6, kind = "turnin", questID = 6922, questIDs = { 6922, 6563, 6921 }, quest = "Baron Aquanis", label = "Turn in Baron Aquanis, The Essence of Aku'Mai, Amongst the Ruins", map = 7001, x = 11.6, y = 34.3, area = "B" },
        { n = 7, kind = "turnin", questID = 6502, quest = "Troll Charm", label = "Turn in Troll Charm", map = 7001, x = 11.8, y = 34.6, area = "B" },
        { n = 8, kind = "objective", questID = 6511, quest = "Southern Hunt", label = "Kill Southern Prowlers", map = 7001, x = 41.6, y = 59.5, area = "C" },
        { n = 9, kind = "objective", questID = 6512, quest = "Southern Herbs", label = "Collect Moonpetal", map = 7001, x = 43.0, y = 61.0, area = "C" },
        { n = 10, kind = "turnin", questID = 6511, quest = "Southern Hunt", label = "Turn in Southern Hunt", map = 7001, x = 41.6, y = 59.5, area = "C" },
        { n = 11, kind = "turnin", questID = 6512, quest = "Southern Herbs", label = "Turn in Southern Herbs", map = 7001, x = 41.6, y = 59.5, area = "C" },
      },
      areas = {
        { id = "A", name = "Ashenvale north", map = 7001, x = 37.5, y = 35.3, radius = 3.7, eta = 8,
          tasks = { { kind = "hunt", label = "Kill Thistlefur Shaman; Collect Troll Charm; Kill Thistlefur Avenger", questIDs = { 6501, 6502, 6503 }, n = 3 } } },
        { id = "B", name = "Karang Amakkar", map = 7001, x = 11.8, y = 34.6, radius = 1.0, eta = 3,
          tasks = {
            { kind = "turnin", label = "Turn in Between a Rock and a Thistlefur", questIDs = { 6504 }, x = 11.8, y = 34.6 },
            { kind = "pickup", label = "Pick up King of the Foulweald", questIDs = { 6505 }, x = 11.8, y = 34.6 },
            { kind = "turnin", label = "Turn in Baron Aquanis, The Essence of Aku'Mai, Amongst the Ruins", questIDs = { 6922, 6563, 6921 }, x = 11.6, y = 34.3 },
            { kind = "turnin", label = "Turn in Troll Charm", questIDs = { 6502 }, x = 11.8, y = 34.6 },
          } },
        { id = "C", name = "Ashenvale south", map = 7001, x = 41.6, y = 59.5, radius = 38.8, eta = 12,
          tasks = { { kind = "hunt", label = "Kill Southern Prowlers; Collect Moonpetal", questIDs = { 6511, 6512 }, n = 2 } } },
      },
    },
  },
}
