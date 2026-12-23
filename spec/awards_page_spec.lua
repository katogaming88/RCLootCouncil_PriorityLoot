-- spec/awards_page_spec.lua
--
-- RCPL_AwardsPage_Rows (#113): which awards the Season awards page lists
-- for a search.

local mocks = require "spec.wow_mocks"

local AWARDED = {
    ["200"] = { ["Zed-Realm"] = "|cffa335ee|Hitem:200|h[Sword of Dawn]|h|r", ["Amy-Realm"] = "|cffa335ee|Hitem:200|h[Sword of Dawn]|h|r" },
    ["100"] = { ["Bob-Realm"] = "|cff0070dd|Hitem:100|h[Plain Helm]|h|r" },
}

describe("RCPL_AwardsPage_Rows", function()
    setup(function()
        mocks.loadAddonSources()
        _G.StaticPopupDialogs = {}
        _G.RCPL_HubPages = {}
        dofile("Modules/awardsPage.lua")
    end)

    it("lists every item by id with its raiders sorted", function()
        local rows = RCPL_AwardsPage_Rows(AWARDED, "")
        assert.are.equal(2, #rows)
        assert.are.equal("100", rows[1].id)
        assert.are.same({ "Amy-Realm", "Zed-Realm" }, rows[2].players)
        assert.are.equal("Sword of Dawn", rows[2].name)
    end)

    it("finds an item by name and keeps all its raiders", function()
        local rows = RCPL_AwardsPage_Rows(AWARDED, "sword")
        assert.are.equal(1, #rows)
        assert.are.equal(2, #rows[1].players)
    end)

    it("finds a raider and keeps only that raider", function()
        local rows = RCPL_AwardsPage_Rows(AWARDED, "zed")
        assert.are.equal(1, #rows)
        assert.are.same({ "Zed-Realm" }, rows[1].players)
    end)
end)
