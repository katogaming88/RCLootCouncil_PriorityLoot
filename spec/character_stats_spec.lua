require "spec.wow_mocks"
dofile("Modules/characterStats.lua")

describe("character stats", function()
    it("writes a value once and not again while it is unchanged", function()
        local rec = {}
        assert.is_true(RCPL_Stats_SetIfChanged(rec, "sparks", 2, 100))
        assert.is_false(RCPL_Stats_SetIfChanged(rec, "sparks", 2, 200))
        assert.equals(100, rec.sparks.seenAt)
        assert.equals(200, rec.sparks.checkedAt)
        assert.is_true(RCPL_Stats_SetIfChanged(rec, "sparks", 3, 300))
        assert.equals(300, rec.sparks.seenAt)
        assert.equals(300, rec.sparks.checkedAt)
    end)

    it("compares nested tables by value", function()
        local rec = {}
        RCPL_Stats_SetIfChanged(rec, "caps", { Head = { character = 1, account = 2 } }, 1)
        assert.is_false(RCPL_Stats_SetIfChanged(rec, "caps", { Head = { character = 1, account = 2 } }, 2))
        assert.is_true(RCPL_Stats_SetIfChanged(rec, "caps", { Head = { character = 1, account = 3 } }, 3))
    end)

    it("reads crests, skipping ones the game does not know", function()
        local out = RCPL_Stats_ReadCrests(
            { { track = "Hero", currencyID = 1 }, { track = "Myth", currencyID = 2 } },
            function(id) if id == 1 then return { quantity = 40, totalEarned = 300 } end end)
        assert.equals(1, #out)
        assert.equals("Hero", out[1].track)
        assert.equals(40, out[1].quantity)
        assert.equals(300, out[1].totalEarned)
    end)

    it("sums sparks and records nothing when no item ids are configured", function()
        assert.is_nil(RCPL_Stats_CountSparks({}, function() return 5 end))
        assert.equals(7, RCPL_Stats_CountSparks({ 10, 11 }, function(id) return id == 10 and 3 or 4 end))
    end)
end)
