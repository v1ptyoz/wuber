-- Mage portals as a Wuber Eats delivery (Wuber/Eats/Portals.lua, Wuber/Eats/PortalRun.lua and their screens), two windows:
-- the beacon says which capitals a Mage opens a portal to and the fee; one order end to end (order, accept, group, the fee,
-- the cast on the secure button, the word that it is open, the arrival as the proof); the refusals on both sides; and that
-- food and water, and older versions, are as before. Loaded by tests/run.lua; lua5.1 tests/run.lua "eats portals"
local T = ...
local test, eq, ok, H = T.test, T.eq, T.ok, T.H
local E = dofile(T.dir .. "/eats/lib.lua")(T)
local MAGE, BUYER = T.ANA, T.BEA
local S = H.state
local RUNE = 17032
local HORDE = { [11417] = true, [11418] = true, [11420] = true }
local DUROTAR = { mapID = 1411, x = 0.5, y = 0.3, zone = "Durotar", sub = "" }
local UNDERCITY = { mapID = 1458, x = 0.6, y = 0.4, zone = "Undercity", sub = "" }

local function two(opts)
	opts = opts or {}
	local w = T.newWorld({ tradeOrder = "real" })
	local m = E.mage(w, MAGE, { spot = DUROTAR, spells = opts.spells or HORDE })
	local b = T.rider(w, BUYER, { class = "WARRIOR", spot = DUROTAR, simple = opts.simple })
	T.settle(w)
	m:setBag(RUNE, opts.runes or 3)
	if opts.water ~= false then m:setBag(5350, 40) end
	local Em = m.W.Eats
	if opts.on ~= false then ok(Em.SetPortalsOn(true), "portals on") end
	if opts.food then Em.SignUp() Em.SetDelivering(true) end
	w:advance(3)
	return w, m, b, Em, b.W.Eats
end

local function row(b) return b.W.Eats.Couriers()[1] or {} end
local function order(w, b, key)
	local id, why, x = b.W.Eats.PlaceOrder(b.W.Key(MAGE), { { item = "p" .. key, stacks = 1 } })
	w:advance(1)
	return id, why, x
end
-- an accepted order for Undercity, both in one group
local function accepted(opts)
	local w, m, b, Em, Eb = two(opts)
	local id = order(w, b, "U")
	eq(Em.AcceptOrder(id), true, "the Mage accepts")
	w:advance(4)
	return w, m, b, Em, Eb, id
end
local function cast(w, m, spell)
	w:castTravel(m, spell, 10, "Portal")
	w:advance(11)
end
local function arrive(w, b, spot)
	w:placePlayer(b.player, spot)
	b:fire("ZONE_CHANGED_NEW_AREA")
	w:advance(3)
end
local function placed(con)
	con:ClearAllPoints()
	con:SetPoint("TOPLEFT", con:GetParent(), "TOPLEFT", 0, 0)
	return con
end

test("eats portals: contract (registered, deps, header, public names)", function()
	local _, w = T.contract("Eats.Portals", "tests/eats/portals_test.lua", {
		["W.Eats.PortalOf"] = "function", ["W.Eats.KnownPortals"] = "function", ["W.Eats.SetPortalsOn"] = "function",
		["W.Eats.PortalsReady"] = "function", ["W.Eats.PortalFee"] = "function",
	})
	T.clean(w)
	_, w = T.contract("Eats.PortalRun", "tests/eats/portals_test.lua", {
		["W.Eats.PortalMacro"] = "function", ["W.Eats.PortalOpen"] = "function", ["W.Eats.PortalDone"] = "function",
	})
	T.clean(w)
end)

test("eats portals: six capitals, three a side, each with its own letter, spell and map", function()
	local w, m = two()
	local side, seen = { A = {}, H = {} }, {}
	for _, p in ipairs(m.W.Eats.PORTALS) do
		side[p.side][p.name] = p.spell
		for _, k in ipairs({ p.key, p.spell, p.map }) do ok(not seen[k], "once only: " .. k) seen[k] = true end
	end
	eq(side.A.Stormwind, 10059) eq(side.A.Ironforge, 11416) eq(side.A.Darnassus, 11419)
	eq(side.H.Orgrimmar, 11417) eq(side.H.Undercity, 11418) eq(side.H["Thunder Bluff"], 11420)
	T.clean(w)
end)

