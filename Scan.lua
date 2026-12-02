-- Tradewise: scanning the auction house.
-- Two ways. Fast: one query for everything (the game allows it about every 15 minutes). Otherwise page by page, 50
-- auctions at a time, as fast as the game accepts queries. Both read the same rows and end in the same place.
-- Written for the auction house functions of Classic (QueryAuctionItems, GetAuctionItemInfo). If the game has only
-- the newer ones (C_AuctionHouse), the scan says so instead of failing; /tw probe then tells what there is.
local _, TW = ...
local S = { state = 'idle' }
TW.Scan = S

local PAGE = 50
local CHUNK = 1500        -- rows read per frame in a fast scan, so the game does not freeze
local WAIT_MAX = 12       -- seconds to wait for an answer before the page is asked again

local byItem, rows, auctions, noBuyout, unread
local page, pages, total, sentAt, tries, readAt, startAt, cursor, last
local job          -- set while one item is looked up instead of everything: { id, name, cb }

local function progress(text, frac) S.text, S.frac = text, frac; TW.fire('SCAN_PROGRESS', text, frac) end

function S.stop(why)
  if S.state == 'idle' then return end
  S.state = 'idle'
  byItem, rows = nil, nil
  local j = job
  job = nil
  progress(why or 'stopped', nil)
  if why and not j then TW.print('Scan ' .. why .. '.') end
  if j then j.cb(nil, why) end
  TW.fire('SCAN_END')
end

