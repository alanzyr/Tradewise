-- Tradewise: sharing prices with guild members who also run the addon. Off until turned on under Settings.
-- Everything goes over the guild's hidden addon channel; nothing is shown in chat.
--   H1 / H2            "I am here" and its answer. Prices are only sent when somebody has answered this session.
--   P1;<scan time>;<id>,<lowest>,<market>,<units>;...     prices of one scan, six items a message, two messages a second
-- A price that comes in replaces yours only when its scan is newer than what you have for that item, and not older
-- than two days. It counts for the tooltip, the price list and the history, not for the tips (those need the full
-- picture of a scan of your own).
local _, TW = ...
local Share = { queue = {}, got = 0 }
TW.Share = Share

local PREFIX = 'Tradewise'
local PER_MESSAGE, INTERVAL = 6, 0.5   -- six items stay under the 255 characters a message may hold

local function send(text)
  if not TW.on('share') or not (IsInGuild and IsInGuild()) then return end
  if C_ChatInfo and C_ChatInfo.SendAddonMessage then C_ChatInfo.SendAddonMessage(PREFIX, text, 'GUILD')
  elseif SendAddonMessage then SendAddonMessage(PREFIX, text, 'GUILD') end
end

function Share.hello() send('H1') end

-- queues the prices of the last scan
function Share.broadcast()
  if not TW.on('share') or not Share.peer then return 0 end
  local realm = TW.realm()
  local t, buf, n = realm.lastScan, {}, 0
  Share.queue = {}
  for id, it in pairs(realm.items) do
    if it.t and it.t >= t and not it.from then
      buf[#buf + 1] = id .. ',' .. math.floor(it.min + 0.5) .. ',' .. it.mkt .. ',' .. it.qty
      n = n + 1
      if #buf == PER_MESSAGE then Share.queue[#Share.queue + 1] = 'P1;' .. t .. ';' .. table.concat(buf, ';'); buf = {} end
    end
  end
  if #buf > 0 then Share.queue[#Share.queue + 1] = 'P1;' .. t .. ';' .. table.concat(buf, ';') end
  return n
end

local function takePrices(text, sender)
  local parts = {}
  for p in text:gmatch('[^;]+') do parts[#parts + 1] = p end
  local t = tonumber(parts[2])
  local now = time()
  if not t or t > now + 600 or t < now - 2 * 86400 then return end
  local items = TW.realm().items
  for i = 3, #parts do
    local id, min, mkt, qty = parts[i]:match('^(%d+),(%d+),(%d+),(%d+)$')
    id, min, mkt, qty = tonumber(id), tonumber(min), tonumber(mkt), tonumber(qty)
    if id and min and min > 0 and mkt > 0 and qty > 0 then
      local it = items[id]
      if not it then it = { h = {} }; items[id] = it end
      if not it.t or it.t < t then
        it.min, it.mkt, it.qty, it.t, it.from = min, mkt, qty, t, sender
        it.lad = { min, qty }
        TW.Prices.day(it, t, mkt, min, qty)
        Share.got = Share.got + 1
      end
    end
  end
end

local function receive(prefix, text, channel, sender)
  if prefix ~= PREFIX or channel ~= 'GUILD' or not TW.on('share') then return end
  sender = (sender or ''):match('^([^%-]+)') or sender
  if sender == (UnitName and UnitName('player')) then return end
  if text == 'H1' then Share.peer = true; send('H2')
  elseif text == 'H2' then Share.peer = true
  elseif text:sub(1, 3) == 'P1;' then Share.peer = true; takePrices(text, sender) end
end

TW.listen('READY', function()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
  elseif RegisterAddonMessagePrefix then RegisterAddonMessagePrefix(PREFIX) end
  local t, acc = CreateFrame('Frame'), 0
  t:SetScript('OnUpdate', function(_, dt)
    if #Share.queue == 0 then return end
    acc = acc + (dt or 0)
    if acc < INTERVAL then return end
    acc = 0
    send(table.remove(Share.queue, 1))
  end)
end)
TW.event('CHAT_MSG_ADDON', receive)
TW.event('PLAYER_ENTERING_WORLD', function() if not Share.greeted then Share.greeted = true; Share.hello() end end)
TW.listen('MODULES', function() if TW.on('share') and not Share.peer then Share.hello() end end)
TW.listen('SCAN_DONE', function()
  local n = Share.broadcast()
  if n > 0 then TW.print('Sharing ' .. n .. ' prices with your guild (about ' .. math.ceil(#Share.queue * INTERVAL / 60) .. ' min, in the background).') end
end)
