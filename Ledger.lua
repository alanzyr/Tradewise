-- Tradewise: the ledger. What you sell and buy on the auction house, and your gold day by day.
--   bought  when you buy an auction out (the buyout button, in any addon or the game's own window), and when you take
--           an item you won by bidding out of the mailbox
--   sold    when you take the money of a "sold" mail out of the mailbox
--   fee     the deposit of an auction posted from the Sell tab, when the game tells it
-- Not recorded: deposits of auctions posted elsewhere, and anything from before the addon was installed.
local _, TW = ...
local Ledger = {}
TW.Ledger = Ledger

local MAX = 4000
local nameToId

local function add(kind, id, name, count, amount)
  if not TW.on('ledger') or not amount or amount <= 0 then return end
  local l = TW.realm().ledger
  l[#l + 1] = { t = time(), k = kind, id = id, n = name, c = count or 1, a = amount }
  while #l > MAX do table.remove(l, 1) end
  TW.fire('LEDGER')
end

-- a sale mail names the item but not its id; the scanned prices know the names
local function idOf(name)
  if not name then return nil end
  if not nameToId then
    nameToId = {}
    for id, it in pairs(TW.realm().items) do if it.n then nameToId[it.n] = id end end
  end
  return nameToId[name]
end
TW.listen('SCAN_DONE', function() nameToId = nil end)

-- the mailbox as it was when last shown: taking the money can empty the mail before it is read again
local inbox = {}
local function snapshot()
  inbox = {}
  if type(GetInboxNumItems) ~= 'function' or type(GetInboxInvoiceInfo) ~= 'function' then return end
  for i = 1, GetInboxNumItems() do
    local kind, item, _, bid, buyout = GetInboxInvoiceInfo(i)
    local _, _, _, _, money = GetInboxHeaderInfo(i)
    if kind == 'seller' and money and money > 0 then inbox[i] = { item = item, money = money, k = 's' }
    -- an auction won by a bid; one bought out was recorded when the button was pressed
    elseif kind == 'buyer' and bid and bid > 0 and (not buyout or buyout == 0 or bid < buyout) then inbox[i] = { item = item, money = bid, k = 'b' } end
  end
end
local function took(i)
  local m = inbox[i]
  if not m then return end
  inbox[i] = nil
  add(m.k, idOf(m.item), m.item, 1, m.money)
end

function Ledger.fee(id, name, amount) add('f', id, name, 1, amount) end

-- an auction bought out (C_AuctionHouse.PlaceBid with the buyout as the bid), from this addon or the game's window
local function bought(auctionID, bid)
  local a = C_AuctionHouse
  local known = TW.Scan.byAuction[auctionID]
  local info = a.GetAuctionInfoByID and a.GetAuctionInfoByID(auctionID) or nil
  local id = (info and info.itemKey and info.itemKey.itemID) or (known and known.id)
  local buyout = (info and info.buyoutAmount) or (known and known.buyout)
  local qty = (info and info.quantity) or (known and known.qty) or 1
  if not buyout or buyout <= 0 or not bid or bid < buyout then return end
  add('b', id, id and TW.info(id) or nil, qty, bid)
end

-- a commodity purchase: asked for, priced by the game, confirmed, and then it either succeeds or fails
local pending
local function commodityStart(id, qty) pending = { id = id, qty = qty } end
TW.event('COMMODITY_PRICE_UPDATED', function(_, total) if pending then pending.total = total end end)
TW.event('COMMODITY_PURCHASE_SUCCEEDED', function()
  if pending and pending.total then add('b', pending.id, (TW.info(pending.id)), pending.qty, pending.total) end
  pending = nil
end)
TW.event('COMMODITY_PURCHASE_FAILED', function() pending = nil end)

-- your gold once a day: day, copper, day, copper ...
local function gold()
  if not TW.on('ledger') or type(GetMoney) ~= 'function' then return end
  local r = TW.realm()
  local me = UnitName and UnitName('player') or '?'
  local g = r.gold[me]
  if not g then g = {}; r.gold[me] = g end
  local day, n = TW.today(), #g
  if n >= 2 and g[n - 1] == day then g[n] = GetMoney() else g[n + 1], g[n + 2] = day, GetMoney() end
  while #g > 240 do table.remove(g, 1); table.remove(g, 1) end
end

-- Sums over the last `days` days (1 = today): sold and bought, count and copper.
function Ledger.sum(days)
  local from = (TW.today() - days + 1) * 86400
  local s = { sold = 0, soldN = 0, bought = 0, boughtN = 0, fees = 0 }
  for _, e in ipairs(TW.realm().ledger) do
    if e.t >= from then
      if e.k == 's' then s.sold, s.soldN = s.sold + e.a, s.soldN + 1
      elseif e.k == 'f' then s.fees = s.fees + e.a
      else s.bought, s.boughtN = s.bought + e.a, s.boughtN + 1 end
    end
  end
  s.net = s.sold - s.bought - s.fees
  return s
end

-- your gold now and `days` days ago (the nearest day on record at or before that), for this character
function Ledger.gold(days)
  local g = TW.realm().gold[UnitName and UnitName('player') or '?']
  if not g or #g == 0 then return nil end
  local now, target, past = g[#g], TW.today() - days, nil
  for i = 1, #g, 2 do if g[i] <= target then past = g[i + 1] end end
  return now, past
end

-- the newest entries first
function Ledger.recent(limit)
  local l, out = TW.realm().ledger, {}
  for i = #l, math.max(1, #l - (limit or 200) + 1), -1 do out[#out + 1] = l[i] end
  return out
end

TW.listen('READY', function()
  if hooksecurefunc then
    local a = C_AuctionHouse
    if type(a) == 'table' and a.PlaceBid then hooksecurefunc(a, 'PlaceBid', bought) end
    if type(a) == 'table' and a.StartCommoditiesPurchase then hooksecurefunc(a, 'StartCommoditiesPurchase', commodityStart) end
    if type(TakeInboxMoney) == 'function' then hooksecurefunc('TakeInboxMoney', took) end
    if type(AutoLootMailItem) == 'function' then hooksecurefunc('AutoLootMailItem', took) end
    if type(TakeInboxItem) == 'function' then hooksecurefunc('TakeInboxItem', took) end
  end
end)
TW.event('MAIL_INBOX_UPDATE', snapshot)
TW.event('MAIL_SHOW', snapshot)
TW.event('PLAYER_MONEY', gold)
TW.event('PLAYER_ENTERING_WORLD', gold)