-- one row of the list: adds the auction to its item
local function readRow(i)
  local name, _, count, quality, _, _, _, _, _, buyout, _, _, _, owner, _, _, itemId = GetAuctionItemInfo('list', i)
  if not itemId or itemId == 0 then
    local link = GetAuctionItemLink and GetAuctionItemLink('list', i)
    itemId = TW.itemId(link)
  end
  if not itemId then return false end
  if job and itemId ~= job.id then return true end
  if S.diag and #S.diag.rows < 5 then S.diag.rows[#S.diag.rows + 1] = { GetAuctionItemInfo('list', i) } end
  auctions = auctions + 1
  count = (count and count > 0) and count or 1
  local e = byItem[itemId]
  if not e then e = { list = {}, n = 0 }; byItem[itemId] = e end
  e.n = e.n + 1
  if name and name ~= '' and not e.name then e.name, e.q = name, quality end
  if buyout and buyout > 0 then e.list[#e.list + 1] = { buyout / count, count, owner, page }
  else noBuyout = noBuyout + 1 end
  return true
end

-- one item was looked up: its price is stored, and the caller gets what is for sale right now
local function finishJob()
  local j, e = job, byItem[job.id]
  local me = UnitName and UnitName('player') or nil
  local res = { units = 0, auctions = e and e.n or 0, list = e and e.list or {}, shown = j.single or (page - 1) }
  for _, a in ipairs(res.list) do
    res.units = res.units + a[2]
    if not res.min or a[1] < res.min then res.min = a[1] end
    if me and a[3] == me then if not res.mine or a[1] < res.mine then res.mine = a[1] end
    elseif not res.other or a[1] < res.other then res.other = a[1] end
  end
  if e and #e.list > 0 and not j.single then
    local copy = {}
    for i, a in ipairs(e.list) do copy[i] = { a[1], a[2] } end
    TW.Prices.store(TW.realm(), j.id, copy, e.n, time())
  end
  S.state, byItem, job = 'idle', nil, nil
  progress('done', 1)
  TW.fire('SCAN_END')
  j.cb(res)
end

local function finish()
  if job then finishJob(); return end
  local realm, now, items = TW.realm(), time(), 0
  for id, e in pairs(byItem) do
    if #e.list > 0 then
      TW.Prices.store(realm, id, e.list, e.n, now)
      local it = realm.items[id]
      if it and e.name then it.n, it.q = e.name, e.q end
      items = items + 1
    end
  end
  realm.lastScan = now
  realm.scans = (realm.scans or 0) + 1
  local secs = math.floor(GetTime() - startAt + 0.5)
  S.diag.auctions, S.diag.items, S.diag.unread, S.diag.secs, S.diag.noBuyout = auctions, items, unread, secs, noBuyout
  TW.db.diag = S.diag
  S.state = 'idle'
  byItem = nil
  progress('done', 1)
  TW.print(string.format('Scan done: %d auctions of %d items in %d s.%s', auctions, items, secs,
    unread > 0 and (' ' .. unread .. ' rows could not be read.') or ''))
  TW.fire('SCAN_END')
  TW.fire('SCAN_DONE')
end

local function sendPage()
  -- name, min level, max level, page, usable, quality, everything at once, exact match, filter
  QueryAuctionItems(job and job.name or '', nil, nil, page, nil, nil, false, job and true or false, nil)
  sentAt, S.state = GetTime(), 'waitPage'
end

local function readPage()
  local batch, all = GetNumAuctionItems('list')
  batch, all = batch or 0, all or 0
  -- rows whose item the game has not loaded yet come back empty; give them a moment before going on
  local missing = 0
  for i = 1, batch do
    local _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, itemId = GetAuctionItemInfo('list', i)
    if (not itemId or itemId == 0) and not (GetAuctionItemLink and GetAuctionItemLink('list', i)) then missing = missing + 1 end
  end
  if missing > 0 and tries < 4 then tries = tries + 1; readAt = GetTime() + 0.4; S.state = 'retryRead'; return end
  for i = 1, batch do if not readRow(i) then unread = unread + 1 end end
  if job and job.single then finish(); return end
  total = all
  pages = math.ceil(all / PAGE)
  page = page + 1
  tries = 0
  if batch == 0 or page >= pages then finish(); return end
  progress(string.format('page %d of %d', page, pages), page / pages)
  S.state = 'nextPage'
end

local function onUpdate()
  if S.state == 'idle' then return end
  local now = GetTime()
  if not TW.ahOpen then S.stop('ended: the auction house was closed'); return end
  if S.state == 'nextPage' then
    if CanSendAuctionQuery() then sendPage() end
  elseif S.state == 'waitPage' or S.state == 'waitAll' then
    if now - sentAt > (S.state == 'waitAll' and 40 or WAIT_MAX) then
      tries = tries + 1
      if tries > 3 then S.stop('ended: the auction house did not answer'); return end
      if S.state == 'waitAll' then page = 0; S.state = 'nextPage'; TW.print('The fast scan got no answer. Scanning page by page.')
      else S.state = 'nextPage' end
    end
  elseif S.state == 'retryRead' then
    if now >= readAt then readPage() end
  elseif S.state == 'readAll' then
    local to = math.min(rows, cursor + CHUNK - 1)
    for i = cursor, to do if not readRow(i) then unread = unread + 1 end end
    cursor = to + 1
    progress(string.format('reading %d of %d auctions', to, rows), rows > 0 and to / rows or 1)
    if cursor > rows then finish() end
  end
end

TW.event('AUCTION_ITEM_LIST_UPDATE', function()
  if S.state == 'waitPage' then readPage()
  elseif S.state == 'waitAll' then
    rows = GetNumAuctionItems('list') or 0
    cursor = 1
    if rows == 0 then finish() else S.state = 'readAll' end
  end
end)

function S.can()
  if type(QueryAuctionItems) ~= 'function' or type(GetAuctionItemInfo) ~= 'function' or type(CanSendAuctionQuery) ~= 'function' then
    return false, 'This game does not have the auction house functions Tradewise scans with. Type /tw probe and send the result.'
  end
  if not TW.ahOpen then return false, 'Open the auction house first.' end
  if S.state ~= 'idle' then return false, 'A scan is already running.' end
  return true
end

-- Looks one item up by its exact name. cb gets { min, other (lowest of other sellers), mine (your lowest), units,
-- auctions, list (each { price for one, units, seller, page }), shown (the page the game shows now) } or nil and the
-- reason. With `single` only that page is asked for, to bring it back on screen; no price is stored then.
function S.lookup(id, name, cb, single)
  local ok, why = S.can()
  if not ok then cb(nil, why); return false end
  if not name then cb(nil, 'The game has not loaded the name of that item yet.'); return false end
  job = { id = id, name = name, cb = cb, single = single }
  byItem, auctions, noBuyout, unread, tries, page, pages, total = {}, 0, 0, 0, 0, single or 0, 0, 0
  startAt = GetTime()
  S.diag = nil
  S.state = 'nextPage'
  progress('checking ' .. name, 0)
  TW.fire('SCAN_START')
  return true
end

function S.isLookup() return job ~= nil end

function S.start()
  local ok, why = S.can()
  if not ok then TW.print(why); return false end
  job = nil
  byItem, auctions, noBuyout, unread, tries, page, pages, total = {}, 0, 0, 0, 0, 0, 0, 0
  startAt = GetTime()
  S.diag = { at = time(), rows = {} }
  local canQuery, canAll = CanSendAuctionQuery()
  S.diag.canQuery, S.diag.canAll = canQuery, canAll
  TW.fire('SCAN_START')
  if TW.db.opt.fastScan and canAll then
    S.diag.mode = 'all'
    QueryAuctionItems('', nil, nil, 0, nil, nil, true, false, nil)
    sentAt, S.state = GetTime(), 'waitAll'
    progress('asking for every auction at once', 0)
  else
    S.diag.mode = 'pages'
    if TW.db.opt.fastScan then TW.print('The fast scan is not ready yet (the game allows it about every 15 minutes). Scanning page by page.') end
    S.state = 'nextPage'
    progress('starting', 0)
  end
  return true
end

TW.listen('READY', function()
  local ticker = CreateFrame('Frame')
  ticker:SetScript('OnUpdate', onUpdate)
end)
