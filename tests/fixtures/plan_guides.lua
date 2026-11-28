-- A plan with one route step, a trip to another zone, and extra guides (planned = false) for quests the route lacks.
WoWCompanionPlan = {
  schema = "1.7", generated = 1795363809,
  characters = {
    ["Thrall"] = {
      zone = "Testisle",
      steps = {
        { n = 1, kind = "pickup", questID = 10, quest = "Quest 10", label = "Pick up Quest 10", map = 7001, x = 10.0, y = 10.0 },
        { n = 2, kind = "turnin", questID = 10, quest = "Quest 10", label = "Turn in Quest 10", map = 7001, x = 12.0, y = 10.0 },
      },
      trips = { { order = 1, map = 7002, zone = "Otherisle", ready = 0, todo = 1, pickups = 0, questIDs = { 30 }, reason = "Far", travel = { "Take the boat" } } },
      guidance = {
        [40] = { questID = 40, quest = "Quest 40", planned = false, steps = {}, objectives = { { text = "Kill Test Imp", map = 7001, x = 70.0, y = 70.0 } },
          turnin = { text = "Turn in Quest 40 to Test Elder", map = 7001, x = 52.0, y = 50.0 } },
        [41] = { questID = 41, quest = "Quest 41", planned = false, steps = {}, objectives = {},
          turnin = { text = "Turn in Quest 41 to Test Smith", map = 7001, x = 55.0, y = 50.0 } },
        [42] = { questID = 42, quest = "Quest 42", planned = false, steps = {}, objectives = { { text = "Find Far Idol", map = 7002, x = 30.0, y = 30.0 } },
          turnin = { text = "Turn in Quest 42 to Far Elder", map = 7002, x = 20.0, y = 20.0 } },
      },
    },
  },
}
