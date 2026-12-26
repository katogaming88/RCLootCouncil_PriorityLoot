-- spec/wishlist_system_spec.lua
--
-- A team on WGA Raid Hub's Wishlist loot system (#79): nobody is ranked, and
-- the Priority column shows each raider's mark.

local mocks = require "spec.wow_mocks"

local PLAYERS = { ["Alice-Realm"] = { helm = { bis = { 100 } } } }

local function Wishlist(priority, extra)
    local decoded = { players = PLAYERS, priority = priority, system = "wishlist", team = { id = 1, name = "A" } }
    for k, v in pairs(extra or {}) do decoded[k] = v end
    return decoded
end

local function Ranked(priority)
    return { players = PLAYERS, priority = priority, team = { id = 1, name = "A" } }
end

local MARKED = {
    ["100"] = {
        H = {},
        H_status = { ["Alice-Realm"] = "bis", ["Bob-Realm"] = "ok", ["Carol-Realm"] = "bis" },
        H_received = { "Carol-Realm" },
    },
}

describe("Wishlist loot system", function()
    setup(function() mocks.loadAddonSources() end)

    before_each(function()
        mocks.resetSavedVars()
        mocks.capturePrint()
        mocks.setInstanceInfo("raid", 15)
    end)

    local function Column(name, id)
        local text, _, _, rank, order = RCPL_Data_GetPlayerPriority(name, id or 100, "INVTYPE_HEAD")
        return text, rank, order
    end

    it("shows each candidate's mark, sorted BiS, Sidegrade, Not on wishlist, with no rank", function()
        RCPL_Data_SaveImportedData(Wishlist(MARKED))
        assert.same({ "BiS", nil, 1 }, { Column("Alice-Realm") })
        assert.same({ "Sidegrade", nil, 2 }, { Column("Bob-Realm") })
        assert.same({ "Not on wishlist", nil, 3 }, { Column("Dave-Realm") })
        assert.same({ "Not on wishlist", nil, 3 }, { Column("Alice-Realm", 999) })
    end)

    it("does not give a candidate the mark of a same-named raider on another realm", function()
        RCPL_Data_SaveImportedData(Wishlist(MARKED))
        assert.equals("Not on wishlist", (Column("Alice-Other")))
        assert.equals("Not on wishlist", (Column("Carol-Other")))
    end)

    it("matches a realm the game spells without its space", function()
        RCPL_Data_SaveImportedData(Wishlist({ ["100"] = {
            H = {}, H_status = { ["Zap-Area 52"] = "bis" }, H_received = {},
        } }))
        assert.equals("BiS", (Column("Zap-Area52")))
    end)

    it("knows a Wishlist team from the lists alone: the leader's sync, or an older version's data", function()
        RCPL_Data_SaveImportedData({ players = PLAYERS, priority = MARKED }, "sync")
        assert.equals("BiS", (Column("Alice-Realm")))
        RCPL_Data_BeforeLogout()
        for _, entry in pairs(RCPL_DB.teams) do entry.system = nil end
        RCPL_Data_InitTeams()
        assert.is_true(RCPL_Data_IsWishlist())
        RCPL_Data_SaveImportedData({ players = PLAYERS, priority = { ["200"] = { H = { "Alice-Realm" } } } }, "sync")
        assert.is_false(RCPL_Data_IsWishlist())
    end)

    it("takes the leader's names for the marks, and ignores a leader who sends none", function()
        RCPL_Data_SaveImportedData(Wishlist(MARKED))
        assert.is_true(RCPL_Data_SetTeamLabels("1", { bis = "Best" }))
        assert.is_false(RCPL_Data_SetTeamLabels("1", nil))
        assert.equals("Best", (Column("Alice-Realm")))
        assert.is_false(RCPL_Data_SetTeamLabels("9", { bis = "Best" }))
    end)

    it("says Not on wishlist, not N/A, for an item everyone unmarked while the other track is old", function()
        RCPL_Data_SaveImportedData(Wishlist({ ["100"] = {
            H = {}, H_status = { ["Alice-Realm"] = "bis" }, H_received = {},
            M = {}, M_status = { ["Alice-Realm"] = "bis" }, M_received = {},
        } }))
        RCPL_Data_SaveImportedData(Wishlist({ ["300"] = {
            H = {}, H_status = { ["Alice-Realm"] = "bis" }, H_received = {},
        } }))
        assert.equals("Not on wishlist", (Column("Alice-Realm")))
    end)

    it("finds a candidate given without their realm", function()
        RCPL_Data_SaveImportedData(Wishlist(MARKED))
        assert.equals("Sidegrade", (Column("Bob")))
    end)

    it("uses the team's own mark names, and sorts by the mark, not by a digit in its name", function()
        RCPL_Data_SaveImportedData(Wishlist(MARKED, { statusLabels = { bis = "Best", ok = "1st backup" } }))
        assert.same({ "Best", nil, 1 }, { Column("Alice-Realm") })
        assert.same({ "1st backup", nil, 2 }, { Column("Bob-Realm") })
    end)

    it("says Awarded for someone who already has it, from the export or from a raid award", function()
        RCPL_Data_SaveImportedData(Wishlist(MARKED))
        assert.same({ "Awarded" }, { Column("Carol-Realm") })
        assert.equals("Not on wishlist", (Column("Dave-Realm")))
        RCPL_Data_MarkAwarded("Alice-Realm", "100", nil, "H")
        assert.same({ "Awarded" }, { Column("Alice-Realm") })
    end)

    it("does not call a same-named raider on another realm Awarded", function()
        RCPL_Data_SaveImportedData(Wishlist({ ["100"] = {
            H = {}, H_status = { ["Alice-Realm"] = "bis", ["Alice-Other"] = "bis" }, H_received = { "Alice-Other" },
        } }))
        assert.equals("BiS", (Column("Alice-Realm")))
        assert.equals("Awarded", (Column("Alice-Other")))
    end)

    it("says N/A when the drop's track was not imported, is Normal, or is unknown", function()
        RCPL_Data_SaveImportedData(Wishlist(MARKED))
        mocks.setInstanceInfo("raid", 16)
        assert.equals("N/A", (Column("Alice-Realm")))
        mocks.setInstanceInfo("raid", 14)
        assert.equals("N/A", (Column("Alice-Realm")))
        mocks.setInstanceInfo(nil, nil)
        assert.equals("N/A (unknown raid difficulty)", (Column("Alice-Realm")))
    end)

    it("clears the old lists when the team changes system, both ways", function()
        RCPL_Data_SaveImportedData(Ranked({ ["200"] = { H = { "Alice-Realm" } } }))
        RCPL_Data_SaveImportedData(Wishlist(MARKED))
        assert.is_nil(RCPL_DB.priority["200"])
        RCPL_Data_SaveImportedData(Ranked({ ["200"] = { H = { "Alice-Realm" } } }))
        assert.is_false(RCPL_Data_IsWishlist())
        assert.is_nil(RCPL_DB.priority["100"])
        assert.same({ "1st", 1, 1 }, { Column("Alice-Realm", 200) })
    end)

    it("keeps the other track, and drops marks a re-import of this track no longer has", function()
        RCPL_Data_SaveImportedData(Wishlist(MARKED))
        RCPL_Data_SaveImportedData(Wishlist({ ["100"] = { M = {}, M_status = { ["Bob-Realm"] = "bis" } } }))
        assert.equals("BiS", (Column("Alice-Realm")))
        RCPL_Data_SaveImportedData(Wishlist({ ["300"] = { H = {}, H_status = { ["Bob-Realm"] = "ok" } } }))
        assert.same({ M = {}, M_status = { ["Bob-Realm"] = "bis" } }, RCPL_DB.priority["100"])
        assert.is_table(RCPL_DB.priority["300"])
    end)

    it("never keeps raiders' notes, so they cannot reach the group", function()
        RCPL_Data_SaveImportedData(Wishlist(MARKED, { notes = { ["100"] = { ["Alice-Realm"] = "secret" } } }))
        assert.is_nil(RCPL_DB.notes)
        assert.is_nil(RCPL_DB.teams["1"].notes)
    end)

    it("remembers each saved team's system", function()
        RCPL_Data_SaveImportedData(Wishlist(MARKED))
        RCPL_Data_SaveImportedData({ players = PLAYERS, team = { id = 2, name = "B" } })
        assert.is_false(RCPL_Data_IsWishlist())
        RCPL_Data_ShowTeam("1")
        assert.is_true(RCPL_Data_IsWishlist())
    end)

    it("lists who marked an item, BiS first, with who already has it", function()
        RCPL_Data_SaveImportedData(Wishlist(MARKED))
        assert.same({
            { name = "Alice-Realm", label = "BiS", order = 1, has = false },
            { name = "Carol-Realm", label = "BiS", order = 1, has = true },
            { name = "Bob-Realm", label = "Sidegrade", order = 2, has = false },
        }, RCPL_Data_Marks(RCPL_DB.priority["100"], "H"))
        assert.same({}, RCPL_Data_Marks(nil, "H"))
    end)
end)
