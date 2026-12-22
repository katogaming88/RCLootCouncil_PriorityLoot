-- spec/show_all_spec.lua
--
-- "Raiders see the whole order" (#111): saved per team, set by the council,
-- carried by the leader's sync, kept across a Raid Hub re-import.

local mocks = require "spec.wow_mocks"

local PHOENIX = { id = 1, name = "Phoenix" }
local HELLFIRE = { id = 2, name = "Hellfire Rollers" }

local function export(team, extra)
    local e = {
        team = team,
        players = { ["Kat-Stormrage"] = { helm = { bis = { 1 } } } },
        priority = { ["100"] = { H = { "Kat-Stormrage" } } },
    }
    for k, v in pairs(extra or {}) do e[k] = v end
    return e
end

describe("raiders see the whole order (#111)", function()
    setup(function()
        mocks.loadAddonSources()
    end)

    before_each(function()
        mocks.resetSavedVars()
        mocks.capturePrint()
    end)

    it("is off until set, and is saved with the team shown", function()
        RCPL_Data_SaveImportedData(export(PHOENIX), "local")
        assert.is_false(RCPL_Data_ShowAll())
        RCPL_Data_SetShowAll(true)
        assert.is_true(RCPL_Data_ShowAll())
        assert.is_true(RCPL_Data_Team("1").showAll)
    end)

    it("belongs to one team only", function()
        RCPL_Data_SaveImportedData(export(PHOENIX), "local")
        RCPL_Data_SetShowAll(true)
        RCPL_Data_SaveImportedData(export(HELLFIRE), "local")
        assert.is_false(RCPL_Data_ShowAll())
        RCPL_Data_ShowTeam("1")
        assert.is_true(RCPL_Data_ShowAll())
    end)

    it("follows the leader's sync, on and then off", function()
        RCPL_Data_SaveImportedData(export(PHOENIX, { showAll = true }), "sync")
        assert.is_true(RCPL_Data_ShowAll())
        RCPL_Data_SaveImportedData(export(PHOENIX), "sync")
        assert.is_false(RCPL_Data_ShowAll())
    end)

    it("survives a re-import from Raid Hub or the Sync app", function()
        RCPL_Data_SaveImportedData(export(PHOENIX), "local")
        RCPL_Data_SetShowAll(true)
        RCPL_Data_SaveImportedData(export(PHOENIX), "local")
        assert.is_true(RCPL_Data_ShowAll())
        RCPL_Data_SaveImportedData(export(PHOENIX), "bridge")
        assert.is_true(RCPL_Data_ShowAll())
    end)
end)
