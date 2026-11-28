require "spec.wow_mocks"
dofile("Modules/characterShare.lua")

local function payload(key) return { v = 1, key = key, data = { crests = {} } } end

describe("character share", function()
    it("adds the realm to a same-realm sender", function()
        assert.equals("Kat-Stormrage", RCPL_Share_Normalize("Kat", "Stormrage"))
        assert.equals("Kat-Area52", RCPL_Share_Normalize("Kat-Area52", "Stormrage"))
        assert.is_nil(RCPL_Share_Normalize("", "Stormrage"))
    end)

    it("accepts a character's own data", function()
        local key = RCPL_Share_Validate("Kat", payload("Kat-Stormrage"), "Me-Stormrage", "Stormrage")
        assert.equals("Kat-Stormrage", key)
    end)

    it("refuses data claimed for someone else's character", function()
        local key, why = RCPL_Share_Validate("Kat", payload("Rex-Stormrage"), "Me-Stormrage", "Stormrage")
        assert.is_nil(key)
        assert.equals("not that character's own data", why)
    end)

    it("refuses malformed payloads and our own echo", function()
        assert.is_nil(RCPL_Share_Validate("Kat", { v = 2, key = "Kat-Stormrage", data = {} }, "Me-Stormrage", "Stormrage"))
        assert.is_nil(RCPL_Share_Validate("Kat", nil, "Me-Stormrage", "Stormrage"))
        assert.is_nil(RCPL_Share_Validate("Me", payload("Me-Stormrage"), "Me-Stormrage", "Stormrage"))
    end)

    it("drops copies older than 14 days only", function()
        local day = 24 * 60 * 60
        local g = { Old = { receivedAt = 0 }, New = { receivedAt = 13 * day }, Bad = "x" }
        assert.equals(2, RCPL_Share_Prune(g, 15 * day))
        assert.is_nil(g.Old)
        assert.is_nil(g.Bad)
        assert.is_table(g.New)
    end)

    it("extracts only the shareable fields", function()
        local d = RCPL_Share_Extract({ crests = { 1 }, vault = {}, secret = "no" })
        assert.is_table(d.crests)
        assert.is_nil(d.secret)
    end)
end)
