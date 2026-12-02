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
-- Find looks the item up and brings the page with the cheapest auction under your price on screen. Buy then buys the
-- cheapest such auction on that page: one auction for every click, because the game only lets an addon buy from a click.
local function me() return UnitName and UnitName('player') or nil end

-- cb(count, units, cost) of the auctions at or under your price, or cb(nil, reason)
function Buy.find(id, cb)
  local max = Buy.has(id)
  if not max then cb(nil, 'That item is not on the buy list.'); return false end
  local it = TW.Prices.get(id)
  local name = TW.info(id) or (it and it.n)
  return TW.Scan.lookup(id, name, function(res, why)
    if not res then cb(nil, why); return end
    local list, units, cost = {}, 0, 0
    for _, a in ipairs(res.list) do
      if a[3] ~= me() and a[1] <= max then list[#list + 1] = a; units = units + a[2]; cost = cost + a[1] * a[2] end
    end
    table.sort(list, function(a, b) return a[1] < b[1] end)
    cost = math.floor(cost + 0.5)
    if #list == 0 then cb(0, 0, 0); return end
    if list[1][4] == res.shown then cb(#list, units, cost); return end
    TW.Scan.lookup(id, name, function(again, why2)
      if again then cb(#list, units, cost) else cb(nil, why2) end
    end, list[1][4])
  end)
end

-- Buys the cheapest auction of the item at or under your price on the page the game shows. Call it from a click.
-- Returns true, units, price paid; or false and why.
function Buy.buy(id)
  local max = Buy.has(id)
  if not max then return false, 'That item is not on the buy list.' end
  if not TW.ahOpen or type(PlaceAuctionBid) ~= 'function' then return false, 'Open the auction house first.' end
  local best, bestUnit, bestBuyout, bestCount
  for i = 1, (GetNumAuctionItems('list')) or 0 do
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, itemId = GetAuctionItemInfo('list', i)
    itemId = (itemId and itemId ~= 0) and itemId or TW.itemId(GetAuctionItemLink and GetAuctionItemLink('list', i))
    count = (count and count > 0) and count or 1
    if itemId == id and owner ~= me() and buyout and buyout > 0 and buyout / count <= max and (not bestUnit or buyout / count < bestUnit) then
      best, bestUnit, bestBuyout, bestCount = i, buyout / count, buyout, count
    end
  end
  if not best then return false, 'Nothing at or under your price on the page shown. Press Find again.' end
  if GetMoney and GetMoney() < bestBuyout then return false, 'You do not have ' .. TW.money(bestBuyout) .. '.' end
  local ok, err = pcall(PlaceAuctionBid, 'list', best, bestBuyout)
  if not ok then return false, 'The game refused the purchase: ' .. tostring(err) end
  return true, bestCount, bestBuyout
end
