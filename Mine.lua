-- Tradewise: your own auctions. Which of them somebody has undercut, and cancelling those, one for every click.
local _, TW = ...
local Mine = { live = {} }
TW.Mine = Mine

-- Your auctions that are still running: { auction (its id), id, name, count, unit (price for one), other (lowest of
-- other sellers, nil when not known), checked (looked up just now), undercut }
function Mine.rows()
  local out, a = {}, C_AuctionHouse
  if type(a) ~= 'table' or not a.GetNumOwnedAuctions or not a.GetOwnedAuctionInfo then return out end
  for i = 1, a.GetNumOwnedAuctions() or 0 do
    local o = a.GetOwnedAuctionInfo(i)
    local id = o and o.itemKey and o.itemKey.itemID
    if id and (o.status or 0) == 0 and o.buyoutAmount and o.buyoutAmount > 0 then
      local it = TW.Prices.get(id)
      local name, q = TW.info(id)
      local row = { auction = o.auctionID, id = id, name = name or (it and it.n) or ('Item ' .. id), q = q, count = (o.quantity and o.quantity > 0) and o.quantity or 1, unit = o.buyoutAmount }
      local live = Mine.live[id]
      if live ~= nil then row.checked = true; row.other = live or nil
      -- from the last scan: its lowest price may be your own auction, so it only counts when it is lower than yours
      elseif it and it.min < row.unit then row.other = it.min end
      row.undercut = row.other ~= nil and row.other < row.unit
      out[#out + 1] = row
    end
  end
  table.sort(out, function(x, y)
    if x.undercut ~= y.undercut then return x.undercut end
    if x.name ~= y.name then return x.name < y.name end
    return (x.auction or 0) < (y.auction or 0)
  end)
  return out
end

-- Looks every item you sell up, one after the other. progress(done, all) while it runs, then done(nil) or done(reason).
function Mine.check(progress, done)
  local ids, seen = {}, {}
  for _, r in ipairs(Mine.rows()) do if not seen[r.id] then seen[r.id] = true; ids[#ids + 1] = { r.id, r.name } end end
  local i = 0
  local function nextOne()
    i = i + 1
    if i > #ids then done(nil); return end
    progress(i, #ids)
    TW.Scan.lookup(ids[i][1], ids[i][2], function(res, why)
      if not res then done(why); return end
      Mine.live[ids[i][1]] = res.other or false
      nextOne()
    end)
  end
  if #ids == 0 then done('You have no auctions.') else nextOne() end
end

-- Cancels the first auction that is undercut. Call it from a click. Returns true and its name, or false and why.
function Mine.cancelNext()
  local a = C_AuctionHouse
  if type(a) ~= 'table' or not a.CancelAuction then return false, 'This game has no function to cancel an auction with. Type /tw probe.' end
  for _, r in ipairs(Mine.rows()) do
    if r.undercut and r.checked and r.auction and (not a.CanCancelAuction or a.CanCancelAuction(r.auction)) then
      local ok, err = pcall(a.CancelAuction, r.auction)
      TW.log('cancel', r.auction, r.id, '->', ok, err)
      if not ok then return false, 'The game refused: ' .. tostring(err) end
      return true, r.name
    end
  end
  return false, 'No auction is undercut. Press Check prices first if you have not.'
end

function Mine.refresh()
  local a = C_AuctionHouse
  if TW.ahOpen and type(a) == 'table' and a.QueryOwnedAuctions then pcall(a.QueryOwnedAuctions, {}) end
end

TW.listen('AH', function(open)
  Mine.live = {}
  if open then Mine.refresh() end
end)
TW.event('OWNED_AUCTIONS_UPDATED', function() TW.fire('MINE') end)
TW.event('AUCTION_HOUSE_AUCTION_CREATED', Mine.refresh)
TW.event('AUCTION_CANCELED', Mine.refresh)
