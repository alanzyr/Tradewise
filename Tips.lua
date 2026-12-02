-- Tradewise: investment tips from the last scan and the price history.
-- Three kinds:
--   vendor  units on the auction house under what a vendor pays. The profit is certain.
--   deal    units at least X % under the item's normal price (its average market value of the last 14 days, today not
--           counted, at least 3 days). The profit is what selling at the normal price would give after the 5 % cut.
--   rising / falling   the last 3 days against the days before (at least 7 days of history). Only a pointer.
-- Deposits are not counted. Only the cheapest price steps of an item are kept, so "units" is a lower bound.
local _, TW = ...
local T = {}
TW.Tips = T

T.CUT = 0.05              -- the auction house keeps 5 % of a sale
T.DEAL_DAYS = 3
T.TREND_DAYS = 7

local function addVendor(out, id, it, sell)
  if not sell or sell <= 0 then return end
  local lad, units, cost = it.lad, 0, 0
  for i = 1, #lad, 2 do
    if lad[i] < sell then units = units + lad[i + 1]; cost = cost + lad[i] * lad[i + 1] end
  end
  if units == 0 then return end
  local profit = sell * units - cost
  if profit < TW.db.opt.minProfit then return end
  out[#out + 1] = { kind = 'vendor', id = id, units = units, cost = math.floor(cost + 0.5), profit = math.floor(profit + 0.5), sure = 3,
    text = string.format('A vendor pays %s each', TW.money(sell)) }
end

local function addDeal(out, id, it)
  local normal, days = TW.Prices.average(it, 1, 14)
  if not normal or days < T.DEAL_DAYS then return end
  local limit = normal * (1 - TW.db.opt.dealPct / 100)
  local lad, units, cost = it.lad, 0, 0
  for i = 1, #lad, 2 do
    if lad[i] <= limit then units = units + lad[i + 1]; cost = cost + lad[i] * lad[i + 1] end
  end
  if units == 0 then return end
  local profit = normal * (1 - T.CUT) * units - cost
  if profit < TW.db.opt.minProfit then return end
  local under = math.floor((1 - (cost / units) / normal) * 100 + 0.5)
  out[#out + 1] = { kind = 'deal', id = id, units = units, cost = math.floor(cost + 0.5), profit = math.floor(profit + 0.5), sure = days >= 7 and 2 or 1,
    text = string.format('%d %% under its normal %s (%d days of prices)', under, TW.money(normal), days) }
end

local function addTrend(out, id, it)
  if TW.Prices.days(it) < T.TREND_DAYS then return end
  local recent, n1 = TW.Prices.average(it, 0, 2)
  local before, n2 = TW.Prices.average(it, 3, 14)
  if not recent or not before or n1 < 2 or n2 < 3 or before <= 0 then return end
  local change = math.floor((recent / before - 1) * 100 + 0.5)
  if change >= 25 then
    out[#out + 1] = { kind = 'rising', id = id, units = it.qty, cost = 0, profit = 0, change = change, sure = 1,
      text = string.format('Up %d %% in 3 days: %s, was %s', change, TW.money(recent), TW.money(before)) }
  elseif change <= -25 then
    out[#out + 1] = { kind = 'falling', id = id, units = it.qty, cost = 0, profit = 0, change = change, sure = 1,
      text = string.format('Down %d %% in 3 days: %s, was %s', -change, TW.money(recent), TW.money(before)) }
  end
end

-- All tips for what the last scan saw, the most profit first. Also how many items still wait for the game to load
-- their vendor price (ask again a little later and they are there).
function T.build()
  local out, waiting = {}, 0
  if not TW.on('tips') then return out, 0 end
  local realm = TW.realm()
  for id, it in pairs(realm.items) do
    if it.t and it.t >= realm.lastScan and it.lad then
      local name, _, sell = TW.info(id)
      if not name then waiting = waiting + 1 else addVendor(out, id, it, sell) end
      addDeal(out, id, it)
      addTrend(out, id, it)
    end
  end
  table.sort(out, function(a, b)
    if a.profit ~= b.profit then return a.profit > b.profit end
    return math.abs(a.change or 0) > math.abs(b.change or 0)
  end)
  return out, waiting
end

-- The items of the last scan that look like a tip going by their lowest price alone, the largest gap first. A browse
-- scan knows no more than that price, so these are looked up one by one to learn how many units there are.
function T.candidates(limit)
  local out, realm = {}, TW.realm()
  local deal = 1 - TW.db.opt.dealPct / 100
  for id, it in pairs(realm.items) do
    if it.brief and it.t and it.t >= realm.lastScan then
      local _, _, sell = TW.info(id)
      local gap = 0
      if sell and sell > it.min then gap = sell - it.min end
      local normal, days = TW.Prices.average(it, 1, 14)
      if normal and days >= T.DEAL_DAYS and it.min <= normal * deal and normal - it.min > gap then gap = normal - it.min end
      if gap > 0 then out[#out + 1] = { id, gap * math.min(it.qty or 1, 20) } end
    end
  end
  table.sort(out, function(a, b) return a[2] > b[2] end)
  local ids = {}
  for i = 1, math.min(limit or 40, #out) do ids[i] = out[i][1] end
  return ids
end

T.KIND = { vendor = '|cff40ff40Vendor|r', deal = '|cffffd100Deal|r', rising = '|cff66ccffRising|r', falling = '|cffff7070Falling|r' }
T.SURE = { [3] = 'certain', [2] = 'good data', [1] = 'thin data' }
