-- Tradewise: scanning the auction house, with the game's C_AuctionHouse functions (what /tw probe found on Forever).
-- Two ways to read everything:
--   all     C_AuctionHouse.ReplicateItems: every auction in one go. The game allows it about every 15 minutes.
--   browse  an empty search, read to its end: per item the lowest price and how many are for sale, nothing more.
--           After it, the items that look like a tip are looked up one by one, so the tips know how many units there are.
-- And one item at a time (lookup): every auction of it, which is what selling, buying and the undercut check need.
local _, TW = ...
local S = { state = 'idle', byAuction = {}, keys = {} }
TW.Scan = S

local CHUNK = 2000           -- rows read per frame in an "all" scan, so the game does not freeze
local ALL_WAIT, WAIT = 45, 12
local ALL_EVERY = 15 * 60
local REFINE_MAX = 40        -- lookups after a browse scan

local startAt, sentAt, tries, rows, cursor, raw, job, scanTime, seen
local finishScan, search

local function AH() return C_AuctionHouse end
local function progress(text, frac) S.text, S.frac = text, frac; TW.fire('SCAN_PROGRESS', text, frac) end
local function ready() local a = AH(); return not a.IsThrottledMessageSystemReady or a.IsThrottledMessageSystemReady() end
local function sorts()
  local E = Enum and Enum.AuctionHouseSortOrder
  if E and E.Price then return { { sortOrder = E.Price, reverseSort = false } } end
  return {}
end

function S.stop(why)
  if S.state == 'idle' then return end
  local j = job
  S.state, raw, job = 'idle', nil, nil
  progress(why or 'stopped', nil)
  if why and (not j or j.quiet) then TW.print('Scan ' .. why .. '.') end     -- a lookup tells its caller instead
  TW.fire('SCAN_END')
  if j then j.cb(nil, why) end
end

