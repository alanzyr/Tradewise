-- The checks of tools/test.js. TW is the addon's shared table.
local fails, n = 0, 0
local function ok(what, cond, got)
  n = n + 1
  if cond then print('ok   ' .. what) else fails = fails + 1; print('FAIL ' .. what .. (got ~= nil and ('  (got ' .. tostring(got) .. ')') or '')) end
end
local function plain(s) return (tostring(s):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end

fire('ADDON_LOADED', 'Tradewise')
ok('saved data is set up, every feature on', TW.db and TW.on('tooltip') and TW.on('tips') and TW.on('history') and TW.on('ahbutton'))
ok('money: gold, silver, copper', plain(TW.money(123456)) == '12g 34s' and plain(TW.money(506)) == '5s 06c' and plain(TW.money(7)) == '7c', plain(TW.money(123456)))

-- market value: the cheapest 30 % of the units, a jump in price ends the count early
local mkt, min, qty = TW.Prices.market({ { 100, 10 }, { 110, 10 }, { 500, 80 } })
ok('market value ignores the dear majority', mkt == 105 and min == 100 and qty == 100, mkt)
mkt = TW.Prices.market({ { 10, 1 }, { 100, 50 }, { 105, 49 } })
ok('one cheap unit does not set the market value', mkt > 90, mkt)

ITEMS[100] = { 'Vendor Trash Gem', 1, 500 }
ITEMS[200] = { 'Arcanite Bar', 1, 100 }
ITEMS[300] = { 'Black Lotus', 2, 0 }
local function market(day)
  AUCTIONS = {}
  local function add(id, count, buyout, times) for _ = 1, (times or 1) do AUCTIONS[#AUCTIONS + 1] = { id, count, buyout } end end
  add(100, 10, 1000, 5)                                  -- 100 each, a vendor pays 500
  add(100, 1, 0, 3)                                      -- bid only: no price
  add(200, 1, day == 6 and 400000 or 300000, 60)         -- 30 g each, 40 g on the last day
  if day == 6 then add(200, 20, 20 * 150000, 1) end      -- and one stack at half the normal price
  add(300, 1, 1000000 + day * 150000, 55)                -- climbs every day
end

ok('no scan with the auction house closed', TW.Scan.start() == false)
fire('AUCTION_HOUSE_SHOW')
market(1)
ok('a scan starts', TW.Scan.start() == true and TW.Scan.state ~= 'idle')
run(30)
local realm = TW.realm()
ok('page by page: 123 auctions on 3 pages, all read', TW.db.diag.mode == 'pages' and TW.db.diag.auctions == 123 and QUERIES == 3, TW.db.diag.auctions .. '/' .. QUERIES)
ok('three items with prices; bid-only auctions give none', TW.db.diag.items == 3 and TW.db.diag.noBuyout == 3)
local gem = realm.items[100]
ok('price per unit of a stack', gem.min == 100 and gem.mkt == 100 and gem.qty == 50 and gem.auc == 8, gem.min)
ok('the name comes from the scan', gem.n == 'Vendor Trash Gem')

local tips = TW.Tips.build()
ok('day 1: a vendor tip, and nothing else', #tips == 1 and tips[1].kind == 'vendor' and tips[1].units == 50 and tips[1].cost == 5000 and tips[1].profit == 20000, #tips)

-- five more days; the last scan of each day is the fast one
for day = 2, 6 do
  NOW = NOW + 86400
  market(day)
  CAN_ALL = true
  QUERIES = 0
  TW.Scan.start()
  run(30)
end
ok('fast scan: one query for everything', TW.db.diag.mode == 'all' and QUERIES == 1 and TW.db.diag.auctions == 124, TW.db.diag.mode)
local bar = realm.items[200]
ok('six days of history', TW.Prices.days(bar) == 6 and TW.Prices.realmDays() == 6, TW.Prices.days(bar))
local normal, days = TW.Prices.average(bar, 1, 14)
ok('normal price leaves today out', normal == 300000 and days == 5, normal)
tips = TW.Tips.build()
local deal, rising
for _, t in ipairs(tips) do if t.kind == 'deal' then deal = t elseif t.kind == 'rising' then rising = t end end
ok('a deal: 20 bars at half the normal price', deal and deal.id == 200 and deal.units == 20 and deal.cost == 3000000 and deal.profit == 20 * 285000 - 3000000, deal and deal.profit)
ok('no trend before seven days', rising == nil)
NOW = NOW + 86400; market(7); TW.Scan.start(); run(60)
tips = TW.Tips.build()
rising = nil
for _, t in ipairs(tips) do if t.kind == 'rising' and t.id == 300 then rising = t end end
ok('day 7: Black Lotus is rising', rising and rising.change >= 25, rising and rising.change)

-- a second scan on the same day does not add a day
TW.Scan.start(); run(60)
ok('two scans on one day are one day of history', TW.Prices.days(bar) == 7, TW.Prices.days(bar))

-- tooltip
GameTooltip.link = '|Hitem:100|h'
GameTooltip.scripts.OnTooltipSetItem(GameTooltip)
local text = plain(table.concat(GameTooltip.lines or {}, ' / '))
ok('tooltip shows the price and the vendor note', text:find('lowest buyout = 1s 00c', 1, true) and text:find('Under the vendor price', 1, true), text)
TW.setModule('tooltip', false)
GameTooltip.lines = nil
GameTooltip.scripts.OnTooltipSetItem(GameTooltip)
ok('tooltip off: nothing added', rawget(GameTooltip, 'lines') == nil)
TW.setModule('tooltip', true)

-- the window
TW.ui.show()
ok('window: the price list has the three items', #TW.ui.list.data == 3 and TW.ui.list.data[1].name == 'Arcanite Bar', #TW.ui.list.data)
TW.ui.search = 'lotus'; TW.ui.refresh()
ok('search narrows the list', #TW.ui.list.data == 1 and TW.ui.list.data[1].id == 300)
TW.ui.showTab('tips')
ok('window: the tips list is filled', #TW.ui.tipList.data >= 2 and TW.ui.tipList.data[1].note ~= nil, #TW.ui.tipList.data)
TW.ui.showTab('settings')
TW.setModule('tips', false)
TW.ui.showTab('tips')
ok('tips off: the Tips tab is gone', TW.ui.tab == 'prices' and not TW.ui.tabs.tips:IsShown())
TW.setModule('tips', true)
SlashCmdList['TRADEWISE']('probe')
ok('/tw probe saves what the game has', TW.db.probe and TW.db.probe.has.QueryAuctionItems == 'function')

-- ===== second stage: selling, the buy list, crafting, the ledger =====
ok('prices are read and written as text', TW.parseMoney('1g 20s 5c') == 12005 and TW.parseMoney('80s') == 8000 and TW.parseMoney('1.5') == 15000 and TW.parseMoney('abc') == nil and TW.moneyText(12005) == '1g 20s 5c', TW.moneyText(12005))
BAGS[0][1], BAGS[0][2], BAGS[0][3] = { 200, 20 }, { 200, 5 }, { 100, 3 }
local bags = TW.Sell.bags()
local carried
for _, b in ipairs(bags) do if b.id == 200 then carried = b end end
ok('bags: two items, 25 bars with a largest stack of 20', #bags == 2 and carried.count == 25 and carried.stack == 20 and carried.slot == 1, #bags)
local live
QUERIES = 0
TW.Scan.lookup(200, 'Arcanite Bar', function(res) live = res end)
run(10)
ok('one item is looked up by name: 60 bars, lowest 30 g', live and live.units == 60 and live.other == 300000 and live.mine == nil and QUERIES == 2, live and live.units)
local price, why = TW.Sell.price(200, live)
ok('the price is one copper under the lowest', price == 299999, price)
AUCTIONS[#AUCTIONS + 1] = { 200, 1, 290000, 'Me' }
TW.Scan.lookup(200, 'Arcanite Bar', function(res) live = res end)
run(10)
ok('your own cheapest auction is not undercut', live.mine == 290000 and TW.Sell.price(200, live) == 290000, live.mine)
local normal200 = TW.Prices.average(TW.Prices.get(200), 1, 14)
price, why = TW.Sell.price(200, { other = 100000, units = 5 })
ok('a price far under normal stops at the floor', price == math.floor(normal200 * 0.5 + 0.5) and why:find('50 %%'), price)
ok('more than you carry is refused', TW.Sell.post(200, 20, 2, 299999, 2) == false and #POSTS == 0)
local posted = TW.Sell.post(200, 20, 1, 299999, 2)
ok('a post: 20 bars, buyout and bid', posted == true and #POSTS == 1 and POSTS[1].id == 200 and POSTS[1].buyout == 5999980 and POSTS[1].bid == 5699981 and POSTS[1].size == 20 and POSTS[1].stacks == 1 and POSTS[1].duration == 2, POSTS[1] and POSTS[1].bid)

TW.Buy.set(200, 295000)
local rows = TW.Buy.rows()
ok('buy list: one bar is under the price', #rows == 1 and rows[1].units == 1 and rows[1].cost == 290000 and TW.Buy.hits() == 1, rows[1] and rows[1].units)
SlashCmdList['TRADEWISE']('buy |cffffffff|Hitem:300::::|h[Black Lotus]|h|r 2g 50s')
ok('/tw buy puts an item on the list', TW.Buy.has(300) == 25000, TW.Buy.has(300))
SlashCmdList['TRADEWISE']('buy |cffffffff|Hitem:300::::|h[Black Lotus]|h|r off')
ok('/tw buy ... off takes it away', TW.Buy.has(300) == nil)

SKILLS = { { 'Transmutes' }, { 'Transmute: Arcanite', 200, 1, { 100, 10, 300, 1 } }, { 'Mystery Flask', 300, 1, { 999, 2 } } }
fire('TRADE_SKILL_SHOW')
local crafts = TW.Craft.rows()
local lotus = TW.Prices.get(300).min
ok('crafting: materials, value and profit', TW.Craft.count() == 2 and crafts[1].id == 200 and crafts[1].cost == 100 * 10 + lotus and crafts[1].profit == math.floor(290000 * 0.95 - crafts[1].cost + 0.5), crafts[1] and crafts[1].cost)
ok('crafting: a material without a price leaves the profit open', crafts[2].id == 300 and crafts[2].profit == nil and #crafts[2].missing == 1)

CRAFTS = { { 'Boots' }, { 'Enchant Boots - Minor Speed', nil, { 100, 2, 300, 1 } }, { 'Runed Arcanite Rod', 200, { 100, 1 } } }
fire('CRAFT_SHOW')
crafts = TW.Craft.rows()
local ench, rod
for _, c in ipairs(crafts) do if c.name == 'Enchant Boots - Minor Speed' then ench = c elseif c.name == 'Runed Arcanite Rod' then rod = c end end
ok('enchanting: an enchant shows its material cost and no profit', TW.Craft.count() == 4 and ench and ench.noItem and ench.id == nil and ench.cost == 200 + lotus and ench.profit == nil, ench and ench.cost)
ok('enchanting: a recipe that makes an item counts like any other', rod and rod.prof == 'Enchanting' and rod.id == 200 and rod.profit == math.floor(290000 * 0.95 - 100 + 0.5), rod and rod.profit)
ok('recipes with a profit come first, enchants after the items', crafts[1].profit ~= nil and crafts[#crafts].noItem == true)
CRAFT_LINE = nil
CRAFTS = { { 'Growl', nil, { 100, 1 } } }
fire('CRAFT_SHOW')
ok('the pet training window is not taken for a profession', TW.Craft.count() == 4)
CRAFT_LINE = 'Enchanting'

MAIL = { { 'seller', 'Arcanite Bar', 285000 }, { 'buyer', 'Something', 0 } }
fire('MAIL_SHOW')
TakeInboxMoney(1)
AutoLootMailItem(1)
local sum = TW.Ledger.sum(1)
ok('ledger: a sale is recorded once, with its item', sum.soldN == 1 and sum.sold == 285000 and TW.Ledger.recent(5)[1].id == 200, sum.soldN)
SHOWN = { { 100, 10, 1000 } }
PlaceAuctionBid('list', 1, 500)
PlaceAuctionBid('list', 1, 1000)
sum = TW.Ledger.sum(7)
ok('ledger: a buyout is recorded, a bid is not', sum.boughtN == 1 and sum.bought == 1000 and sum.net == 284000, sum.boughtN)
fire('PLAYER_MONEY')
ok('ledger: gold of today', TW.Ledger.gold(7) == 500000)
TW.setModule('ledger', false)
TakeInboxMoney(2); MAIL = { { 'seller', 'Arcanite Bar', 1 } }; fire('MAIL_SHOW'); TakeInboxMoney(1)
ok('ledger off: nothing recorded', TW.Ledger.sum(1).soldN == 1)
TW.setModule('ledger', true)

TW.ui.search = ''
for _, tab in ipairs({ 'buy', 'craft', 'ledger', 'settings', 'prices', 'sell' }) do TW.ui.showTab(tab) end
ok('window: every tab draws', #TW.ui.buyList.data == 1 and #TW.ui.craftList.data == 4 and #TW.ui.ledgerList.data == 2 and #TW.ui.sellList.data == 2, #TW.ui.ledgerList.data)
local row = TW.ui.sellList.rows[1]
ok('sell list: the most valuable first', rawget(row, 'd') and row.d.id == 200)
row.scripts.OnClick(row, 'LeftButton')
run(10)
ok('sell tab: a click checks the price and fills it in', TW.ui.sell.id == 200 and TW.ui.sell.price:GetText() == '29g' and TW.ui.sell.size:GetText() == '20' and TW.ui.sell.stacks:GetText() == '1', TW.ui.sell.price:GetText())
TW.ui.sell.post.scripts.OnClick(TW.ui.sell.post)
ok('sell tab: Post posts what the boxes say', #POSTS == 2 and POSTS[2].buyout == 290000 * 20 and POSTS[2].size == 20)
local prow = nil
TW.ui.showTab('prices')
for _, r in ipairs(TW.ui.list.rows) do local d = rawget(r, 'd'); if d and d.id == 300 then prow = r end end
prow.scripts.OnClick(prow, 'RightButton')
ok('prices: a right-click puts the item on the buy list', TW.Buy.has(300) ~= nil)
TW.ui.showTab('sell')
TW.setModule('sell', false)
ok('a feature turned off takes its tab away', TW.ui.tab == 'prices' and not TW.ui.tabs.sell:IsShown())
TW.setModule('sell', true)

-- ===== third stage: buying in the window, your own auctions, sharing, won bids, fees =====
table.insert(AUCTIONS, 1, { 200, 5, 5 * 250000, 'Bob' })       -- the cheapest bars, on the first page
TW.Buy.set(200, 260000)
local found
QUERIES = 0
TW.Buy.find(200, function(n, units, cost) found = { n, units, cost } end)
run(15)
ok('Find: one auction under the price, and its page is brought back', found and found[1] == 1 and found[2] == 5 and found[3] == 1250000 and QUERIES == 3, found and found[1])
MONEY = 500000
local bought, why = TW.Buy.buy(200)
ok('Buy: not without the gold', bought == false and why:find('You do not have', 1, true))
MONEY = 5000000
local okBuy, units, paid = TW.Buy.buy(200)
ok('Buy: the cheapest auction is bought, your own never', okBuy == true and units == 5 and paid == 1250000 and BIDS[#BIDS].id == 200 and BIDS[#BIDS].bid == 1250000, units)
ok('Buy: it lands in the ledger', TW.Ledger.recent(1)[1].k == 'b' and TW.Ledger.recent(1)[1].a == 1250000)
run(1)
ok('Buy: nothing left under the price on this page', TW.Buy.buy(200) == false)

OWNED = { { 200, 1, 290000 }, { 100, 10, 2000 }, { 300, 1, 5000000, 1 } }
local mine = TW.Mine.rows()
ok('own auctions: two running, the sold one left out', #mine == 2)
ok('own auctions: the last scan hints at undercuts', mine[1].id == 200 and mine[1].undercut and not mine[1].checked and mine[2].id == 100 and mine[2].undercut, mine[1].id)
ok('own auctions: nothing is cancelled on a hint', TW.Mine.cancelNext() == false and #CANCELLED == 0)
local checkEnd = 'running'
TW.Mine.check(function() end, function(reason) checkEnd = reason end)
run(30)
mine = TW.Mine.rows()
ok('own auctions: checked on the auction house', checkEnd == nil and mine[1].id == 100 and mine[1].checked and mine[1].undercut and mine[1].other == 100 and mine[2].checked and not mine[2].undercut, tostring(checkEnd))
local okCancel, what = TW.Mine.cancelNext()
ok('own auctions: the undercut one is cancelled', okCancel == true and what == 'Vendor Trash Gem' and CANCELLED[1] == 2, tostring(what))

ok('sharing is off until turned on', not TW.on('share'))
fire('CHAT_MSG_ADDON', 'Tradewise', 'P1;' .. NOW .. ';555,1200,1300,40', 'GUILD', 'Friend-Testrealm')
ok('sharing off: prices from others are ignored', TW.Prices.get(555) == nil)
TW.setModule('share', true)
ok('sharing on: says hello to the guild', SENT[#SENT] == 'H1', SENT[#SENT])
fire('CHAT_MSG_ADDON', 'Tradewise', 'H1', 'GUILD', 'Friend-Testrealm')
ok('a hello is answered', SENT[#SENT] == 'H2' and TW.Share.peer == true)
local before = TW.Prices.get(200).min
fire('CHAT_MSG_ADDON', 'Tradewise', 'P1;' .. (NOW - 3600) .. ';555,1200,1300,40;200,1,1,1;junk;777,0,5,5', 'GUILD', 'Friend-Testrealm')
local shared = TW.Prices.get(555)
ok('a shared price is taken in, with who sent it', shared and shared.min == 1200 and shared.mkt == 1300 and shared.qty == 40 and shared.from == 'Friend' and TW.Prices.days(shared) == 1, shared and shared.min)
ok('an older shared price does not replace yours, and junk is dropped', TW.Prices.get(200).min == before and TW.Prices.get(777) == nil)
fire('CHAT_MSG_ADDON', 'Tradewise', 'P1;' .. NOW .. ';556,1,1,1', 'WHISPER', 'Stranger')
fire('CHAT_MSG_ADDON', 'Tradewise', 'P1;' .. (NOW - 5 * 86400) .. ';557,1,1,1', 'GUILD', 'Friend')
ok('only the guild channel counts, and nothing older than two days', TW.Prices.get(556) == nil and TW.Prices.get(557) == nil)
SENT = {}
TW.Scan.start()
run(60)
local priceMsgs, has555 = 0, false
for _, m in ipairs(SENT) do if m:sub(1, 3) == 'P1;' then priceMsgs = priceMsgs + 1; if m:find(';555,', 1, true) then has555 = true end end end
ok('after a scan your prices go out, the borrowed ones do not', priceMsgs == 1 and not has555 and #TW.Share.queue == 0, priceMsgs)
TW.setModule('share', false)

MAIL = { { 'buyer', 'Black Lotus', 40000, 90000 }, { 'buyer', 'Arcanite Bar', 300000, 300000 } }
fire('MAIL_SHOW')
local n0 = TW.Ledger.sum(1).boughtN
TakeInboxItem(1); TakeInboxItem(2)
ok('ledger: an auction won by a bid is recorded, a buyout mail is not counted twice', TW.Ledger.sum(1).boughtN == n0 + 1 and TW.Ledger.recent(1)[1].a == 40000 and TW.Ledger.recent(1)[1].id == 300, TW.Ledger.sum(1).boughtN - n0)
function GetAuctionDeposit(_, _, _, size, stacks) return 150 * stacks end
BAGS[0][5] = { 100, 10 }
fire('AUCTION_HOUSE_SHOW')
local net0 = TW.Ledger.sum(1).net
ok('a post from the Sell tab books its deposit', TW.Sell.post(100, 5, 2, 600, 1) == true and TW.Ledger.sum(1).fees == 300 and TW.Ledger.sum(1).net == net0 - 300 and TW.Ledger.recent(1)[1].k == 'f', TW.Ledger.sum(1).fees)

Minimap = CreateFrame('Frame')
fire('PLAYER_LOGIN')
TW.setModule('minimap', false); TW.setModule('minimap', true)
for _, tab in ipairs({ 'mine', 'buy', 'ledger', 'settings' }) do TW.ui.showTab(tab) end
TW.ui.showTab('mine')
ok('window: the Auctions tab lists your auctions', #TW.ui.mineList.data == 2 and TW.ui.tabs.mine:IsShown(), #TW.ui.mineList.data)
TW.setModule('sell', false)
ok('Sell off takes the Auctions tab away too', not TW.ui.tabs.mine:IsShown() and TW.ui.tab == 'prices')
TW.setModule('sell', true)

-- closing the auction house ends a scan
TW.Scan.start()
fire('AUCTION_HOUSE_CLOSED')
run(1)
ok('closing the auction house ends the scan', TW.Scan.state == 'idle')

-- a game without the Classic auction functions
local q = QueryAuctionItems
QueryAuctionItems = nil
fire('AUCTION_HOUSE_SHOW')
ok('without the scan functions the scan says so', TW.Scan.start() == false and CHAT[#CHAT]:find('/tw probe', 1, true))
QueryAuctionItems = q

TW.Prices.wipe()
ok('forgetting the prices empties the realm', TW.Prices.count() == 0)
print(fails == 0 and ('all ' .. n .. ' checks passed') or (fails .. ' of ' .. n .. ' checks FAILED'))
return fails
