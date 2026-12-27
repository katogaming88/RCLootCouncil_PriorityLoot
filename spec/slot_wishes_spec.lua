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

    it("lists other specs' sims by name, with the class's own icon, and never sorts by them (#126)", function()
        _G.GetSpecializationInfoByID = function(id) return id, "Local" .. id, "", 9000 + id end
        load({ [ME] = { helm = { bis = { 100, 101 } } } }, {}, { H = {
            gains = { ["101"] = { [ME] = 0.5 } }, outOfDate = {},
            otherSpecs = { ["100"] = { [ME] = { Frost = 9, Arcane = -1.25 } } },
            otherSpecsOutOfDate = { [ME] = { "Frost" } },
        } })

        local text, gain, _, others = RCPL_Data_SimText("Kat", 100, LINK, "MAGE")
        assert.equals("", text)
        assert.is_nil(gain)
        assert.same({
            { spec = "Arcane", name = "Local62", icon = 9062, gain = -1.25, stale = false },
            { spec = "Frost", name = "Local64", icon = 9064, gain = 9, stale = true },
        }, others)
        assert.equals(251, RCPL_Data_OtherSims(ME, 100, "H", "DEATHKNIGHT")[2].icon - 9000)

        local line = RCPL_Data_OtherSimsText(others)
        assert.truthy(line:find("|T9062:.-|t |cff8c99ab%-1%.25%%|r |T9064:.-|t |cff8c99ab9%.00%% old|r"))
        assert.equals("", RCPL_Data_OtherSimsText(nil))
        -- No known class: the spec's name in place of its icon.
        assert.truthy(RCPL_Data_OtherSimsText(RCPL_Data_OtherSims(ME, 100, "H")):find("^|cff8c99abArcane|r "))

        local w = RCPL_Data_SlotWishes(ME, 100, "INVTYPE_HEAD", LINK, "MAGE")
        assert.same({ 101, 100 }, { w.rows[1].id, w.rows[2].id })
        assert.equals(2, #w.dropped.others)
        assert.is_nil(w.rows[1].others)
        _G.GetSpecializationInfoByID = nil
    end)

    describe("Sidegrade items (#127)", function()
        local HEAD, TOKEN = "INVTYPE_HEAD", "INVTYPE_NON_EQUIP_IGNORE"
        local function equip(locs)
            _G.C_Item.GetItemInfoInstant = function(id) return id, nil, nil, locs[id] end
        end
        after_each(function() _G.C_Item.GetItemInfoInstant = nil end)

        it("come after the BiS picks for the slot, by gain, unnumbered, under the team's own name", function()
            equip({ [100] = HEAD, [102] = HEAD, [103] = HEAD, [104] = "INVTYPE_FEET", [105] = HEAD, [106] = HEAD })
            local side = function() return { H = {}, H_sidegrade = { ME } } end
            RCPL_Data_SaveImportedData({
                players = { [ME] = { helm = { bis = { 100, 101 } } } },
                priority = {
                    ["100"] = { H = names(3, 2) }, ["102"] = side(), ["103"] = side(), ["104"] = side(),
                    ["105"] = { H = {}, H_sidegrade = { "Other-Stormrage" } },
                    ["106"] = { M = {}, M_sidegrade = { ME } },
                },
                sims = { H = { gains = { ["102"] = { [ME] = 1 }, ["103"] = { [ME] = 9 } } } },
                statusLabels = { ok = "Backup" },
            }, "bridge")

            local w = wishes(100, HEAD)
            local ids, places = {}, {}
            for i, row in ipairs(w.rows) do ids[i], places[i] = row.id, tostring(row.n) .. (row.sidegrade or "") end
            assert.same({ 100, 101, 103, 102 }, ids)
            assert.same({ "1", "2", "nilBackup", "nilBackup" }, places)
            assert.equals(2, w.dropped.place)
            assert.equals(9, w.rows[3].gain)
            assert.is_nil(w.rows[3].place)

            w = wishes(103, HEAD)
            assert.equals(103, w.dropped.id)
            assert.equals("Backup", w.dropped.sidegrade)
        end)

        it("place a tier token by where any raider wished it", function()
            equip({ [100] = TOKEN, [101] = HEAD })
            load({ [ME] = { helm = { bis = { 101 } } }, ["Other-Stormrage"] = { helm = { bis = { 100 } } } },
                { ["100"] = { H = {}, H_sidegrade = { ME } } })

            assert.equals(2, #wishes(101, HEAD).rows)
            local w = wishes(100, "")
            assert.equals("Head", w.slot)
            assert.same({ 101, 100 }, { w.rows[1].id, w.rows[2].id })
        end)

        it("are read from a Wishlist team's marks, and one already had says Awarded", function()
            equip({ [100] = HEAD, [101] = HEAD, [102] = HEAD })
            load({ [ME] = { helm = { bis = { 100 } } } }, {
                ["100"] = { H = {}, H_status = { [ME] = "bis" }, H_received = {} },
                ["101"] = { H = {}, H_status = { [ME] = "ok" }, H_received = {} },
                ["102"] = { H = {}, H_status = { [ME] = "ok" }, H_received = { ME } },
            })

            local w = wishes(100, HEAD)
            assert.equals(3, #w.rows)
            assert.is_nil(w.rows[1].sidegrade)
            for i = 2, 3 do
                assert.equals("Sidegrade", w.rows[i].sidegrade)
                assert.equals(w.rows[i].id == 102, w.rows[i].awarded)
            end

            -- The same when the one they have is the drop: still no number.
            w = wishes(102, HEAD)
            assert.equals(100, w.rows[1].id)
            assert.equals(1, w.rows[1].n)
            assert.is_true(w.dropped.awarded)
            assert.is_nil(w.dropped.n)
        end)

        it("stay under the BiS picks when won in game, and never take a same-named raider's place", function()
            equip({ [100] = HEAD, [101] = HEAD })
            load({ [ME] = { helm = { bis = { 100 } } } },
                { ["101"] = { H = { "Other-Stormrage", "Kat-Illidan" }, H_sidegrade = { ME } } },
                { H = { gains = { ["100"] = { [ME] = 1 }, ["101"] = { [ME] = 9 } } } })

            for _, won in ipairs({ false, true }) do
                if won then RCPL_Data_MarkAwarded(ME, "101", LINK, "H") end
                local w = wishes(101, HEAD)
                assert.same({ 100, 101 }, { w.rows[1].id, w.rows[2].id })
                assert.is_nil(w.dropped.n)
                assert.is_nil(w.dropped.place)
                assert.is_false(w.dropped.listed)
                assert.equals(won, w.dropped.awarded)
            end
        end)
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
