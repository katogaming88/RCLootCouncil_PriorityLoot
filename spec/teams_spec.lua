-- spec/teams_spec.lua
--
-- Each team's priority data is kept apart (#99): Data/db.lua's RCPL_DB.teams,
-- the team shown, the tabs' list, /rcpl reset, and data saved before #99.

local mocks = require "spec.wow_mocks"

local PHOENIX = { id = 1, name = "Phoenix" }
local HELLFIRE = { id = 2, name = "Hellfire Rollers" }

local function export(team, track, names)
    return {
        team = team,
        players = { [names[1]] = { helm = { bis = { 1 } } } },
        priority = { ["100"] = { [track] = names } },
    }
end

describe("each team's priority data (#99)", function()
    setup(function()
        mocks.loadAddonSources()
    end)

    before_each(function()
        mocks.resetSavedVars()
        mocks.capturePrint()
    end)

    it("leaves team A's data as it was when team B is imported", function()
        RCPL_Data_SaveImportedData(export(PHOENIX, "H", { "Kat-Stormrage" }), "local")
        RCPL_Data_SaveImportedData(export(HELLFIRE, "H", { "Other-Stormrage" }), "local")

        assert.same({ "Other-Stormrage" }, RCPL_DB.priority["100"].H)
        assert.is_nil(RCPL_DB.players["Kat-Stormrage"])
        assert.same({ "Kat-Stormrage" }, RCPL_DB.teams["1"].priority["100"].H)
        assert.same({ "Other-Stormrage" }, RCPL_DB.teams["2"].priority["100"].H)
    end)

    it("still merges Heroic then Mythic for the same team", function()
        RCPL_Data_SaveImportedData(export(PHOENIX, "H", { "Kat-Stormrage" }), "local")
        RCPL_Data_SaveImportedData(export(PHOENIX, "M", { "Kat-Stormrage" }), "local")

        assert.same({ H = { "Kat-Stormrage" }, M = { "Kat-Stormrage" } }, RCPL_DB.priority["100"])
        assert.equals(1, #RCPL_Data_Teams())
    end)

    it("files an export with no team (an older site) under Unknown team", function()
        RCPL_Data_SaveImportedData(export(nil, "H", { "Kat-Stormrage" }), "local")
        local key, name = RCPL_Data_ShownTeam()
        assert.equals("unknown", key)
        assert.equals("Unknown team", name)
    end)

    it("keeps a renamed team as one set, under its new name", function()
        RCPL_Data_SaveImportedData(export(PHOENIX, "H", { "Kat-Stormrage" }), "local")
        RCPL_Data_SaveImportedData(export({ id = 1, name = "Phoenix Rising" }, "M", { "Kat-Stormrage" }), "local")

        local teams = RCPL_Data_Teams()
        assert.equals(1, #teams)
        assert.equals("Phoenix Rising", teams[1].name)
        assert.same({ H = { "Kat-Stormrage" }, M = { "Kat-Stormrage" } }, RCPL_DB.priority["100"])
    end)

    it("shows another saved team's order, and lists every team for the tabs", function()
        RCPL_Data_SaveImportedData(export(PHOENIX, "H", { "Kat-Stormrage" }), "local")
        RCPL_Data_SaveImportedData(export(HELLFIRE, "H", { "Other-Stormrage" }), "sync")

        assert.is_true(RCPL_Data_ShowTeam("1"))
        assert.same({ "Kat-Stormrage" }, RCPL_DB.priority["100"].H)
        assert.equals("Phoenix", select(2, RCPL_Data_ShownTeam()))
        assert.equals("local", RCPL_DB.importSource)
        assert.is_false(RCPL_Data_ShowTeam("99"))

        local names = {}
        for _, team in ipairs(RCPL_Data_Teams()) do names[#names + 1] = team.name end
        assert.same({ "Hellfire Rollers", "Phoenix" }, names)
    end)

    it("replaces only that team's data on a sync", function()
        RCPL_Data_SaveImportedData(export(PHOENIX, "H", { "Kat-Stormrage" }), "local")
        RCPL_Data_SaveImportedData(export(HELLFIRE, "H", { "Old-Stormrage" }), "sync")
        RCPL_Data_SaveImportedData(export(HELLFIRE, "M", { "New-Stormrage" }), "sync")

        assert.same({ M = { "New-Stormrage" } }, RCPL_DB.priority["100"])
        assert.same({ "Kat-Stormrage" }, RCPL_DB.teams["1"].priority["100"].H)
    end)

    it("keeps awards with the team they were given on", function()
        RCPL_Data_SaveImportedData(export(PHOENIX, "H", { "Kat-Stormrage" }), "local")
        RCPL_Data_MarkAwarded("Kat-Stormrage", "100", nil, "H")
        RCPL_Data_SaveImportedData(export(HELLFIRE, "H", { "Kat-Stormrage" }), "local")

        assert.is_nil(RCPL_DB.awarded["100"])
        assert.is_true(RCPL_DB.teams["1"].awarded["100"]["Kat-Stormrage"])
    end)

    it("keeps 3 teams, dropping the one used least recently", function()
        local now = 1000
        local realTime = _G.time
        _G.time = function() now = now + 1; return now end
        for id = 1, 4 do
            RCPL_Data_SaveImportedData(export({ id = id, name = "Team " .. id }, "H", { "Kat-Stormrage" }), "local")
        end
        _G.time = realTime

        assert.is_nil(RCPL_DB.teams["1"])
        assert.equals(3, #RCPL_Data_Teams())
        assert.equals("4", (RCPL_Data_ShownTeam()))
    end)

    it("/rcpl reset clears the team shown and shows the one left; reset all clears every team", function()
        RCPL_Data_SaveImportedData(export(PHOENIX, "H", { "Kat-Stormrage" }), "local")
        RCPL_Data_SaveImportedData(export(HELLFIRE, "H", { "Other-Stormrage" }), "local")

        assert.equals("Hellfire Rollers", RCPL_Data_ResetData())
        assert.is_nil(RCPL_DB.teams["2"])
        assert.equals("Phoenix", select(2, RCPL_Data_ShownTeam()))
        assert.same({ "Kat-Stormrage" }, RCPL_DB.priority["100"].H)

        RCPL_Data_SaveImportedData(export(HELLFIRE, "H", { "Other-Stormrage" }), "local")
        assert.is_nil(RCPL_Data_ResetData(true))
        assert.same({}, RCPL_Data_Teams())
        assert.is_nil(RCPL_Data_ShownTeam())
        assert.same({}, RCPL_DB.priority)
    end)

    it("saves each team once at logout and shows the same team after a reload", function()
        RCPL_Data_SaveImportedData(export(PHOENIX, "H", { "Kat-Stormrage" }), "local")
        RCPL_Data_SaveImportedData(export(HELLFIRE, "H", { "Other-Stormrage" }), "local")
        RCPL_Data_ShowTeam("1")
        RCPL_Data_BeforeLogout()

        assert.is_nil(RCPL_DB.players)
        assert.is_nil(RCPL_DB.priority)
        assert.equals("1", RCPL_DB.team)

        RCPL_Data_InitTeams()
        assert.same({ "Kat-Stormrage" }, RCPL_DB.priority["100"].H)
        assert.equals("Phoenix", select(2, RCPL_Data_ShownTeam()))
    end)

    it("turns data saved before #99 into Unknown team, then keeps a named import beside it", function()
        _G.RCPL_DB = {
            players = { ["Kat-Stormrage"] = { helm = { bis = { 1 } } } },
            priority = { ["100"] = { H = { "Kat-Stormrage" } } },
            importSource = "local",
            importedAtEpoch = 500,
        }
        RCPL_Data_InitTeams()
        assert.equals("Unknown team", select(2, RCPL_Data_ShownTeam()))
        assert.same({ "Kat-Stormrage" }, RCPL_DB.priority["100"].H)

        RCPL_Data_SaveImportedData(export(PHOENIX, "H", { "Other-Stormrage" }), "local")
        assert.same({ "Kat-Stormrage" }, RCPL_DB.teams.unknown.priority["100"].H)
        assert.equals(2, #RCPL_Data_Teams())
    end)

    it("refuses an import with nothing in it before making or dropping a team", function()
        for id = 1, 3 do
            RCPL_Data_SaveImportedData(export({ id = id, name = "Team " .. id }, "H", { "Kat-Stormrage" }), "local")
        end
        local p, pri = RCPL_Data_SaveImportedData({ team = { id = 4, name = "Empty" }, players = {} }, "bridge")

        assert.equals(0, p)
        assert.equals(0, pri)
        assert.equals(3, #RCPL_Data_Teams())
        assert.is_nil(RCPL_Data_Team("4"))
        assert.equals("3", (RCPL_Data_ShownTeam()))
    end)

    it("gives a saved team's own import age, for a tab", function()
        RCPL_Data_SaveImportedData(export(PHOENIX, "H", { "Kat-Stormrage" }), "local")
        RCPL_Data_Team("1").importedAtEpoch = time() - 10
        local age = RCPL_Data_ImportAge(RCPL_Data_Team("1"))
        assert.is_true(age >= 10 and age < 15)
    end)

    it("compares a Sync app file with the last import of its own team", function()
        RCPL_Data_SaveImportedData(export(PHOENIX, "H", { "Kat-Stormrage" }), "local")
        assert.is_number(RCPL_Data_TeamImportedAt(PHOENIX))
        assert.is_nil(RCPL_Data_TeamImportedAt(HELLFIRE))
    end)
end)
