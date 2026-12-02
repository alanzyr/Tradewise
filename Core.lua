-- Tradewise: the shared table, saved data, the features that can be turned on and off, events and the slash command.
local ADDON, TW = ...
TW.version = '0.4.3'

-- Every feature the player can turn off. Scanning itself is the core and is always there.
TW.MODULES = {
  { key = 'tooltip', label = 'Prices in item tooltips', tip = 'Lowest buyout and market value of an item, from your own scans, in its tooltip.' },
  { key = 'history', label = 'Price history', tip = 'Keeps one price per item and day. Trends and the tips that compare with the normal price need it.' },
  { key = 'tips', label = 'Investment tips', tip = 'After a scan: items under their vendor price, items far under their normal price, and prices that rise or fall.' },
  { key = 'sell', label = 'Sell', tip = 'A tab that lists what you carry, checks the lowest price right now and posts it a little under.' },
  { key = 'buylist', label = 'Buy list', tip = 'Items you want and the most you pay for one. After a scan the list shows what is for sale under that.' },
  { key = 'crafting', label = 'Crafting profit', tip = 'Open a profession once and its recipes are remembered: what the materials cost, what the result sells for.' },
  { key = 'ledger', label = 'Ledger', tip = 'Records what you sell and buy on the auction house and your gold day by day.' },
  { key = 'share', off = true, label = 'Share prices with your guild', tip = 'After a scan your prices are sent to guild members who also run Tradewise, and theirs are taken in when they are newer than yours. Nothing is shown in chat. Off until you turn it on.' },
  { key = 'minimap', label = 'Minimap button', tip = 'A button at the minimap that opens Tradewise. Drag it to move it.' },
  { key = 'ahbutton', label = 'Buttons on the auction house', tip = 'A Scan button and a Tradewise button above the auction house window.' },
}
local DEFAULT_OPT = {
  fastScan = true,       -- one query for the whole auction house when the game allows it (about every 15 minutes)
  dealPct = 30,          -- a deal is at least this many percent under the normal price
  minProfit = 10000,     -- copper: the smallest profit worth a tip
  keepDays = 30,         -- days of price history per item
  tipAge = true,         -- show how old the price is in the tooltip
  undercut = 1,          -- copper under the lowest other seller when selling
  floorPct = 50,         -- never post under this many percent of the normal price
  bidPct = 95,           -- the starting bid as a percent of the buyout
  duration = 2,          -- 1 short, 2 medium, 3 long
}

function TW.print(msg) if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cff66ccffTradewise|r: ' .. tostring(msg)) end end

-- 12g 34s, 5s 06c, 7c
function TW.money(c)
  if not c then return '-' end
  c = math.floor(c + 0.5)
  local sign = ''
  if c < 0 then sign = '-'; c = -c end
  local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  if g > 0 then return sign .. string.format('|cffffd100%dg|r |cffc7c7cf%02ds|r', g, s) end
  if s > 0 then return sign .. string.format('|cffc7c7cf%ds|r |cffeda55f%02dc|r', s, k) end
  return sign .. string.format('|cffeda55f%dc|r', k)
end

