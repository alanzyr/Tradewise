-- Tradewise: the buy list. Items you want and the most you pay for one unit.
-- After a scan the list shows how many units are for sale at or under that price. Buying itself is done in the game's
-- own browse tab: a click on a row shows the item there.
local _, TW = ...
local Buy = {}
TW.Buy = Buy

function Buy.set(id, max)
  local list = TW.realm().buy
  if max and max > 0 then list[id] = math.floor(max) else list[id] = nil end
  TW.fire('BUYLIST')
end
function Buy.has(id) return TW.realm().buy[id] end

-- a first price for an item put on the list from the price list: 20 % under its normal price
function Buy.suggest(id)
  local it = TW.Prices.get(id)
  if not it then return nil end
  local normal = TW.Prices.average(it, 1, 14) or it.mkt
  return math.max(1, math.floor(normal * 0.8))
end

-- Every item on the list with what is for sale under its price: { id, max, min, units, cost, fresh }
function Buy.rows()
  local realm, out = TW.realm(), {}
  for id, max in pairs(realm.buy) do
    local it = realm.items[id]
    local row = { id = id, max = max, units = 0, cost = 0, min = it and it.min or nil, t = it and it.t or 0 }
    if it and it.lad then
      for i = 1, #it.lad, 2 do
        if it.lad[i] <= max then row.units = row.units + it.lad[i + 1]; row.cost = row.cost + it.lad[i] * it.lad[i + 1] end
      end
    end
    row.cost = math.floor(row.cost + 0.5)
    out[#out + 1] = row
  end
  table.sort(out, function(a, b)
    if (a.units > 0) ~= (b.units > 0) then return a.units > 0 end
    return a.id < b.id
  end)
  return out
end

function Buy.hits()
  local n = 0
  for _, r in ipairs(Buy.rows()) do if r.units > 0 then n = n + 1 end end
  return n
end

-- /tw buy [item link] 1g 50s   (no price: 20 % under normal; "off" takes it away)
function Buy.slash(rest)
  local id = TW.itemId(rest)
  if not id then TW.print('Shift-click an item into the line: /tw buy [item] 1g 50s'); return end
  local after = rest:gsub('|c.-|h|r', ''):gsub('|h.-|h', '')
  after = after:gsub('item:[%d:%-]+', '')
  if after:find('off') then Buy.set(id, nil); TW.print('Taken off the buy list.'); return end
  local max = TW.parseMoney(after) or Buy.suggest(id)
  if not max then TW.print('Give a price too: /tw buy [item] 1g 50s'); return end
  Buy.set(id, max)
  TW.print('On the buy list at up to ' .. TW.money(max) .. ' each.')
end

-- ===== finding and buying, from the addon's own window =====
-- Find looks the item up and keeps what is at or under your price. Buy then buys from it, one step for every click,
-- because the game only lets an addon buy from a click:
--   an item sold auction by auction: the cheapest auction for each click
--   a commodity (sold from one common price list): the first click asks the game for the price of all the units
--     under your price, the second click confirms it
Buy.found, Buy.quote = nil, nil

-- cb(count, units, cost) of the auctions at or under your price, or cb(nil, reason)
function Buy.find(id, cb)
  local max = Buy.has(id)
  if not max then cb(nil, 'That item is not on the buy list.'); return false end
  local it = TW.Prices.get(id)
  Buy.found, Buy.quote = nil, nil
  return TW.Scan.lookup(id, TW.info(id) or (it and it.n), function(res, why)
    if not res then cb(nil, why); return end
    local list, units, cost = {}, 0, 0
    for _, a in ipairs(res.list) do
      if not a[3] and a[1] <= max then list[#list + 1] = a; units = units + a[2]; cost = cost + a[1] * a[2] end
    end
    Buy.found = { id = id, commodity = res.commodity, list = list, units = units, cost = math.floor(cost + 0.5) }
    cb(#list, units, Buy.found.cost)
  end)
end

-- One step of buying. Call it from a click. Returns true and a line to show, or false and why.
local buy
function Buy.buy(id)
  local ok, text = buy(id)
  TW.log('buy', id, '->', ok, text)
  return ok, text
end

buy = function(id)
  local a, f, max = C_AuctionHouse, Buy.found, Buy.has(id)
  if not max then return false, 'That item is not on the buy list.' end
  if not TW.ahOpen or type(a) ~= 'table' then return false, 'Open the auction house first.' end
  if not f or f.id ~= id then return false, 'Press Find first.' end
  if f.commodity then
    local q = Buy.quote
    if q and q.id == id and q.total then
      Buy.quote = nil
      if q.total > max * q.units + 0.5 then
        if a.CancelCommoditiesPurchase then pcall(a.CancelCommoditiesPurchase) end
        return false, 'The price went up to ' .. TW.money(q.total) .. ' for ' .. q.units .. ', over your limit. Press Find again.'
      end
      if GetMoney and GetMoney() < q.total then
        if a.CancelCommoditiesPurchase then pcall(a.CancelCommoditiesPurchase) end
        return false, 'You do not have ' .. TW.money(q.total) .. '.'
      end
      local ok, err = pcall(a.ConfirmCommoditiesPurchase, id, q.units)
      if not ok then return false, 'The game refused the purchase: ' .. tostring(err) end
      Buy.found = nil
      return true, string.format('Buying %d for %s. Press Find again to see what is left.', q.units, TW.money(q.total))
    end
    if q and q.id == id then return false, 'Still waiting for the price from the auction house. Click Buy again in a moment.' end
    if f.units < 1 then return false, 'Nothing at or under your price. Press Find again.' end
    local ok, err = pcall(a.StartCommoditiesPurchase, id, f.units)
    if not ok then return false, 'The game refused: ' .. tostring(err) end
    Buy.quote = { id = id, units = f.units }
    return true, string.format('Asked for the price of %d. Click Buy again to confirm.', f.units)
  end
  local row = f.list[1]
  if not row then return false, 'Nothing at or under your price is left. Press Find again.' end
  local total = row[1]
  if GetMoney and GetMoney() < total then return false, 'You do not have ' .. TW.money(total) .. '.' end
  local ok, err = pcall(a.PlaceBid, row[4], total)
  if not ok then return false, 'The game refused the purchase: ' .. tostring(err) end
  table.remove(f.list, 1)
  return true, string.format('Bought %d for %s. %s', row[2], TW.money(total), #f.list > 0 and 'Click Buy again for the next one.' or 'That was the last one under your price.')
end

TW.event('COMMODITY_PRICE_UPDATED', function(unit, total)
  if Buy.quote and not Buy.quote.total then Buy.quote.total = total; TW.fire('BUYQUOTE', Buy.quote) end
end)
TW.event('COMMODITY_PRICE_UNAVAILABLE', function() Buy.quote = nil; TW.fire('BUYQUOTE', nil) end)
TW.event('COMMODITY_PURCHASE_FAILED', function() Buy.quote = nil end)