test("eats portals: the beacon: off until switched on, learned ones only, a rune in the bags, the fee", function()
	local w, m, b, Em = two({ on = false, food = true, spells = { [11417] = true, [11418] = true } })
	eq(Em.PortalsOn(), false) eq(row(b).portals, "", "off by default")
	eq(#T.fields(T.msgs(w, "E", MAGE)[1]) <= 14, true, "no portal fields while off")
	eq(Em.KnownPortals(), "OU", "what she has learned")
	Em.SetPortalsOn(true)
	eq(Em.SetPortalFee(25000), true)
	w:advance(4)
	eq(row(b).portals, "OU", "the buyer hears the two she knows")
	eq(row(b).portalFee, 25000, "and the fee")
	eq(row(b).fee, 5000, "food and water keep their own fee")
	m:setBag(RUNE, 0)
	eq(Em.PortalsReady(), "", "no rune: nothing offered")
	Em.SetPortalFee(30000)
	w:advance(4)
	eq(row(b).portals, "", "the buyer hears that too")
	T.clean(w)
end)

test("eats portals: the wire: under 80 bytes, the other side's capitals never, malformed rows dropped", function()
	local w, m, _, Em = two()
	local long = { on = true, faction = "A", water = 999, food = 999, fee = 99999999, map = 99999, rank = 6, maxWater = 7, maxFood = 7,
		readyWater = 127, readyFood = 127, claim = "P12345678", portals = "SIDOUT", portalFee = 99999999, byScroll = true }
	local text = Em.EncodeBeacon(long)
	ok(#text < 80, "the longest beacon: " .. #text)
	local f = { select(2, m.W.Decode(text)) }
	if type(f[1]) == "table" then f = f[1] end
	local t = { "e1", "1", "H", "0", "0", "5000", "1411", "0", "", "", "", "", "SOU", "10000" }
	eq(Em.DecodeBeacon(t).portals, "OU", "Stormwind from a Horde Mage is nothing")
	t[14] = "x"
	eq(Em.DecodeBeacon(t).portals, "", "no fee: no portals, the rest of the beacon stands")
	t[14] = nil t[13] = nil
	eq(Em.DecodeBeacon(t).portals, "", "an older Mage")
	local function rows(s) local d = Em.Decode({ "o", "e1", "abc123", "1411", s }) return d and d.rows end
	eq(rows("pUx1")[1].item, "pU")
	for _, bad in ipairs({ "pUx2", "pUx1,wx1", "wx1,pUx1", "pUx1,pOx1", "pXx1", "px1", "pUUx1" }) do eq(rows(bad), nil, bad) end
	T.clean(w)
end)

test("eats portals: end to end: order, accept, group, cast, the word, arrival is the delivery", function()
	local w, m, b, Em, Eb, id = accepted()
	eq(Eb.Order(id).fee, 10000, "the fee per portal, 1g") eq(Em.Order(id).fee, 10000, "the same on her side")
	ok(m.W.InGroupWith(b.W.Key(BUYER)), "in one group")
	eq(Em.PortalMacro(), "/cast Portal: Undercity")
	-- the cast of another portal is not this order's
	cast(w, m, 11417)
	eq(Eb.PortalOpened(id), false, "another city: nothing")
	arrive(w, b, UNDERCITY)
	eq(Eb.Order(id).state, "accepted", "in the city without the portal: not delivered")
	arrive(w, b, DUROTAR)
	cast(w, m, 11418)
	eq(#E.sent(w, MAGE, "p"), 1, "one word that it is open")
	ok(Eb.PortalOpen(id), "the buyer knows")
	eq(Eb.Order(id).state, "accepted", "open is not delivered")
	arrive(w, b, UNDERCITY)
	eq(Eb.Order(id).state, "delivered") eq(Eb.Seen(id), "portal") eq(Em.Order(id).state, "delivered", "the Mage hears it")
	eq(#E.sent(w, BUYER, "g"), 1)
	w:advance(5)
	ok(not b.W.InGroup(), "the buyer has left the group")
	eq(Eb.Rate(id, 5), true, "and may rate")
	T.clean(w)
end)

test("eats portals: a trade is the fee, never the delivery", function()
	local w, m, b, Em, Eb, id = accepted()
	w:openTrade(m, b)
	w:advance(0.2)
	w:tradeMoney(b, 10000)
	w:tradeAccept(b) w:tradeAccept(m)
	w:advance(8)
	eq(Em.Order(id).state, "accepted") eq(Eb.Order(id).state, "accepted")
	eq(Em.Traded(id), true, "noted on her side") eq(Eb.Traded(id), true, "and on the buyer's")
	T.clean(w)
end)

test("eats portals: refusals: the city you are in, not offered, a changed fee; the Mage without a rune answers no", function()
	local w, m, b, Em, Eb = two({ spells = { [11418] = true } })
	local _, why, x = order(w, b, "O")
	eq(why, "mage", "she does not know Orgrimmar")
	_, why, x = Eb.PlaceOrder(b.W.Key(MAGE), { { item = "pU", stacks = 1 } }, 5000)
	eq(why, "fee") eq(x, 10000, "the fee asked now")
	w:placePlayer(b.player, UNDERCITY)
	_, why = order(w, b, "U")
	eq(why, "here")
	w:placePlayer(b.player, DUROTAR)
	m:setBag(RUNE, 0)
	local id = order(w, b, "U")
	eq(Eb.Order(id).state, "stock", "out of runes since the beacon")
	T.clean(w)
end)

test("eats portals: no macro in combat, out of the group or without a rune", function()
	local w, m, b, Em = accepted()
	m:setBag(RUNE, 0)
	eq(select(2, Em.PortalMacro()), "rune")
	m:setBag(RUNE, 1)
	w:enterCombat(m)
	eq(select(2, Em.PortalMacro()), "combat")
	w:leaveCombat(m)
	b.env.C_PartyInfo.LeaveParty()
	w:advance(1)
	eq(select(2, Em.PortalMacro()), "group")
	T.clean(w)
end)

test("eats portals: 'I got it' while the portal stands keeps the buyer in the group until it is gone", function()
	local w, m, b, Em, Eb, id = accepted()
	cast(w, m, 11418)
	eq(Eb.GotIt(id), true)
	w:advance(20)
	ok(b.W.InGroup(), "still in the group")
	w:advance(50)
	ok(not b.W.InGroup(), "and out of it afterwards")
	T.clean(w)
end)

test("eats portals: Done is the Mage's only after a cast, and counts for no title", function()
	local w, m, _, Em, _, id = accepted()
	eq(Em.PortalDone(id), false, "nothing opened yet")
	cast(w, m, 11418)
	local n = Em.TitleCount()
	eq(Em.PortalDone(id), true)
	eq(Em.Order(id).state, "delivered") eq(Em.TitleCount(), n)
	T.clean(w)
end)

-- the Drive tab's Portals card, wherever Drive shows it (its welcome or its console)
local function panel(c)
	c.W.db.coach = true
	c.W.UI.Show("Drive")
	c.world:advance(2)
	local d = c.W.Driver.ui
	for _, v in ipairs({ d.welcome.portals and d.welcome.portals.content or false, d.console.scroll.content }) do
		if v and v.wuberPortalPanel and H.visible(v.wuberPortalPanel) then return v.wuberPortalPanel end
	end
end
-- Ride home's Portals card
local function ride(c)
	c.W.db.coach = true
	c.W.db.advanced = true
	c.W.UI.Show("home")
	c.world:advance(2)
	c.W.UI.Refresh(true)
	c.world:advance(2)
	local s = c.W.Mod("UI.Kit").ui.screens.home
	for _, x in ipairs(S[c.env.UIParent].client.widgets) do if rawget(x, "wuberPortalCard") then return x.wuberPortalCard, s end end
end

test("eats portals: the two switches: only portals, only food, both; one off leaves the other", function()
	local w, m, b, Em, Eb = two()
	eq(Em.Delivering(), false) eq(Em.Working(), true)
	eq(row(b).portals, "OUT") eq(row(b).water, 0) eq(row(b).maxWater, 0, "nothing to drink from her")
	eq(#Eb.OpenCouriers(), 0, "no Mage for food or water") eq(Eb.OpenCourierCount(), 0)
	eq(select(2, Eb.PlaceOrder(b.W.Key(MAGE), { { item = "w", stacks = 1 } })) == nil, true)
	w:advance(2)
	eq(Eb.MyOrder("food").state, "busy", "a food order gets no from her")
	Em.SetDelivering(true) w:advance(3)
	eq(#Eb.OpenCouriers(), 1) eq(row(b).portals, "OUT", "both")
	Em.SetPortalsOn(false) w:advance(3)
	eq(#Eb.OpenCouriers(), 1) eq(row(b).portals, "", "food and water alone")
	eq((function() order(w, b, "U") return Eb.MyOrder("portal") end)(), nil, "no portal to order")
	Em.SetPortalsOn(true) Em.SetDelivering(false) w:advance(3)
	eq(#Eb.OpenCouriers(), 0) eq(row(b).portals, "OUT", "portals alone")
	Em.SetPortalsOn(false) w:advance(3)
	eq(#Eb.Couriers(), 0, "neither: she is gone at once")
	T.clean(w)
end)

test("eats portals: missed portal orders switch Portals off and leave Delivering on", function()
	local w, m, b, Em, Eb = two({ food = true })
	Em.TUNE.missedOff = 1
	order(w, b, "U")
	w:advance(Em.EATS.ANSWER_WAIT + 3)
	eq(Em.PortalsOn(), false, "off") eq(Em.Delivering(), true, "food and water go on")
	T.clean(w)
end)

test("eats portals: Drive: the switch, the fee, the order and the secure cast; nothing of it on the Eats console", function()
	if not T.HAVE_UI then return end
	local w, m, b, Em, Eb = two({ on = false })
	local p = panel(m)
	ok(p ~= nil, "the card is on Drive before driving is set up")
	local d = m.W.Driver.ui
	eq(m.W.Driver.Mode(), "welcome") ok(not H.visible(d.welcome.need) and H.visible(d.welcome.go), "in the welcome's place, over Set up driving")
	m:clickOn(p.switch) w:advance(3)
	eq(Em.PortalsOn(), true) eq(E.text(p.switch.label), m.W.L["Portals: on"]) eq(row(b).portals, "OUT", "the buyers hear it")
	m:setBag(RUNE, 0) Em.RefreshConsole()
	ok(E.says(p, m.W.L["You need a Rune of Portals."]), "no rune: said")
	m:setBag(RUNE, 3) Em.RefreshConsole()
	local id = order(w, b, "U")
	w:advance(1)
	local con = placed(E.console(m))
	ok(E.says(p, "Portal to Undercity"), "the order is on Drive") ok(not con.offer:IsShown(), "not on the Eats console")
	m:clickOn(p.offer.wuberOffers[1].accept)
	w:advance(4)
	eq(Em.Order(id).state, "accepted", "Accept on Drive")
	ok(not con.handover:IsShown() and not con.track:IsShown(), "nor its hand-over and map")
	local h, btn = p.handover.wuberHandover, m.env.WuberEatsPortalButton
	p = panel(m)
	m.W.UI.SyncSecure() w:advance(1) m.W.UI.SyncSecure()
	ok(H.visible(h.portal), "Portal to Undercity shows") ok(H.visible(btn), "with the secure button over it")
	eq(S[btn].attrs.macrotext, "", "empty before the click")
	local ran
	local set = btn.SetAttribute
	btn.SetAttribute = function(self, k, v) if k == "macrotext" and v ~= "" then ran = v end return set(self, k, v) end
	eq(m:clickOn(h.portal), btn, "the click lands on the secure button")
	eq(ran, "/cast Portal: Undercity") eq(S[btn].attrs.macrotext, "", "emptied after")
	btn.SetAttribute = nil
	w:enterCombat(m)
	ok(not H.visible(btn), "gone in combat") eq(#w.violations, 0)
	w:leaveCombat(m)
	T.clean(w)
end)

test("eats portals: Drive shows no such card to a Mage without a portal, nor to anybody else", function()
	if not T.HAVE_UI then return end
	local w, m, b = two({ on = false, spells = {} })
	eq(panel(m), nil) ok(H.visible(m.W.Driver.ui.welcome.need), "the usual welcome")
	eq(m.W.Eats.SetPortalsOn(true), false)
	eq(panel(b), nil)
	T.clean(w)
end)

test("eats portals: Ride: a pill per capital with the fee, Order, the status, the stars; the Eats card has none of it", function()
	if not T.HAVE_UI then return end
	local w, m, b, Em, Eb = two()
	local card = ride(b)
	ok(card and H.visible(card), "the Portals card on Ride home")
	eq(#card.shown, 3, "three capitals") ok(not H.visible(card.order), "nothing chosen: no Order")
	b:clickOn(card.picks[2]) w:advance(1)
	ok(E.text(card.order.label):find("1g", 1, true) ~= nil, "Order says the fee: " .. E.text(card.order.label))
	b:clickOn(card.order) w:advance(1)
	local o = Eb.MyOrder("portal") or {}
	eq(o.fee, 10000) eq(o.rows and o.rows[1].item, "pU") eq(Eb.MyOrder("food"), nil)
	ok(E.says(card, "Portal to Undercity") and H.visible(card.cancel), "the status and Cancel")
	local eats = E.card(b, 320)
	ok(not (eats and eats:IsShown()), "nothing for the Eats card to show")
	Em.AcceptOrder(o.id) w:advance(4)
	cast(w, m, 11418)
	arrive(w, b, UNDERCITY)
	card = ride(b)
	eq(Eb.Order(o.id).state, "delivered") ok(H.visible(card.back) and not H.visible(card.cancel), "arrived: the stars and Back")
	ok(E.says(card, Eb.HANDOVER_WORDS.prompt), "asked for stars")
	b:clickOn(card.back) w:advance(1)
	eq(#card.shown, 2, "back to the capitals, but the one she stands in")
	T.clean(w)
end)

test("eats portals: Ride: a searched capital shows only its portal, another place none", function()
	if not T.HAVE_UI then return end
	local w, _, b = two()
	local card = ride(b)
	b.W.UI.SetSearch("Undercity") w:advance(2)
	ok(H.visible(card), "Undercity searched") eq(#card.shown, 1) eq(card.shown[1].p.key, "U") ok(H.visible(card.order), "Order at once")
	b.W.UI.SetSearch("Felwood") w:advance(2)
	ok(not H.visible(card), "no portal goes to Felwood")
	b.W.UI.SetSearch("") w:advance(2)
	eq(#card.shown, 3)
	T.clean(w)
end)

test("eats portals: Ride in Simple mode: the row on Where to? leads to the card", function()
	if not T.HAVE_UI then return end
	local w, m, b = two({ simple = true })
	b.W.db.coach = true
	b.W.UI.Show("home") w:advance(3)
	local s = b.W.UI.state.screens.home
	ok(s.where and H.visible(s.where), "Where to? is up")
	local btn
	for _, x in ipairs(S[b.env.UIParent].client.widgets) do
		if S[x].kind == "frame" and rawget(x, "label") and rawget(x, "chevron") and E.text(x.label) == b.W.L["Order a portal"] and H.visible(x) then btn = x end
	end
	ok(btn ~= nil, "the row is there")
	if btn then b:clickOn(btn) w:advance(2) end
	local card
	for _, x in ipairs(S[b.env.UIParent].client.widgets) do card = card or rawget(x, "wuberPortalCard") end
	ok(card and H.visible(card), "and leads to the card")
	m.W.db.advanced = false
	eq(m.W.Mod("UI.Window").tabShown("Drive"), true, "the Mage's Drive tab is there in Simple mode")
	T.clean(w)
end)

test("eats portals: a delivered portal is in no Eats history, money or title, but in the Mage's week on Drive (#1282)", function()
	if not T.HAVE_UI then return end
	local w, m, b, Em, Eb, id = accepted()
	local n = Em.TitleCount()
	cast(w, m, 11418)
	arrive(w, b, UNDERCITY)
	eq(Eb.Order(id).state, "delivered")
	for _, x in ipairs({ { Em, "mage" }, { Eb, "buyer" } }) do
		eq(x[1].BookSum(x[2]).n, 0, x[2] .. ": nothing in the Eats tab") eq(#x[1].BookLog(x[2]), 0)
		eq(x[1].BookSum("p" .. x[2]).week.fee, 10000, x[2] .. ": kept as a portal")
	end
	eq(Em.TitleCount(), n, "no Eats title counts it")
	local p = panel(m)
	ok(E.text(p.earned):find("1g", 1, true) ~= nil, "the week on Drive: " .. E.text(p.earned))
	T.clean(w)
end)

---------------------------------------------------------------------------
-- The scroll (Scroll of Liminal Passage): the Mage comes at once when both rest at an Inn or in a city
---------------------------------------------------------------------------
local SCROLL = 213548
local ORGRIMMAR = { mapID = 1454, x = 0.5, y = 0.5, zone = "Orgrimmar", sub = "" }
local function rest(c, yes)
	c.env.IsResting = function() return yes end
	c:fire("PLAYER_UPDATE_RESTING")
end

test("eats portals scroll: the beacon says it only with a ready scroll, at an Inn, and with portals on", function()
	local w, m, b, Em = two({ on = false })
	local function heard()
		w:advance(Em.EATS.BEACON_EVERY + 2)
		return row(b).byScroll
	end
	Em.SetPortalsOn(true)
	eq(heard(), nil, "no scroll")
	m:setBag(SCROLL, 1)
	eq(heard(), nil, "a scroll, not at an Inn")
	local before = #T.msgs(w, "E", MAGE)
	rest(m, true) w:advance(3)
	ok(#T.msgs(w, "E", MAGE) <= before + 1, "no beacon of its own for it")
	eq(heard(), true, "both")
	m:setBag(SCROLL, 0)
	eq(heard(), nil, "used up")
	m:setBag(SCROLL, 1)
	Em.SetPortalsOn(false) Em.SignUp() Em.SetDelivering(true)
	eq(heard(), nil, "food only: not said")
	T.clean(w)
end)

test("eats portals scroll: who comes first: here soon (zone or scroll), then the fee, then the scroll at an Inn", function()
	if not T.HAVE_UI then return end
	local w, _, b, _, Eb = two()
	local function mage(key, fee, zone, scroll) return { key = key, name = key, portals = "U", portalFee = fee, sameZone = zone, byScroll = scroll } end
	local far, zone, scroll = mage("far", 100, false), mage("zone", 5000, true), mage("scroll", 5000, false, true)
	local wanted = b.W.Mod("UI.Eats.Portal").wanted
	local list
	Eb.Couriers = function() return list end
	local function first(...) list = { ... } return wanted("Undercity")[1].c.key end
	rest(b, true)
	eq(first(far, zone, scroll), "scroll", "at an Inn: the scroll wins a tie, and both beat a far Mage")
	rest(b, false)
	eq(first(far, scroll, zone), "zone", "outside: the one in this zone wins the tie")
	eq(first(far, scroll), "scroll", "a scroll still beats a long way")
	eq(first(mage("dear", 9000, false, true), zone), "zone", "the lower fee of the two")
	eq(first(far), "far", "a far Mage is better than none")
	T.clean(w)
end)

test("eats portals scroll: Ride says 'at once' at an Inn, else to go to one; the accepted order says it too", function()
	if not T.HAVE_UI then return end
	local w, m, b, Em, Eb = two({ on = false })
	m:setBag(SCROLL, 1) rest(m, true)
	Em.SetPortalsOn(true) w:advance(3)
	local card = ride(b)
	b.W.UI.SetSearch("Undercity") w:advance(2)
	local WO = Eb.PORTAL_WORDS
	ok(E.says(card, WO.goInn) and not E.says(card, WO.atOnce), "outside: go to an Inn")
	rest(b, true) w:advance(1)
	ok(E.says(card, WO.atOnce) and not E.says(card, WO.goInn), "at an Inn: at once")
	b:clickOn(card.order) w:advance(1)
	Em.AcceptOrder(Eb.MyOrder("portal").id) w:advance(2)
	ok(E.says(card, Eb.SHOP_WORDS.innBuyerAt), "accepted, at an Inn")
	rest(b, false) w:advance(1)
	ok(E.says(card, Eb.SHOP_WORDS.innBuyerWait), "accepted, outside")
	T.clean(w)
end)

test("eats portals scroll: 'Go to <buyer> by scroll': the secure button only when it can work, once, never in combat", function()
	if not T.HAVE_UI then return end
	local w, m, b, Em, Eb = two()
	w:placePlayer(m.player, ORGRIMMAR)
	m:setBag(SCROLL, 1) rest(m, true) rest(b, false)
	local id = order(w, b, "U")
	Em.AcceptOrder(id) w:advance(4)
	eq(select(2, Em.ScrollMacro()), "buyer", "the buyer is outside")
	rest(b, true) w:advance(20)
	eq(Em.Order(id).buyerResting, true)
	eq(Em.ScrollMacro(), "/use [@party1] item:213548")
	rest(m, false)
	eq(select(2, Em.ScrollMacro()), "rest")
	local p = panel(m)
	local h, btn = p.handover.wuberHandover, m.env.WuberEatsScrollButton
	ok(H.visible(h.scroll) and E.says(p, m.W.L["Your scroll works only from an Inn or a city."]), "the pill and why not")
	m.W.UI.SyncSecure()
	ok(not H.visible(btn), "no secure button over it")
	rest(m, true) w:advance(1)
	m.W.UI.SyncSecure() w:advance(1) m.W.UI.SyncSecure()
	ok(H.visible(btn), "now there is")
	local ran
	local set = btn.SetAttribute
	btn.SetAttribute = function(self, k, v) if k == "macrotext" and v ~= "" then ran = v end return set(self, k, v) end
	eq(m:clickOn(h.scroll), btn, "the click lands on it")
	eq(ran, "/use [@party1] item:213548") eq(S[btn].attrs.macrotext, "", "emptied after")
	btn.SetAttribute = nil
	local u = w.used and w.used[1] or {}
	eq(#(w.used or {}), 1) eq(u.item, SCROLL) eq(u.on, BUYER, "used on the buyer") eq(u.by, MAGE)
	w:enterCombat(m)
	ok(not H.visible(btn), "gone in combat") eq(select(2, Em.ScrollMacro()), "combat") eq(#w.violations, 0)
	w:leaveCombat(m)
	w:placePlayer(m.player, DUROTAR) m:fire("ZONE_CHANGED_NEW_AREA") w:advance(1)
	eq(Em.ScrollOffered(Em.Order(id)), false, "in the buyer's zone: no scroll is wasted")
	ok(not H.visible(h.scroll), "and no pill")
	w:placePlayer(m.player, ORGRIMMAR)
	b.env.C_PartyInfo.LeaveParty() w:advance(1)
	eq(select(2, Em.ScrollMacro()), "group")
	Em.RefreshConsole()
	ok(not H.visible(h.scroll), "out of the group: the invite first")
	T.clean(w)
end)
