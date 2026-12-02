-- A stand-in for the game, for tools/test.js: frames that accept any call, a clock, and an auction house.
unpack = unpack or table.unpack
NOW, CLOCK = 1800000000, 100
function time() return NOW end
function GetTime() return CLOCK end
EVENTS, FRAMES, CHAT = {}, {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) CHAT[#CHAT + 1] = m end }

local function mock()
  local o = { scripts = {} }
  FRAMES[#FRAMES + 1] = o
  return setmetatable(o, { __index = function(_, k)
    if k == 'SetScript' or k == 'HookScript' then return function(self, n, f) self.scripts[n] = f end end
    if k == 'RegisterEvent' then return function(self, e) EVENTS[e] = self end end
    if k == 'CreateFontString' or k == 'CreateTexture' then return function() return mock() end end
    if k == 'IsShown' then return function(self) return rawget(self, 'shown') and true or false end end
    if k == 'Show' then return function(self) local was = rawget(self, 'shown'); rawset(self, 'shown', true); if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end end
    if k == 'Hide' then return function(self) rawset(self, 'shown', false) end end
    if k == 'SetText' then return function(self, t) rawset(self, 'text', t) end end
    if k == 'GetText' then return function(self) return rawget(self, 'text') or '' end end
    if k == 'SetChecked' then return function(self, v) rawset(self, 'checked', v) end end
    if k == 'GetChecked' then return function(self) return rawget(self, 'checked') end end
    if k == 'GetItem' then return function(self) return 'x', rawget(self, 'link') end end
    if k == 'AddLine' or k == 'AddDoubleLine' then return function(self, a, b) local l = rawget(self, 'lines') or {}; rawset(self, 'lines', l); l[#l + 1] = tostring(a) .. (type(b) == 'string' and (' = ' .. b) or '') end end
    return function() end
  end })
end
function CreateFrame() return mock() end
UIParent, GameTooltip, ItemRefTooltip = mock(), mock(), mock()
UISpecialFrames, SlashCmdList = {}, {}
ITEM_QUALITY_COLORS = { [0] = { r = .6, g = .6, b = .6 }, { r = 1, g = 1, b = 1 }, { r = .1, g = 1, b = 0 }, { r = 0, g = .4, b = 1 } }
function GetRealmName() return 'Testrealm' end
function UnitFactionGroup() return 'Alliance' end
function IsShiftKeyDown() return false end

-- items: id -> { name, quality, vendor price }
ITEMS = {}
function GetItemInfo(id)
  local i = ITEMS[id]
  if not i then return nil end
  return i[1], '|Hitem:' .. id .. '|h[' .. i[1] .. ']|h', i[2], 1, 1, 'x', 'y', 20, '', 'icon' .. id, i[3]
end
function GetItemIcon(id) return 'icon' .. id end

-- the auction house: AUCTIONS is every auction { id, count, buyout }; a query shows one page of 50 or all of them
AUCTIONS, SHOWN, CAN_ALL, QUERIES = {}, {}, false, 0
function CanSendAuctionQuery() return true, CAN_ALL end
function QueryAuctionItems(name, _, _, page, _, _, all, exact)
  QUERIES = QUERIES + 1
  SHOWN = {}
  local pool = AUCTIONS
  if exact then pool = {}; for _, a in ipairs(AUCTIONS) do if ITEMS[a[1]] and ITEMS[a[1]][1] == name then pool[#pool + 1] = a end end end
  MATCHED = #pool
  if all then for i = 1, #pool do SHOWN[i] = pool[i] end; CAN_ALL = false
  else for i = page * 50 + 1, math.min(#pool, page * 50 + 50) do SHOWN[#SHOWN + 1] = pool[i] end end
  PENDING = true
end
OWNED = {}      -- your own auctions: { id, count, buyout, sold (1 when sold) }
function GetNumAuctionItems(kind)
  if kind == 'owner' then return #OWNED, #OWNED end
  return #SHOWN, MATCHED or #AUCTIONS
end
function GetAuctionItemInfo(kind, i)
  if kind == 'owner' then
    local o = OWNED[i]
    if not o then return nil end
    return ITEMS[o[1]] and ITEMS[o[1]][1], 'tex', o[2], 1, true, 1, '', 1, 1, o[3], 0, false, nil, 'Me', nil, o[4] or 0, o[1], true
  end
  local a = SHOWN[i]
  if not a then return nil end
  local name = ITEMS[a[1]] and ITEMS[a[1]][1] or nil
  return name, 'tex', a[2], 1, true, 1, '', 1, 1, a[3], 0, false, nil, a[4] or 'Seller', nil, 0, a[1], true
end
function GetAuctionItemLink(_, i) local a = SHOWN[i]; return a and ('|Hitem:' .. a[1] .. '|h') or nil end

function fire(event, ...) local f = EVENTS[event]; if f then f.scripts.OnEvent(f, event, ...) end end
-- lets the game run for a while: frames tick, and a query that was sent is answered
function run(seconds)
  local steps = math.floor(seconds / 0.1)
  for _ = 1, steps do
    CLOCK = CLOCK + 0.1
    if GONE then
      for k = #SHOWN, 1, -1 do if SHOWN[k] == GONE then table.remove(SHOWN, k) end end
      for k = #AUCTIONS, 1, -1 do if AUCTIONS[k] == GONE then table.remove(AUCTIONS, k) end end
      GONE = nil
    end
    if PENDING then PENDING = false; fire('AUCTION_ITEM_LIST_UPDATE') end
    for i = 1, #FRAMES do local f = FRAMES[i].scripts.OnUpdate; if f then f(FRAMES[i], 0.1) end end
  end
end

-- the rest of the game the second stage talks to
function UnitName() return 'Me' end
MONEY = 500000
function GetMoney() return MONEY end
function hooksecurefunc(name, fn) local o = _G[name]; _G[name] = function(...) local r = { o(...) }; fn(...); return unpack(r) end end
-- bags: BAGS[bag][slot] = { id, count }
BAGS = { [0] = {} }
function GetContainerNumSlots(bag) return BAGS[bag] and 16 or 0 end
function GetContainerItemInfo(bag, slot) local s = BAGS[bag] and BAGS[bag][slot]; if not s then return nil end; return 'tex', s[2], false, 1, false, false, 'item:' .. s[1], false, false, s[1] end
function ClearCursor() CURSOR = nil end
function PickupContainerItem(bag, slot) CURSOR = BAGS[bag][slot] end
function ClickAuctionSellItemButton() SELLSLOT = CURSOR end
function GetAuctionSellItemInfo() return SELLSLOT and 'x' or nil end
POSTS = {}
function PostAuction(bid, buyout, duration, size, stacks) POSTS[#POSTS + 1] = { bid = bid, buyout = buyout, duration = duration, size = size, stacks = stacks, id = SELLSLOT and SELLSLOT[1] } end
BIDS, CANCELLED, SENT = {}, {}, {}
-- a buyout takes the auction off the page and off the auction house
function PlaceAuctionBid(_, i, bid)
  local a = SHOWN[i]
  if not a then return end
  BIDS[#BIDS + 1] = { id = a[1], bid = bid }
  -- the game takes the auction away a moment later, when the server has answered
  if bid >= a[3] then GONE = a end
end
function CancelAuction(i) CANCELLED[#CANCELLED + 1] = i end
function GetOwnerAuctionItems() end
function IsInGuild() return true end
function SendAddonMessage(_, text) SENT[#SENT + 1] = text end
function RegisterAddonMessagePrefix() end
-- mail: MAIL[i] = { kind, item name, money }
MAIL = {}
function GetInboxNumItems() return #MAIL end
function GetInboxInvoiceInfo(i) local m = MAIL[i]; if m then return m[1], m[2], 'Buyer', m[3], m[4] or m[3], 0, 0 end end
function GetInboxHeaderInfo(i) local m = MAIL[i]; if m then return nil, nil, 'Auction House', 'Auction successful', m[1] == 'seller' and m[3] or 0 end end
function TakeInboxItem() end
function TakeInboxMoney(i) if MAIL[i] then MAIL[i][3] = 0 end end
function AutoLootMailItem(i) if MAIL[i] then MAIL[i][3] = 0 end end
-- Enchanting: CRAFTS[i] = { name, product id or nil, { reagent id, count, ... } }
CRAFTS = {}
CRAFT_LINE = 'Enchanting'
function GetCraftDisplaySkillLine() return CRAFT_LINE end
function GetNumCrafts() return #CRAFTS end
function GetCraftInfo(i) return CRAFTS[i][1], nil, CRAFTS[i][3] and 'optimal' or 'header' end
function GetCraftItemLink(i) return CRAFTS[i][2] and ('item:' .. CRAFTS[i][2]) or '|Henchant:13890|h[x]|h' end
function GetCraftNumReagents(i) return #CRAFTS[i][3] / 2 end
function GetCraftReagentInfo(i, j) return 'r', 'tex', CRAFTS[i][3][j * 2], 0 end
function GetCraftReagentItemLink(i, j) return 'item:' .. CRAFTS[i][3][j * 2 - 1] end
-- a profession: SKILLS[i] = { name, product id, made, { reagent id, count, ... } }
SKILLS = {}
function GetTradeSkillLine() return 'Alchemy' end
function GetNumTradeSkills() return #SKILLS end
function GetTradeSkillInfo(i) return SKILLS[i][1], SKILLS[i][2] and 'optimal' or 'header' end
function GetTradeSkillItemLink(i) return SKILLS[i][2] and ('item:' .. SKILLS[i][2]) or nil end
function GetTradeSkillNumMade(i) return SKILLS[i][3], SKILLS[i][3] end
function GetTradeSkillNumReagents(i) return #SKILLS[i][4] / 2 end
function GetTradeSkillReagentInfo(i, j) return 'r', 'tex', SKILLS[i][4][j * 2], 0 end
function GetTradeSkillReagentItemLink(i, j) return 'item:' .. SKILLS[i][4][j * 2 - 1] end
