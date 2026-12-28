-- spec/sync_for_me_spec.lua
--
-- RCPL_Data_SyncIsForMe (#105): a priority sync is applied only by someone
-- on that team or on its loot council.

local mocks = require "spec.wow_mocks"

local PAYLOAD = {
    team = { id = 1, name = "Phoenix" },
    players = {
        ["Katorri-Stormrage"] = { helm = { bis = { 1 } } },
        ["Zap-Area 52"] = { helm = { bis = { 1 } } },
        ["Bob-Azjol-Nerub"] = { helm = { bis = { 1 } } },
    },
    priority = {},
}

describe("RCPL_Data_SyncIsForMe", function()
    setup(function()
        mocks.loadAddonSources()
    end)

    it("applies for a raider on the team", function()
        assert.is_true(RCPL_Data_SyncIsForMe(PAYLOAD, "Katorri-Stormrage", false))
    end)

    it("ignores for a fill-in who is not on the team and not on the council", function()
        assert.is_false(RCPL_Data_SyncIsForMe(PAYLOAD, "Helper-Stormrage", false))
    end)

    it("applies for the loot council or master looter, even off the team", function()
        assert.is_true(RCPL_Data_SyncIsForMe(PAYLOAD, "Helper-Stormrage", true))
    end)

    it("compares the full name: the same name on another realm is not on the team", function()
        assert.is_false(RCPL_Data_SyncIsForMe(PAYLOAD, "Katorri-Illidan", false))
    end)

    it("matches a realm the game spells without its space", function()
        assert.is_true(RCPL_Data_SyncIsForMe(PAYLOAD, "Zap-Area52", false))
    end)

    it("matches a realm the game spells without its hyphen", function()
        assert.is_true(RCPL_Data_SyncIsForMe(PAYLOAD, "Bob-AzjolNerub", false))
    end)

    it("applies for a raider with no BiS picks who is in an item's lists (#135)", function()
        local lists = {
            { H = { "Zap-Area 52" } },
            { H = {}, H_sidegrade = { "Zap-Area 52" } },
            { M = {}, M_status = { ["Zap-Area 52"] = "ok" } },
            { M = {}, M_status = {}, M_received = { "Zap-Area 52" } },
        }
        for _, item in ipairs(lists) do
            local payload = { players = {}, priority = { ["100"] = item } }
            assert.is_true(RCPL_Data_SyncIsForMe(payload, "Zap-Area52", false))
            assert.is_false(RCPL_Data_SyncIsForMe(payload, "Helper-Stormrage", false))
        end
    end)

    it("ignores a payload with no players", function()
        assert.is_false(RCPL_Data_SyncIsForMe({ priority = {} }, "Katorri-Stormrage", false))
    end)
end)
