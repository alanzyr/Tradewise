-- The checks of tools/test.js. TW is the addon's shared table.
local fails, n = 0, 0
local function ok(what, cond, got)
  n = n + 1
  if cond then print('ok   ' .. what) else fails = fails + 1; print('FAIL ' .. what .. (got ~= nil and ('  (got ' .. tostring(got) .. ')') or '')) end
end
local function plain(s) return (tostring(s):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
local function has(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end

fire('ADDON_LOADED', 'Tradewise')
ok('saved data is set up, every feature on but sharing', TW.db and TW.on('tooltip') and TW.on('tips') and TW.on('history') and TW.on('ahbutton') and not TW.on('share'))
ok('an event the game does not know is noted and does not stop the addon', has(TW.unknownEvents, 'AUCTION_CANCELED') and TW.Mine ~= nil and TW.ui ~= nil)
ok('money: gold, silver, copper', plain(TW.money(123456)) == '12g 34s' and plain(TW.money(506)) == '5s 06c' and plain(TW.money(7)) == '7c', plain(TW.money(123456)))
ok('prices are read and written as text', TW.parseMoney('1g 20s 5c') == 12005 and TW.parseMoney('80s') == 8000 and TW.parseMoney('1.5') == 15000 and TW.parseMoney('abc') == nil and TW.moneyText(12005) == '1g 20s 5c', TW.moneyText(12005))

-- market value: the cheapest 30 % of the units, a jump in price ends the count early
local mkt, min, qty = TW.Prices.market({ { 100, 10 }, { 110, 10 }, { 500, 80 } })
ok('market value ignores the dear majority', mkt == 105 and min == 100 and qty == 100, mkt)
mkt = TW.Prices.market({ { 10, 1 }, { 100, 50 }, { 105, 49 } })
ok('one cheap unit does not set the market value', mkt > 90, mkt)

ITEMS[100] = { 'Vendor Trash Gem', 1, 500, true }
ITEMS[200] = { 'Arcanite Bar', 1, 100, true }
ITEMS[300] = { 'Black Lotus', 2, 0, true }
ITEMS[400] = { 'Epic Sword', 3, 0, false }
local function market(day)
  AUCTIONS = {}
  local function add(id, units, price, times) for _ = 1, (times or 1) do auction(id, units, price) end end
  add(100, 10, 100, 5)                                   -- 100 each, a vendor pays 500
  add(200, 1, day == 6 and 400000 or 300000, 60)         -- 30 g each, 40 g on day 6
  if day == 6 then add(200, 20, 150000, 1) end           -- and one lot of 20 at half the normal price
  add(300, 1, 1000000 + day * 150000, 55)                -- climbs every day
  add(400, 1, 5000000, 2)
end

ok('no scan with the auction house closed', TW.Scan.start() == false)
fire('AUCTION_HOUSE_SHOW')
market(1)
ok('a scan starts', TW.Scan.start() == true and TW.Scan.state ~= 'idle')
run(60)
local realm = TW.realm()
ok('no answer to the fast scan: the price list is read instead, to its end', TW.Scan.state == 'idle' and TW.db.diag.mode == 'browse' and TW.db.diag.items == 4 and TW.db.diag.entries == 4, TW.db.diag.mode)
local sword = realm.items[400]
ok('the price list gives the lowest price and how many', sword.min == 5000000 and sword.qty == 2 and sword.brief == true, sword.min)
local gem = realm.items[100]
ok('the lookup asks with the key the price list gave', LASTKEY and LASTKEY.itemID == 100 and LASTKEY.itemLevel == 7 and TW.db.diag.refinedOk == 1)
ok('what looks like a tip is looked up: every unit is known', TW.db.diag.refined == 1 and gem.brief == nil and gem.min == 100 and gem.qty == 50 and #gem.lad == 2 and gem.lad[2] == 50, gem.qty)
local tips = TW.Tips.build()
ok('day 1: a vendor tip, and nothing else', #tips == 1 and tips[1].kind == 'vendor' and tips[1].units == 50 and tips[1].cost == 5000 and tips[1].profit == 20000, #tips)

-- five more days, with the fast scan: every auction in one go, the buyout of a row being that of the whole lot
for day = 2, 6 do
  NOW = NOW + 86400
  market(day)
  CAN_ALL = true
  QUERIES = 0
  TW.Scan.start()
  run(30)
end
ok('fast scan: one query, every auction read', TW.db.diag.mode == 'all' and QUERIES == 1 and TW.db.diag.auctions == 123, TW.db.diag.auctions)
ok('fast scan: the buyout is read as that of the lot', TW.db.diag.perUnit == false and realm.items[100].min == 100 and realm.items[200].min == 150000, realm.items[200].min)
local bar = realm.items[200]
ok('six days of history', TW.Prices.days(bar) == 6 and TW.Prices.realmDays() == 6, TW.Prices.days(bar))
local normal, days = TW.Prices.average(bar, 1, 14)
ok('normal price leaves today out', normal == 300000 and days == 5, normal)
tips = TW.Tips.build()
local deal, rising
for _, t in ipairs(tips) do if t.kind == 'deal' then deal = t elseif t.kind == 'rising' then rising = t end end
ok('a deal: 20 bars at half the normal price', deal and deal.id == 200 and deal.units == 20 and deal.cost == 3000000 and deal.profit == 20 * 285000 - 3000000, deal and deal.profit)
ok('no trend before seven days', rising == nil)

-- day 7: a game where the buyout of a row is the price of one unit; lots of different sizes give it away
NOW = NOW + 86400; market(7); auction(100, 3, 100); auction(200, 5, 300000)
CAN_ALL, PER_UNIT = true, true
TW.Scan.start(); run(30)
ok('fast scan: a buyout per unit is recognised from the data', TW.db.diag.perUnit == true and realm.items[100].min == 100 and realm.items[200].min == 300000, realm.items[100].min)
PER_UNIT = false
tips = TW.Tips.build()
rising = nil
for _, t in ipairs(tips) do if t.kind == 'rising' and t.id == 300 then rising = t end end
ok('day 7: Black Lotus is rising', rising and rising.change >= 25, rising and rising.change)

-- a second scan on the same day (the fast one is not allowed yet) does not add a day
market(7)
TW.Scan.start(); run(60)
ok('two scans on one day are one day of history', TW.db.diag.mode == 'browse' and TW.Prices.days(bar) == 7, TW.Prices.days(bar))

-- tooltip
TIPFN(GameTooltip, { id = 100 })
local text = plain(table.concat(GameTooltip.lines or {}, ' / '))
ok('tooltip shows the price and the vendor note', text:find('lowest buyout = 1s 00c', 1, true) and text:find('Under the vendor price', 1, true), text)
TW.setModule('tooltip', false)
GameTooltip.lines = nil
TIPFN(GameTooltip, { id = 100 })
ok('tooltip off: nothing added', rawget(GameTooltip, 'lines') == nil)
TW.setModule('tooltip', true)

-- the window
TW.ui.show()
ok('window: the price list has the four items', #TW.ui.list.data == 4 and TW.ui.list.data[1].name == 'Arcanite Bar', #TW.ui.list.data)
TW.ui.search = 'lotus'; TW.ui.refresh()
ok('search narrows the list', #TW.ui.list.data == 1 and TW.ui.list.data[1].id == 300)
TW.ui.showTab('tips')
ok('window: the tips list is filled', #TW.ui.tipList.data >= 2 and TW.ui.tipList.data[1].note ~= nil, #TW.ui.tipList.data)
TW.setModule('tips', false)
ok('tips off: the Tips tab is gone', TW.ui.tab == 'prices' and not TW.ui.tabs.tips:IsShown())
TW.setModule('tips', true)
SlashCmdList['TRADEWISE']('probe')
ok('/tw probe saves what the game has', TW.db.probe and TW.db.probe.has.C_AuctionHouse == 'table' and TW.db.probe.fn.C_TradeSkillUI ~= nil and has(TW.db.probe.unknownEvents, 'AUCTION_CANCELED'))

-- ===== selling =====
BAGS[0][1], BAGS[0][2], BAGS[0][3], BAGS[0][4], BAGS[0][6] = { 200, 20 }, { 200, 5 }, { 100, 3 }, { 400, 1 }, { 300, 1, true }
local bags = TW.Sell.bags()
local carried
for _, b in ipairs(bags) do if b.id == 200 then carried = b end end
ok('bags: three items you can sell, 25 bars; the bound one is left out', #bags == 3 and carried.count == 25 and carried.slot == 1, #bags)
local live
QUERIES = 0
TW.Scan.lookup(200, 'Arcanite Bar', function(res) live = res end)
run(10)
ok('one item is looked up: 60 bars, lowest 30 g', live and live.commodity == true and live.units == 60 and live.other == 300000 and live.mine == nil and QUERIES == 1, live and live.units)
local price, why = TW.Sell.price(200, live)
ok('the price is one copper under the lowest', price == 299999, price)
COPPER = false
ok('where the auction house takes no copper the step is one silver', TW.Sell.price(200, live) == 299900, TW.Sell.price(200, live))
COPPER = true
auction(200, 1, 290000, true)
TW.Scan.lookup(200, 'Arcanite Bar', function(res) live = res end)
run(10)
ok('your own cheapest auction is not undercut', live.mine == 290000 and TW.Sell.price(200, live) == 290000, live.mine)
local normal200 = TW.Prices.average(TW.Prices.get(200), 1, 14)
price, why = TW.Sell.price(200, { other = 100000, units = 5 })
ok('a price far under normal stops at the floor', price == math.floor(normal200 * 0.5 + 0.5) and why:find('50 %%'), price)
ok('more than you carry is refused', TW.Sell.post(200, 40, 299999, 2) == false and #POSTS == 0)
ok('a commodity is posted by the unit', TW.Sell.post(200, 20, 299999, 2) == true and #POSTS == 1 and POSTS[1].kind == 'commodity' and POSTS[1].id == 200 and POSTS[1].qty == 20 and POSTS[1].unit == 299999 and POSTS[1].duration == 2, POSTS[1] and POSTS[1].unit)
ok('an item is posted with a bid and a buyout', TW.Sell.post(400, 1, 5000000, 3) == true and POSTS[2].kind == 'item' and POSTS[2].unit == 5000000 and POSTS[2].bid == 4750000 and POSTS[2].duration == 3, POSTS[2] and POSTS[2].bid)

-- ===== the buy list =====
TW.Buy.set(200, 295000)
local rows = TW.Buy.rows()
ok('buy list: what the last look saw under the price', #rows == 1 and rows[1].units == 1 and rows[1].cost == 290000 and TW.Buy.hits() == 1, rows[1] and rows[1].units)
SlashCmdList['TRADEWISE']('buy |cffffffff|Hitem:300::::|h[Black Lotus]|h|r 2g 50s')
ok('/tw buy puts an item on the list', TW.Buy.has(300) == 25000, TW.Buy.has(300))
SlashCmdList['TRADEWISE']('buy |cffffffff|Hitem:300::::|h[Black Lotus]|h|r off')
ok('/tw buy ... off takes it away', TW.Buy.has(300) == nil)

-- ===== crafting =====
local function slot(id, count, kind, required) return { reagents = { { itemID = id } }, quantityRequired = count, reagentType = kind or 1, required = required ~= false } end
RECIPES = {
  [1] = { name = 'Transmute: Arcanite', outputItemID = 200, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = { slot(100, 10), slot(300, 1), slot(999, 1, 3, false) } },
  [2] = { name = 'Mystery Flask', outputItemID = 300, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = { slot(999, 2) } },
  [3] = { name = 'Enchant Boots - Minor Speed', reagentSlotSchematics = { slot(100, 2), slot(300, 1) } },
}
fire('TRADE_SKILL_SHOW')
local crafts = TW.Craft.rows()
local lotus = TW.Prices.get(300).min
ok('crafting: materials, value and profit; optional materials left out', TW.Craft.count() == 3 and crafts[1].id == 200 and crafts[1].cost == 100 * 10 + lotus and crafts[1].profit == math.floor(290000 * 0.95 - crafts[1].cost + 0.5), crafts[1] and crafts[1].cost)
local flask, ench
for _, c in ipairs(crafts) do if c.name == 'Mystery Flask' then flask = c elseif c.name == 'Enchant Boots - Minor Speed' then ench = c end end
ok('crafting: a material without a price leaves the profit open', flask and flask.profit == nil and #flask.missing == 1)
ok('crafting: an enchant shows its material cost and no profit', ench and ench.noItem and ench.id == nil and ench.cost == 200 + lotus and ench.profit == nil and crafts[#crafts].noItem == true, ench and ench.cost)

-- ===== the ledger =====
MAIL = { { 'seller', 'Arcanite Bar', 285000 }, { 'buyer', 'Something', 0 } }
fire('MAIL_SHOW')
TakeInboxMoney(1)
AutoLootMailItem(1)
local sum = TW.Ledger.sum(1)
ok('ledger: a sale is recorded once, with its item', sum.soldN == 1 and sum.sold == 285000 and TW.Ledger.recent(5)[1].id == 200, sum.soldN)
fire('PLAYER_MONEY')
ok('ledger: gold of today', TW.Ledger.gold(7) == 500000)
TW.setModule('ledger', false)
MAIL = { { 'seller', 'Arcanite Bar', 1 } }; fire('MAIL_SHOW'); TakeInboxMoney(1)
ok('ledger off: nothing recorded', TW.Ledger.sum(1).soldN == 1)
TW.setModule('ledger', true)
MAIL = { { 'buyer', 'Black Lotus', 40000, 90000 }, { 'buyer', 'Arcanite Bar', 300000, 300000 } }
fire('MAIL_SHOW')
TakeInboxItem(1); TakeInboxItem(2)
ok('ledger: an auction won by a bid is recorded, a buyout mail is not', TW.Ledger.sum(1).boughtN == 1 and TW.Ledger.recent(1)[1].a == 40000 and TW.Ledger.recent(1)[1].id == 300, TW.Ledger.sum(1).boughtN)

-- ===== buying in the window =====
auction(200, 5, 250000)                     -- somebody's five bars under the price
TW.Buy.set(200, 260000)
local found
TW.Buy.find(200, function(count, units, cost) found = { count, units, cost } end)
run(10)
ok('Find: five bars under the price, your own auction not counted', found and found[1] == 1 and found[2] == 5 and found[3] == 1250000, found and found[2])
MONEY = 5000000
local step, line = TW.Buy.buy(200)
ok('Buy, a commodity: the first click asks for the price', step == true and #CONFIRMED == 0 and line:find('Click Buy again', 1, true), line)
ok('Buy: a click before the price has come does nothing', TW.Buy.buy(200) == false and #CONFIRMED == 0)
run(1)
ok('the price from the auction house is taken in', TW.Buy.quote and TW.Buy.quote.total == 1250000)
MONEY = 500000
step, line = TW.Buy.buy(200)
ok('Buy: not without the gold', step == false and line:find('You do not have', 1, true) and #CONFIRMED == 0, line)
MONEY = 5000000
PRICE_JUMP = 500000
TW.Buy.buy(200); run(1)
step, line = TW.Buy.buy(200)
ok('Buy: not when the price has gone over your limit', step == false and line:find('over your limit', 1, true) and #CONFIRMED == 0, line)
PRICE_JUMP = nil
TW.Buy.find(200, function() end); run(10)
TW.Buy.buy(200); run(1)
local before = TW.Ledger.sum(1).boughtN
step = TW.Buy.buy(200)
run(1)
ok('Buy: the second click confirms, and it lands in the ledger', step == true and #CONFIRMED == 1 and CONFIRMED[1].qty == 5 and TW.Ledger.sum(1).boughtN == before + 1 and TW.Ledger.recent(1)[1].a == 1250000 and TW.Ledger.recent(1)[1].c == 5, #CONFIRMED)
local mineSword = auction(400, 1, 4000000, true)
TW.Buy.set(400, 6000000)
TW.Buy.find(400, function(count, units, cost) found = { count, units, cost } end)
run(10)
ok('Find, an item sold auction by auction: two swords, yours not counted', found[1] == 2 and found[2] == 2 and found[3] == 10000000 and TW.Buy.found.commodity == false, found[1])
MONEY = 20000000
step, line = TW.Buy.buy(400)
ok('Buy, an item: one auction a click, bought out', step == true and BIDS[#BIDS].bid == 5000000 and BIDS[#BIDS].auction ~= mineSword and #TW.Buy.found.list == 1, line)
ok('Buy: the buyout lands in the ledger', TW.Ledger.recent(1)[1].k == 'b' and TW.Ledger.recent(1)[1].a == 5000000 and TW.Ledger.recent(1)[1].id == 400)
TW.Buy.buy(400)
step, line = TW.Buy.buy(400)
ok('Buy: nothing left under the price', step == false and line:find('Press Find again', 1, true), line)
ok('Buy needs Find first', TW.Buy.buy(200) == false)

-- ===== your own auctions =====
OWNED = {
  { auctionID = 901, itemKey = { itemID = 200 }, status = 0, quantity = 1, buyoutAmount = 290000 },
  { auctionID = 902, itemKey = { itemID = 100 }, status = 0, quantity = 10, buyoutAmount = 200 },
  { auctionID = 903, itemKey = { itemID = 300 }, status = 1, quantity = 1, buyoutAmount = 5000000 },
}
local mine = TW.Mine.rows()
ok('own auctions: two running, the sold one left out', #mine == 2)
ok('own auctions: the last prices seen hint at undercuts', mine[1].id == 200 and mine[1].undercut and not mine[1].checked and mine[2].id == 100 and mine[2].undercut, mine[1].id)
ok('own auctions: nothing is cancelled on a hint', TW.Mine.cancelNext() == false and #CANCELLED == 0)
local checkEnd = 'running'
TW.Mine.check(function() end, function(reason) checkEnd = reason end)
run(30)
mine = TW.Mine.rows()
ok('own auctions: checked on the auction house', checkEnd == nil and mine[1].id == 100 and mine[1].checked and mine[1].undercut and mine[1].other == 100 and mine[2].checked and not mine[2].undercut, tostring(checkEnd))
local okCancel, what = TW.Mine.cancelNext()
ok('own auctions: the undercut one is cancelled', okCancel == true and what == 'Vendor Trash Gem' and CANCELLED[1] == 902, tostring(what))

-- ===== sharing =====
fire('CHAT_MSG_ADDON', 'Tradewise', 'P1;' .. NOW .. ';555,1200,1300,40', 'GUILD', 'Friend-Testrealm')
ok('sharing off: prices from others are ignored', TW.Prices.get(555) == nil)
TW.setModule('share', true)
ok('sharing on: says hello to the guild', SENT[#SENT] == 'H1', SENT[#SENT])
fire('CHAT_MSG_ADDON', 'Tradewise', 'H1', 'GUILD', 'Friend-Testrealm')
ok('a hello is answered', SENT[#SENT] == 'H2' and TW.Share.peer == true)
local mine200 = TW.Prices.get(200).min
fire('CHAT_MSG_ADDON', 'Tradewise', 'P1;' .. (NOW - 3600) .. ';555,1200,1300,40;200,1,1,1;junk;777,0,5,5', 'GUILD', 'Friend-Testrealm')
local shared = TW.Prices.get(555)
ok('a shared price is taken in, with who sent it', shared and shared.min == 1200 and shared.mkt == 1300 and shared.qty == 40 and shared.from == 'Friend' and TW.Prices.days(shared) == 1, shared and shared.min)
ok('an older shared price does not replace yours, and junk is dropped', TW.Prices.get(200).min == mine200 and TW.Prices.get(777) == nil)
fire('CHAT_MSG_ADDON', 'Tradewise', 'P1;' .. NOW .. ';556,1,1,1', 'WHISPER', 'Stranger')
fire('CHAT_MSG_ADDON', 'Tradewise', 'P1;' .. (NOW - 5 * 86400) .. ';557,1,1,1', 'GUILD', 'Friend')
ok('only the guild channel counts, and nothing older than two days', TW.Prices.get(556) == nil and TW.Prices.get(557) == nil)
SENT = {}
TW.Scan.start()
run(90)
local priceMsgs, has555 = 0, false
for _, m in ipairs(SENT) do if m:sub(1, 3) == 'P1;' then priceMsgs = priceMsgs + 1; if m:find(';555,', 1, true) then has555 = true end end end
ok('after a scan your prices go out, the borrowed ones do not', TW.Scan.state == 'idle' and priceMsgs == 1 and not has555 and #TW.Share.queue == 0, priceMsgs)
TW.setModule('share', false)

-- ===== fees, the minimap button, the window =====
DEPOSIT = 150
local net0 = TW.Ledger.sum(1).net
ok('a post from the Sell tab books its deposit', TW.Sell.post(100, 3, 600, 1) == true and TW.Ledger.sum(1).fees == 150 and TW.Ledger.sum(1).net == net0 - 150 and TW.Ledger.recent(1)[1].k == 'f', TW.Ledger.sum(1).fees)
DEPOSIT = 0
Minimap = CreateFrame('Frame')
fire('PLAYER_LOGIN')
TW.setModule('minimap', false); TW.setModule('minimap', true)
TW.ui.search = ''
for _, tab in ipairs({ 'buy', 'craft', 'ledger', 'settings', 'mine', 'prices', 'sell' }) do TW.ui.showTab(tab) end
ok('window: every tab draws', #TW.ui.buyList.data == 2 and #TW.ui.craftList.data == 3 and #TW.ui.ledgerList.data >= 4 and #TW.ui.sellList.data == 3 and #TW.ui.mineList.data == 2, #TW.ui.ledgerList.data)
local row = TW.ui.sellList.rows[1]
ok('sell list: the most valuable first', rawget(row, 'd') and row.d.id == 200, rawget(row, 'd') and row.d.id)
row.scripts.OnClick(row, 'LeftButton')
run(10)
ok('sell tab: the lookup asks with the key of the item you carry', LASTKEY.itemLevel == 60)
ok('sell tab: a click checks the price and fills it in', TW.ui.sell.id == 200 and TW.ui.sell.price:GetText() == '29g' and TW.ui.sell.qty:GetText() == '25', TW.ui.sell.price:GetText())
local posts = #POSTS
TW.ui.sell.post.scripts.OnClick(TW.ui.sell.post)
ok('sell tab: Post posts what the boxes say', #POSTS == posts + 1 and POSTS[#POSTS].unit == 290000 and POSTS[#POSTS].qty == 25)
local prow
TW.ui.showTab('prices')
for _, r in ipairs(TW.ui.list.rows) do local d = rawget(r, 'd'); if d and d.id == 300 then prow = r end end
prow.scripts.OnClick(prow, 'RightButton')
ok('prices: a right-click puts the item on the buy list', TW.Buy.has(300) ~= nil)
TW.ui.showTab('sell')
TW.setModule('sell', false)
ok('Sell off takes the Sell and Auctions tabs away', TW.ui.tab == 'prices' and not TW.ui.tabs.sell:IsShown() and not TW.ui.tabs.mine:IsShown())
TW.setModule('sell', true)

-- a fast scan that stays silent twice is not tried a third time
TW.db.allSilent, TW.db.lastAll = 0, 0
CAN_ALL = false
for _ = 1, 2 do TW.db.lastAll = 0; TW.Scan.start(); run(120) end
TW.db.lastAll = 0; TW.Scan.start(); run(1)
ok('the fast scan is given up after two silent tries', TW.db.allSilent == 2 and TW.Scan.state ~= 'waitAll', TW.db.allSilent)
run(120)

-- closing the auction house ends a scan
TW.Scan.start()
fire('AUCTION_HOUSE_CLOSED')
run(1)
ok('closing the auction house ends the scan', TW.Scan.state == 'idle')

-- a game without these auction house functions
local keep = C_AuctionHouse
C_AuctionHouse = nil
fire('AUCTION_HOUSE_SHOW')
ok('without the scan functions the scan says so', TW.Scan.start() == false and CHAT[#CHAT]:find('/tw probe', 1, true))
ok('and the other parts stay quiet', #TW.Mine.rows() == 0 and TW.Sell.post(200, 1, 1, 1) == false)
C_AuctionHouse = keep

-- an error in one of the addon's own handlers is told, not swallowed
local chat0 = #CHAT
TW.listen('TEST_ERROR', function() error('boom') end)
TW.fire('TEST_ERROR'); TW.fire('TEST_ERROR')
ok('an error in the addon is written to chat once and to the saved log', #CHAT == chat0 + 1 and CHAT[#CHAT]:find('boom', 1, true) and TW.db.log[#TW.db.log]:find('ERROR', 1, true), CHAT[#CHAT])
local logged = table.concat(TW.db.log, '\n')
ok('the saved log tells what was asked and what came back', logged:find('lookup ask 200', 1, true) and logged:find('lookup done 200', 1, true) and logged:find('post 200 qty', 1, true) and logged:find('PostCommodity', 1, true) and #TW.db.log <= 80, #TW.db.log)
TW.Prices.wipe()
ok('forgetting the prices empties the realm', TW.Prices.count() == 0)
print(fails == 0 and ('all ' .. n .. ' checks passed') or (fails .. ' of ' .. n .. ' checks FAILED'))
return fails
