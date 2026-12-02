-- Tradewise: what a scan knows about one item, and the item's price history.
-- All prices are copper for ONE unit; an auction of 20 for 40 silver counts as 20 units at 2 silver.
local _, TW = ...
local P = {}
TW.Prices = P

P.LADDER = 6          -- cheapest price steps kept per item, for the tips
P.HIST = 4            -- numbers per day in an item's history: day, market value, lowest buyout, units

-- The market value of one item from its auctions, each { unit price, units }.
-- The cheapest 30 % of the units are averaged. Once 15 % are in, a step that is more than 20 % dearer than the one
-- before ends the count, so that a few cheap units do not pull the value down and overpriced ones never count.
-- This is the idea of TradeSkillMaster's market value, without its second pass.
function P.market(list)
  table.sort(list, function(a, b) return a[1] < b[1] end)
  local total = 0
  for i = 1, #list do total = total + list[i][2] end
  if total == 0 then return nil end
  local low, high = math.max(1, math.floor(total * 0.15 + 0.5)), math.max(1, math.floor(total * 0.30 + 0.5))
  local taken, sum, prev = 0, 0, nil
  for i = 1, #list do
    local price, n = list[i][1], list[i][2]
    if prev and taken >= low and price > prev * 1.2 then break end
    if taken + n > high then n = high - taken end
    if n <= 0 then break end
    sum = sum + price * n
    taken = taken + n
    prev = price
  end
  return math.floor(sum / taken + 0.5), list[1][1], total
end

-- The cheapest steps of a sorted list as a flat row: price, units, price, units ...
function P.ladder(list)
  local out, steps = {}, 0
  for i = 1, #list do
    local price, n = list[i][1], list[i][2]
    if steps > 0 and out[steps * 2 - 1] == price then out[steps * 2] = out[steps * 2] + n
    else
      if steps == P.LADDER then break end
      steps = steps + 1
      out[steps * 2 - 1] = price
      out[steps * 2] = n
    end
  end
  return out
end

-- Stores the result of one scan for one item. list holds only auctions with a buyout.
function P.store(realm, id, list, auctions, now)
  local mkt, min, qty = P.market(list)
  if not mkt then return end
  local it = realm.items[id]
  if not it then it = { h = {} }; realm.items[id] = it end
  it.mkt, it.min, it.qty, it.auc, it.t = mkt, min, qty, auctions, now
  it.lad = P.ladder(list)
  it.from, it.brief = nil, nil
  P.day(it, now, mkt, min, qty)
end

-- one price of one day into an item's history
function P.day(it, now, mkt, min, qty)
  if not TW.on('history') then return end
  local h, day = it.h, math.floor(now / 86400)
  local n = #h
  if n >= P.HIST and h[n - 3] == day then
    -- a later scan on the same day: keep the lowest price seen that day and the newest market value
    h[n - 2] = mkt
    if min < h[n - 1] then h[n - 1] = min end
    h[n] = qty
  elseif n >= P.HIST and h[n - 3] > day then
    return                      -- older than what is there: history only grows forward
  else
    h[n + 1], h[n + 2], h[n + 3], h[n + 4] = day, mkt, min, qty
  end
  local keep = (TW.db.opt.keepDays or 30) * P.HIST
  while #h > keep do for _ = 1, P.HIST do table.remove(h, 1) end end
end

-- What a browse scan knows of an item: its lowest price and how many are for sale. The market value is then that
-- lowest price, and the ladder says one unit at it, until a lookup of the item fills in the rest.
function P.storeBrief(realm, id, min, qty, now)
  local it = realm.items[id]
  if not it then it = { h = {} }; realm.items[id] = it end
  it.mkt, it.min, it.qty, it.auc, it.t = min, min, qty, nil, now
  it.lad = { min, 1 }
  it.brief, it.from = true, nil
  P.day(it, now, min, min, qty)
end

function P.get(id) return id and TW.db and TW.realm().items[id] or nil end

-- Average market value over the days from `from` to `to` days ago (0 = today), and how many days had a price.
function P.average(it, from, to)
  local h, today, sum, n = it.h, TW.today(), 0, 0
  for i = 1, #h, P.HIST do
    local age = today - h[i]
    if age >= from and age <= to then sum = sum + h[i + 1]; n = n + 1 end
  end
  if n == 0 then return nil, 0 end
  return math.floor(sum / n + 0.5), n
end

function P.days(it) return math.floor(#it.h / P.HIST) end

-- how many days of history the realm has at all (the longest of any item, capped by a quick look)
function P.realmDays()
  local best, seen = 0, 0
  for _, it in pairs(TW.realm().items) do
    local d = P.days(it)
    if d > best then best = d end
    seen = seen + 1
    if seen > 400 then break end
  end
  return best
end

function P.count()
  local n = 0
  for _ in pairs(TW.realm().items) do n = n + 1 end
  return n
end

function P.wipe()
  local r = TW.realm()
  r.items, r.lastScan, r.scans = {}, 0, 0
  TW.fire('SCAN_DONE')
end
