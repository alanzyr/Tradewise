-- Tradewise: your own auctions. Which of them somebody has undercut, and cancelling those, one for every click.
local _, TW = ...
local Mine = { live = {} }
TW.Mine = Mine

-- Your auctions that are still running: { index, id, name, count, unit (price for one), other (lowest of other
-- sellers, nil when not known), checked (looked up just now), undercut }
function Mine.rows()
  local out = {}
  if type(GetNumAuctionItems) ~= 'function' then return out end
  for i = 1, (GetNumAuctionItems('owner')) or 0 do
    local name, _, count, quality, _, _, _, _, _, buyout, _, _, _, _, _, sold, itemId = GetAuctionItemInfo('owner', i)
    itemId = (itemId and itemId ~= 0) and itemId or TW.itemId(GetAuctionItemLink and GetAuctionItemLink('owner', i))
    count = (count and count > 0) and count or 1
    if itemId and sold ~= 1 and buyout and buyout > 0 then
      local row = { index = i, id = itemId, name = name or ('Item ' .. itemId), q = quality, count = count, unit = buyout / count }
      local live = Mine.live[itemId]
      if live ~= nil then row.checked = true; row.other = live or nil
      else
        -- from the last scan: its lowest price may be your own auction, so it only counts when it is lower than yours
        local it = TW.Prices.get(itemId)
        if it and it.min < row.unit then row.other = it.min end
      end
      row.undercut = row.other ~= nil and row.other < row.unit
      out[#out + 1] = row
    end
  end
  table.sort(out, function(a, b)
    if a.undercut ~= b.undercut then return a.undercut end
    if a.name ~= b.name then return a.name < b.name end
    return a.index < b.index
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
  if type(CancelAuction) ~= 'function' then return false, 'This game has no function to cancel an auction with. Type /tw probe.' end
  for _, r in ipairs(Mine.rows()) do
    if r.undercut and r.checked then
      local ok, err = pcall(CancelAuction, r.index)
      if not ok then return false, 'The game refused: ' .. tostring(err) end
      return true, r.name
    end
  end
  return false, 'No auction is undercut. Press Check prices first if you have not.'
end

TW.listen('AH', function(open)
  Mine.live = {}
  if open and type(GetOwnerAuctionItems) == 'function' then pcall(GetOwnerAuctionItems) end
end)
TW.event('AUCTION_OWNED_LIST_UPDATE', function() TW.fire('MINE') end)
