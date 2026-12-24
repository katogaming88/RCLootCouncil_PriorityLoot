-- spec/slot_wishes_spec.lua
--
-- "Wishes in this slot" (#65): which items are listed, their order, and that a
-- place past the fifth never comes out.

local mocks = require "spec.wow_mocks"

local ME = "Kat-Stormrage"
local LINK = "|Hitem:100::::::::80:::::|h"

local function names(count, at)
    local list = {}
    for i = 1, count do list[i] = "Other" .. i .. "-Stormrage" end
    list[at] = ME
    return list
end

local function load(players, priority, sims, source)
    RCPL_Data_SaveImportedData({
        team = { id = 1, name = "Phoenix" }, players = players, priority = priority, sims = sims,
    }, source or "bridge")
end

describe("wishes in this slot (#65)", function()
    setup(function()
        mocks.loadAddonSources()
    end)

    before_each(function()
        mocks.resetSavedVars()
        mocks.capturePrint()
        mocks.setInstanceInfo("raid", 15)
    end)

    local function wishes(itemID, equipLoc)
        return RCPL_Data_SlotWishes(ME, itemID, equipLoc, LINK)
    end

    it("never gives out a place past the fifth", function()
        load({ [ME] = { helm = { bis = { 100, 101 } } } }, { ["100"] = { H = names(9, 9) }, ["101"] = { H = names(9, 5) } })

        local w = wishes(100, "INVTYPE_HEAD")
        assert.is_nil(w.dropped.place)
        assert.is_true(w.dropped.listed)
        assert.is_nil(w.dropped.rank)
        assert.equals(5, w.rows[1].place)
    end)

    it("orders by sim gain, then place, and marks an old sim", function()
        load({ [ME] = { helm = { bis = { 100, 101, 102 } } } },
            { ["100"] = { H = names(3, 3) }, ["101"] = { H = names(3, 1) } },
            { H = { gains = { ["100"] = { [ME] = 1.5 }, ["102"] = { [ME] = 2.5 } }, outOfDate = { ME } } })

        local w = wishes(100, "INVTYPE_HEAD")
        assert.same({ 102, 100, 101 }, { w.rows[1].id, w.rows[2].id, w.rows[3].id })
        assert.equals(2, w.dropped.n)
        assert.equals(1.5, w.dropped.gain)
        assert.is_true(w.dropped.stale)
        assert.equals("Head", w.slot)
    end)

    it("lists both rings together", function()
        load({ [ME] = { ring1 = { bis = { 100 } }, ring2 = { bis = { 101 } } } }, {})

        assert.equals(2, #wishes(100, "INVTYPE_FINGER").rows)
    end)

    it("places a tier token, which has no equip slot, by where it was wished", function()
        load({ [ME] = { helm = { bis = { 100, 101 } } } }, {})

        local w = wishes(100, "")
        assert.equals("Head", w.slot)
        assert.equals(2, #w.rows)
    end)

    it("has no dropped row for an item neither wished nor ranked", function()
        load({ [ME] = { helm = { bis = { 101 } } } }, {})

        local w = wishes(100, "INVTYPE_HEAD")
        assert.is_nil(w.dropped)
        assert.equals(1, #w.rows)
    end)

    it("keeps sims through a paste, and a Sync export without them clears them", function()
        local sims = { H = { gains = { ["100"] = { [ME] = 1 } } } }
        load({ [ME] = {} }, {}, sims)
        load({ [ME] = {} }, {}, nil, "local")
        assert.equals(1, RCPL_Data_SimGain(ME, 100, "H"))
        load({ [ME] = {} }, {})
        assert.is_nil(RCPL_Data_SimGain(ME, 100, "H"))
    end)

    it("words a candidate's gain for the voting window, at the drop's difficulty (#62)", function()
        load({ [ME] = {} }, {}, { H = { gains = { ["100"] = { [ME] = 1.5 } }, outOfDate = { ME } } })

        local text, gain, stale = RCPL_Data_SimText(ME, 100, LINK)
        assert.same({ "|cffff99331.50% old|r", 1.5, true }, { text, gain, stale })
        assert.equals("", RCPL_Data_SimText(ME, 101, LINK))
        mocks.setInstanceInfo("raid", 16)
        assert.equals("", RCPL_Data_SimText(ME, 100, LINK))
    end)

    it("shows a gain green and a loss red", function()
        assert.equals("|cff33ff331.50%|r", RCPL_Data_GainText(1.5))
        assert.equals("|cffff5555-1.50%|r", RCPL_Data_GainText(-1.5))
    end)

    it("takes the leader's sims for a saved team", function()
        load({ [ME] = {} }, {})
        assert.is_true(RCPL_Data_SetTeamSims("1", { M = { gains = { ["100"] = { [ME] = 3 } } } }))
        assert.equals(3, RCPL_Data_SimGain(ME, 100, "M"))
        assert.is_false(RCPL_Data_SetTeamSims("9", {}))
    end)
end)