-- the same without colours, for an input box: 12g 34s 56c
function TW.moneyText(c)
  c = math.floor((c or 0) + 0.5)
  local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. 'g' end
  if s > 0 then out[#out + 1] = s .. 's' end
  if k > 0 or #out == 0 then out[#out + 1] = k .. 'c' end
  return table.concat(out, ' ')
end

-- "1g 20s 5c", "20s", "1.5g"; a bare number is gold. Returns copper, or nil when it is not a price.
function TW.parseMoney(text)
  text = (text or ''):lower():gsub(',', '.')
  local total, found = 0, false
  for num, unit in text:gmatch('([%d%.]+)%s*([gsc])') do
    local v = tonumber(num)
    if not v then return nil end
    total = total + v * (unit == 'g' and 10000 or unit == 's' and 100 or 1)
    found = true
  end
  if not found then
    local v = tonumber((text:match('^%s*([%d%.]+)%s*$')))
    if not v then return nil end
    total = v * 10000
  end
  return math.floor(total + 0.5)
end

function TW.ago(t)
  if not t or t == 0 then return 'never' end
  local d = time() - t
  if d < 90 then return 'just now' end
  if d < 5400 then return math.floor(d / 60 + 0.5) .. ' min ago' end
  if d < 129600 then return math.floor(d / 3600 + 0.5) .. ' h ago' end
  return math.floor(d / 86400 + 0.5) .. ' days ago'
end

-- a line for the log in the saved file: what was asked of the game and what came back
function TW.log(...)
  if not TW.db then return end
  local l = TW.db.log
  if not l then l = {}; TW.db.log = l end
  local parts = { ... }
  for i = 1, #parts do
    local v = parts[i]
    if type(v) == 'table' then
      local t = {}
      for k, x in pairs(v) do if type(x) ~= 'table' and type(x) ~= 'function' then t[#t + 1] = tostring(k) .. '=' .. tostring(x) end end
      table.sort(t)
      v = '{' .. table.concat(t, ',') .. '}'
    end
    parts[i] = tostring(v)
  end
  l[#l + 1] = date and date('%H:%M:%S ') .. table.concat(parts, ' ') or table.concat(parts, ' ')
  while #l > 80 do table.remove(l, 1) end
end

-- Runs a handler of the addon. An error in it is written to chat (once per error) and to the saved log instead of
-- vanishing: the game hides addon errors unless it is told to show them. Returns whether it went well.
local told = {}
function TW.call(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    err = tostring(err)
    TW.log('ERROR', err)
    if not told[err] then told[err] = true; TW.print('|cffff5555error|r ' .. err) end
  end
  return ok, err
end
function TW.safe(fn) return function(...) TW.call(fn, ...) end end

function TW.today() return math.floor(time() / 86400) end

function TW.on(key) return TW.db and TW.db.modules[key] and true or false end
function TW.setModule(key, on) TW.db.modules[key] = on and true or false; TW.fire('MODULES') end

-- The prices of this realm and faction: each faction has its own auction house.
function TW.realm()
  local key = (GetRealmName and GetRealmName() or '?') .. '-' .. (UnitFactionGroup and UnitFactionGroup('player') or '?')
  local r = TW.db.realms[key]
  if not r then r = { items = {}, lastScan = 0, scans = 0 }; TW.db.realms[key] = r end
  r.buy, r.ledger, r.gold = r.buy or {}, r.ledger or {}, r.gold or {}
  return r
end

function TW.itemId(link)
  if type(link) == 'number' then return link end
  if type(link) ~= 'string' then return nil end
  local id = link:match('item:(%d+)')
  return id and tonumber(id) or nil
end

-- name, quality, vendor price and icon of an item; the game may not have them yet the first time it is asked
function TW.info(id)
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not get or not id then return nil end
  local name, link, quality, _, _, _, _, stack, _, icon, sell = get(id)
  return name, quality, sell, icon, link, stack
end

function TW.icon(id)
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
  if GetItemIcon then return GetItemIcon(id) end
  local _, _, _, icon = TW.info(id)
  return icon
end

-- small signals inside the addon: TW.listen('SCAN_DONE', fn), TW.fire('SCAN_DONE', ...)
local listeners = {}
function TW.listen(what, fn) listeners[what] = listeners[what] or {}; table.insert(listeners[what], fn) end
function TW.fire(what, ...)
  local l = listeners[what]
  if not l then return end
  for i = 1, #l do TW.call(l[i], ...) end
end

local function initDB()
  TradewiseDB = TradewiseDB or {}
  local db = TradewiseDB
  db.v = db.v or 1
  db.modules = db.modules or {}
  for _, m in ipairs(TW.MODULES) do if db.modules[m.key] == nil then db.modules[m.key] = not m.off end end
  db.opt = db.opt or {}
  for k, v in pairs(DEFAULT_OPT) do if db.opt[k] == nil then db.opt[k] = v end end
  db.realms = db.realms or {}
  db.log = db.log or {}
  db.log[#db.log + 1] = '--- loaded ' .. TW.version
  db.recipes = db.recipes or {}
  TW.db = db
end

-- What the game offers for the auction house, written to chat and to the saved file so it can be read afterwards.
function TW.probe()
  local names = { 'QueryAuctionItems', 'GetInboxInvoiceInfo', 'GetInboxHeaderInfo', 'GetInboxNumItems', 'TakeInboxMoney', 'TakeInboxItem', 'AutoLootMailItem', 'GetItemInfo', 'GetItemIcon', 'GetMoney',
    'TooltipDataProcessor', 'AuctionHouseFrame', 'ItemLocation', 'ChatEdit_InsertLink', 'hooksecurefunc', 'SendAddonMessage', 'IsInGuild',
    'C_AuctionHouse', 'C_Container', 'C_Item', 'C_TradeSkillUI', 'C_Timer', 'C_ChatInfo', 'C_Mail' }
  local p = { at = time(), has = {}, build = GetBuildInfo and { GetBuildInfo() } or nil }
  local yes, no = {}, {}
  for _, n in ipairs(names) do
    local t = type(_G[n])
    p.has[n] = t
    if t ~= 'nil' then yes[#yes + 1] = n else no[#no + 1] = n end
  end
  if type(C_AuctionHouse) == 'table' then
    p.cah = {}
    for k, v in pairs(C_AuctionHouse) do if type(v) == 'function' then p.cah[#p.cah + 1] = k end end
    table.sort(p.cah)
  end
  -- the functions of the tables the addon talks to, by name
  p.fn = {}
  for _, t in ipairs({ 'C_TradeSkillUI', 'C_Container', 'C_ChatInfo', 'C_Mail' }) do
    if type(_G[t]) == 'table' then
      local l = {}
      for k, v in pairs(_G[t]) do if type(v) == 'function' then l[#l + 1] = k end end
      table.sort(l)
      p.fn[t] = l
    end
  end
  if type(C_Item) == 'table' then p.item = { GetItemInfo = type(C_Item.GetItemInfo), GetItemIconByID = type(C_Item.GetItemIconByID) } end
  if type(Enum) == 'table' then p.enum = { ItemCommodityStatus = Enum.ItemCommodityStatus, AuctionHouseSortOrder = Enum.AuctionHouseSortOrder, AuctionStatus = Enum.AuctionStatus } end
  if type(C_AuctionHouse) == 'table' and C_AuctionHouse.SupportsCopperValues then p.copper = { pcall(C_AuctionHouse.SupportsCopperValues) } end
  p.unknownEvents = TW.unknownEvents
  TW.db.probe = p
  TW.print('In the game: ' .. table.concat(yes, ', '))
  TW.print('Not in the game: ' .. (#no > 0 and table.concat(no, ', ') or 'nothing'))
  TW.print('Saved. Type /reload so the file on disk is written.')
end

local f = CreateFrame('Frame')
TW.frame = f
TW.unknownEvents = {}
local handlers = {}
function TW.event(name, fn)
  if not handlers[name] then
    handlers[name] = {}
    -- the game raises an error for an event it does not know; the addon then simply never hears it
    if not pcall(f.RegisterEvent, f, name) then TW.unknownEvents[#TW.unknownEvents + 1] = name end
  end
  table.insert(handlers[name], fn)
end
f:SetScript('OnEvent', function(_, event, ...)
  local h = handlers[event]
  if not h then return end
  for i = 1, #h do TW.call(h[i], ...) end
end)

TW.event('ADDON_LOADED', function(name)
  if name ~= ADDON then return end
  initDB()
  TW.fire('READY')
end)
TW.event('AUCTION_HOUSE_SHOW', function() TW.ahOpen = true; TW.fire('AH', true) end)
TW.event('AUCTION_HOUSE_CLOSED', function() TW.ahOpen = false; TW.fire('AH', false) end)

SLASH_TRADEWISE1 = '/tw'
SLASH_TRADEWISE2 = '/tradewise'
SlashCmdList = SlashCmdList or {}
SlashCmdList['TRADEWISE'] = TW.safe(function(msg)
  msg = (msg or ''):lower():match('^%s*(.-)%s*$')
  if msg == 'scan' then TW.Scan.start()
  elseif msg == 'stop' then TW.Scan.stop('stopped')
  elseif msg == 'probe' then TW.probe()
  elseif msg == 'tips' then if TW.ui then TW.ui.show('tips') end
  elseif msg:sub(1, 4) == 'buy ' then TW.Buy.slash(msg:sub(5))
  elseif msg == 'help' then
    TW.print('/tw opens the window. /tw scan scans the auction house (it must be open). /tw stop ends a scan. /tw tips shows the tips. /tw buy [item link] 1g 50s puts an item on the buy list. /tw probe lists what the game offers for the auction house.')
  else if TW.ui then TW.ui.toggle() end end
end)