-- ===== one item =====
local function finishJob()
  local j, a = job, AH()
  local res = { units = 0, auctions = 0, list = {}, commodity = j.commodity }
  if j.commodity then
    for i = 1, a.GetNumCommoditySearchResults(j.id) or 0 do
      local r = a.GetCommoditySearchResultInfo(j.id, i)
      if r and r.unitPrice and r.unitPrice > 0 then
        res.list[#res.list + 1] = { r.unitPrice, r.quantity or 1, (r.containsOwnerItem or r.containsAccountItem) and true or false, r.auctionID }
      end
    end
  elseif j.key then
    for i = 1, a.GetNumItemSearchResults(j.key) or 0 do
      local r = a.GetItemSearchResultInfo(j.key, i)
      if r and r.buyoutAmount and r.buyoutAmount > 0 then
        local qty = (r.quantity and r.quantity > 0) and r.quantity or 1
        res.list[#res.list + 1] = { r.buyoutAmount, qty, (r.containsOwnerItem or r.containsAccountItem) and true or false, r.auctionID }
        if r.auctionID then S.byAuction[r.auctionID] = { id = j.id, qty = qty, buyout = r.buyoutAmount } end
      end
    end
  end
  table.sort(res.list, function(x, y) return x[1] < y[1] end)
  local copy = {}
  for i, r in ipairs(res.list) do
    res.units, res.auctions = res.units + r[2], res.auctions + 1
    if not res.min then res.min = r[1] end
    if r[3] then res.mine = res.mine or r[1] else res.other = res.other or r[1] end
    copy[i] = { r[1], r[2] }
  end
  if #copy > 0 then TW.Prices.store(TW.realm(), j.id, copy, res.auctions, time()) end
  if not j.quiet then TW.log('lookup done', j.id, 'commodity', j.commodity, 'auctions', res.auctions, 'units', res.units, 'min', res.min, 'other', res.other, 'mine', res.mine) end
  job = nil
  if not j.quiet then S.state = 'idle'; progress('done', 1); TW.fire('SCAN_END') end
  j.cb(res)
end

-- starts the search for one item; quiet = part of a scan, not a lookup of its own
search = function(id, cb, quiet, key)
  job = { id = id, cb = cb, quiet = quiet, more = 0, ask = key or S.keys[id] }
  tries = 0
  S.state = 'sendSearch'
end

local function readSearch()
  local j, a = job, AH()
  if j.commodity then
    if a.HasFullCommoditySearchResults and not a.HasFullCommoditySearchResults(j.id) and j.more < 20 then
      if ready() then j.more = j.more + 1; a.RequestMoreCommoditySearchResults(j.id); sentAt = GetTime(); S.state = 'waitSearch' end
      return
    end
  elseif j.key and a.HasFullItemSearchResults and not a.HasFullItemSearchResults(j.key) and j.more < 20 then
    if ready() then j.more = j.more + 1; a.RequestMoreItemSearchResults(j.key); sentAt = GetTime(); S.state = 'waitSearch' end
    return
  end
  finishJob()
end

-- Looks one item up. cb gets { min, other (lowest of other sellers), mine (your lowest), units, auctions, commodity,
-- list (each { price for one, units, yours, auction id }) } or nil and the reason. key: the game's item key when the
-- caller has it (gear comes in variants; without a key the one the price list gave is used, else the bare item).
function S.lookup(id, name, cb, key)
  local ok, why = S.can()
  if not ok then TW.log('lookup refused', id, why); cb(nil, why); return false end
  startAt = GetTime()
  search(id, cb, false, key)
  progress('checking ' .. (name or ('item ' .. id)), 0)
  TW.fire('SCAN_START')
  return true
end
function S.isLookup() return job ~= nil and not job.quiet end

-- ===== everything =====
-- after a browse scan: the items that look like a tip are looked up, one after the other
local function refine()
  local ids = (TW.on('tips') and TW.Tips.candidates) and TW.Tips.candidates(REFINE_MAX) or {}
  local i = 0
  local function nextOne()
    i = i + 1
    if i > #ids then finishScan(); return end
    progress(string.format('checking tip %d of %d', i, #ids), i / #ids)
    search(ids[i], function(res) if res and res.auctions > 0 then S.diag.refinedOk = S.diag.refinedOk + 1 end; if S.state ~= 'idle' then nextOne() end end, true)
  end
  S.state = 'refine'
  S.diag.refined, S.diag.refinedOk = #ids, 0
  nextOne()
end

finishScan = function()
  local realm = TW.realm()
  realm.lastScan = scanTime
  realm.scans = (realm.scans or 0) + 1
  local secs = math.floor(GetTime() - startAt + 0.5)
  S.diag.secs = secs
  TW.db.diag = S.diag
  S.state, raw, job = 'idle', nil, nil
  progress('done', 1)
  TW.print(string.format('Scan done: %d items%s in %d s.', S.diag.items or 0, S.diag.auctions and (' from ' .. S.diag.auctions .. ' auctions') or '', secs))
  TW.fire('SCAN_END')
  TW.fire('SCAN_DONE')
end

-- "all": is the buyout of a row for the whole stack or for one unit? Nothing here settles it for this game, so the
-- data decides: for items sold in stacks of different sizes, the right reading is the one where the prices of one
-- item lie closer together. With no such item to judge by, the buyout is taken as the price of the stack.
local function finishAll()
  local unitVotes, stackVotes = 0, 0
  for _, e in pairs(raw) do
    if #e >= 4 then
      local loB, hiB, loU, hiU, c0, mixed = nil, nil, nil, nil, e[2], false
      for i = 1, #e, 2 do
        local b, c = e[i], e[i + 1]
        local u = b / c
        if c ~= c0 then mixed = true end
        if not loB or b < loB then loB = b end
        if not hiB or b > hiB then hiB = b end
        if not loU or u < loU then loU = u end
        if not hiU or u > hiU then hiU = u end
      end
      if mixed then
        if hiB / loB < hiU / loU then unitVotes = unitVotes + 1 elseif hiU / loU < hiB / loB then stackVotes = stackVotes + 1 end
      end
    end
  end
  local perUnit = unitVotes > stackVotes
  local realm, items = TW.realm(), 0
  for id, e in pairs(raw) do
    local list = {}
    for i = 1, #e, 2 do list[#list + 1] = { perUnit and e[i] or e[i] / e[i + 1], e[i + 1] } end
    TW.Prices.store(realm, id, list, #list, scanTime)
    items = items + 1
  end
  S.diag.items, S.diag.perUnit, S.diag.unitVotes, S.diag.stackVotes = items, perUnit, unitVotes, stackVotes
  finishScan()
end

local function readAllChunk()
  local a = AH()
  local to = math.min(rows - 1, cursor + CHUNK - 1)
  for i = cursor, to do
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemId = a.GetReplicateItemInfo(i)
    if #S.diag.rows < 5 then S.diag.rows[#S.diag.rows + 1] = { a.GetReplicateItemInfo(i) } end
    if itemId and itemId > 0 and buyout and buyout > 0 then
      count = (count and count > 0) and count or 1
      local e = raw[itemId]
      if not e then e = {}; raw[itemId] = e end
      e[#e + 1] = buyout
      e[#e + 1] = count
      S.diag.auctions = S.diag.auctions + 1
    end
  end
  cursor = to + 1
  progress(string.format('reading %d of %d auctions', cursor, rows), rows > 0 and cursor / rows or 1)
  if cursor >= rows then finishAll() end
end

local function finishBrowse()
  local a, realm = AH(), TW.realm()
  local results, by = a.GetBrowseResults() or {}, {}
  for _, r in ipairs(results) do
    local id = r.itemKey and r.itemKey.itemID
    if id and r.minPrice and r.minPrice > 0 then
      local e = by[id]
      if not e then e = { min = r.minPrice, qty = 0, key = r.itemKey }; by[id] = e end
      if r.minPrice < e.min then e.min, e.key = r.minPrice, r.itemKey end
      e.qty = e.qty + ((r.totalQuantity and r.totalQuantity > 0) and r.totalQuantity or 1)
    end
  end
  local items = 0
  S.keys = {}
  for id, e in pairs(by) do TW.Prices.storeBrief(realm, id, e.min, e.qty, scanTime); S.keys[id] = e.key; items = items + 1 end
  S.diag.items, S.diag.entries, S.diag.listSecs = items, #results, math.floor(GetTime() - startAt + 0.5)
  local first = results[1]
  if first then S.diag.rows[1] = { itemID = first.itemKey and first.itemKey.itemID, minPrice = first.minPrice, totalQuantity = first.totalQuantity } end
  realm.lastScan = scanTime          -- the tips look at what this scan saw
  refine()
end

local function startBrowse()
  S.diag.mode, S.diag.auctions, seen = 'browse', nil, 0
  tries = 0
  S.state = 'sendBrowse'
  progress('asking for the price list', 0)
end

local function onUpdate()
  if S.state == 'idle' then return end
  local now, a = GetTime(), AH()
  if not TW.ahOpen then S.stop('ended: the auction house was closed'); return end
  if S.state == 'waitAll' then
    if now - sentAt > ALL_WAIT then
      TW.db.allSilent = (TW.db.allSilent or 0) + 1
      TW.print('The fast scan got no answer' .. (TW.db.allSilent >= 2 and ' again, so it is not tried any more' or ' (the game allows it about every 15 minutes)') .. '. Reading the price list instead.')
      startBrowse()
    end
  elseif S.state == 'readAll' then readAllChunk()
  elseif S.state == 'sendBrowse' then
    if ready() then
      a.SendBrowseQuery({ searchString = '', sorts = sorts(), filters = {}, itemClassFilters = {} })
      sentAt, S.state = now, 'waitBrowse'
    end
  elseif S.state == 'moreBrowse' then
    if not a.HasFullBrowseResults or a.HasFullBrowseResults() then finishBrowse()
    elseif ready() then a.RequestMoreBrowseResults(); sentAt, S.state = now, 'waitBrowse' end
  elseif S.state == 'waitBrowse' then
    if now - sentAt > WAIT then
      tries = tries + 1
      if tries > 3 then S.stop('ended: the auction house did not answer'); return end
      S.state = seen > 0 and 'moreBrowse' or 'sendBrowse'
    end
  elseif S.state == 'sendSearch' then
    if ready() then
      if not job.quiet then TW.log('lookup ask', job.id, job.ask or 'bare key') end
      a.SendSearchQuery(job.ask or a.MakeItemKey(job.id), sorts(), false)
      sentAt, S.state = now, 'waitSearch'
    end
  elseif S.state == 'waitSearch' then
    if now - sentAt > WAIT then
      tries = tries + 1
      if tries > 2 then
        local j = job
        if j.quiet then job = nil; S.state = 'refine'; j.cb(nil) else TW.log('lookup: no answer', j.id); S.stop('ended: the auction house did not answer') end
        return
      end
      S.state = 'sendSearch'
    end
  elseif S.state == 'readSearch' then readSearch()
  end
end

TW.event('REPLICATE_ITEM_LIST_UPDATE', function()
  if S.state ~= 'waitAll' then return end
  TW.db.allSilent = 0
  rows = AH().GetNumReplicateItems() or 0
  cursor = 0
  if rows == 0 then startBrowse() else S.state = 'readAll' end
end)
local function browseAnswer(added)
  if S.state ~= 'waitBrowse' then return end
  seen = seen + (type(added) == 'table' and #added or 1)
  tries = 0
  progress(seen > 1 and ('price list: ' .. seen .. ' entries so far') or 'reading the price list', nil)
  S.state = 'moreBrowse'
end
TW.event('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED', function() browseAnswer() end)
TW.event('AUCTION_HOUSE_BROWSE_RESULTS_ADDED', browseAnswer)
TW.event('COMMODITY_SEARCH_RESULTS_UPDATED', function(itemID)
  if job and not job.quiet then TW.log('event commodity results', itemID, 'state', S.state) end
  if job and S.state == 'waitSearch' and itemID == job.id then job.commodity = true; S.state = 'readSearch' end
end)
TW.event('ITEM_SEARCH_RESULTS_UPDATED', function(itemKey)
  if job and not job.quiet then TW.log('event item results', itemKey, 'state', S.state) end
  if job and S.state == 'waitSearch' and type(itemKey) == 'table' and itemKey.itemID == job.id then job.commodity, job.key = false, itemKey; S.state = 'readSearch' end
end)

function S.can()
  local a = C_AuctionHouse
  if type(a) ~= 'table' or not a.SendBrowseQuery or not a.GetBrowseResults or not a.SendSearchQuery or not a.MakeItemKey then
    return false, 'This game does not have the auction house functions Tradewise scans with. Type /tw probe and send the result.'
  end
  if not TW.ahOpen then return false, 'Open the auction house first.' end
  if S.state ~= 'idle' then return false, 'A scan is already running.' end
  return true
end

function S.start()
  local ok, why = S.can()
  if not ok then TW.print(why); return false end
  job, raw = nil, {}
  startAt, scanTime = GetTime(), time()
  S.diag = { at = scanTime, rows = {}, auctions = 0 }
  TW.fire('SCAN_START')
  local a = AH()
  if TW.db.opt.fastScan and a.ReplicateItems and a.GetNumReplicateItems and (TW.db.allSilent or 0) < 2 and scanTime - (TW.db.lastAll or 0) >= ALL_EVERY then
    TW.db.lastAll = scanTime
    S.diag.mode = 'all'
    a.ReplicateItems()
    sentAt, S.state = GetTime(), 'waitAll'
    progress('asking for every auction at once', 0)
  else
    startBrowse()
  end
  return true
end

TW.listen('READY', function()
  local ticker = CreateFrame('Frame')
  ticker:SetScript('OnUpdate', function()
    if S.state == 'idle' then return end
    if not TW.call(onUpdate) then S.stop('ended: an error, see above') end
  end)
end)
