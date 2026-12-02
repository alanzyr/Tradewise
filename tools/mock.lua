-- A stand-in for the game, for tools/test.js: frames that accept any call, a clock, and the parts of the game the
-- addon talks to. The functions are the ones /tw probe found on Forever (C_AuctionHouse, C_Item, C_Container,
-- C_TradeSkillUI); what they return is written from the public documentation of those functions, not from this game.
unpack = unpack or table.unpack
NOW, CLOCK = 1800000000, 100
function time() return NOW end
function GetTime() return CLOCK end
EVENTS, FRAMES, CHAT, PENDING = {}, {}, {}, {}
UNKNOWN_EVENTS = { AUCTION_CANCELED = true }          -- the game raises an error for an event it does not know
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) CHAT[#CHAT + 1] = m end }

local function mock()
  local o = { scripts = {} }
  FRAMES[#FRAMES + 1] = o
  return setmetatable(o, { __index = function(_, k)
    if k == 'SetScript' or k == 'HookScript' then return function(self, n, f) self.scripts[n] = f end end
    if k == 'RegisterEvent' then return function(self, e) if UNKNOWN_EVENTS[e] then error('Attempt to register unknown event "' .. e .. '"') end; EVENTS[e] = self end end
    if k == 'CreateFontString' or k == 'CreateTexture' then return function() return mock() end end
    if k == 'IsShown' then return function(self) return rawget(self, 'shown') and true or false end end
    if k == 'Show' then return function(self) local was = rawget(self, 'shown'); rawset(self, 'shown', true); if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end end
    if k == 'Hide' then return function(self) rawset(self, 'shown', false) end end
    if k == 'SetText' then return function(self, t) rawset(self, 'text', t) end end
    if k == 'GetText' then return function(self) return rawget(self, 'text') or '' end end
    if k == 'SetChecked' then return function(self, v) rawset(self, 'checked', v) end end
    if k == 'GetChecked' then return function(self) return rawget(self, 'checked') end end
    if k == 'AddLine' or k == 'AddDoubleLine' then return function(self, a, b) local l = rawget(self, 'lines') or {}; rawset(self, 'lines', l); l[#l + 1] = tostring(a) .. (type(b) == 'string' and (' = ' .. b) or '') end end
    return function() end
  end })
end
function CreateFrame() return mock() end
UIParent, GameTooltip, ItemRefTooltip, AuctionHouseFrame = mock(), mock(), mock(), mock()
UISpecialFrames, SlashCmdList = {}, {}
ITEM_QUALITY_COLORS = { [0] = { r = .6, g = .6, b = .6 }, { r = 1, g = 1, b = 1 }, { r = .1, g = 1, b = 0 }, { r = 0, g = .4, b = 1 } }
Enum = { ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 }, AuctionHouseSortOrder = { Price = 0 }, TooltipDataType = { Item = 0 } }
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) TIPFN = fn end }
function date() return '' end
function GetRealmName() return 'Testrealm' end
function UnitFactionGroup() return 'Alliance' end
function UnitName() return 'Me' end
function IsShiftKeyDown() return false end
MONEY = 500000
function GetMoney() return MONEY end
function hooksecurefunc(a, b, c)
  local tbl, name, fn = _G, a, b
  if type(a) == 'table' then tbl, name, fn = a, b, c end
  local o = tbl[name]
  tbl[name] = function(...) local r = { o(...) }; fn(...); return unpack(r) end
end

-- items: id -> { name, quality, vendor price, commodity }
ITEMS = {}
C_Item = {
  GetItemInfo = function(id)
    local i = ITEMS[id]
    if not i then return nil end
    return i[1], '|Hitem:' .. id .. '|h[' .. i[1] .. ']|h', i[2], 1, 1, 'x', 'y', 20, '', 'icon' .. id, i[3]
  end,
  GetItemIconByID = function(id) return 'icon' .. id end,
}

-- bags: BAGS[bag][slot] = { id, count }
BAGS = { [0] = {} }
C_Container = {
  GetContainerNumSlots = function(bag) return BAGS[bag] and 16 or 0 end,
  GetContainerItemInfo = function(bag, slot) local s = BAGS[bag] and BAGS[bag][slot]; if s then return { itemID = s[1], stackCount = s[2], isBound = s[3] or false } end end,
}
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }

-- the auction house: AUCTIONS is every auction { id, units, price for one, yours, auction id }
AUCTIONS, CAN_ALL, PER_UNIT, COPPER, QUERIES, NEXT_ID, DEPOSIT = {}, false, false, true, 0, 1000, 0
POSTS, BIDS, CONFIRMED, CANCELLED, OWNED, REPL = {}, {}, {}, {}, {}, {}
local shown, groups = 0, {}
local function of(id)
  local l = {}
  for _, a in ipairs(AUCTIONS) do if a[1] == id then l[#l + 1] = a end end
  table.sort(l, function(x, y) return x[3] < y[3] end)
  return l
end
local function event(...) PENDING[#PENDING + 1] = { ... } end
C_AuctionHouse = {
  IsThrottledMessageSystemReady = function() return true end,
  SupportsCopperValues = function() return COPPER end,
  GetItemKeyFromItem = function(loc) return { itemID = BAGS[loc.bag][loc.slot][1], itemLevel = 60, itemSuffix = 0 } end,
  MakeItemKey = function(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end,
  -- wants the item's place in the bags, as the game does; a bare id is an error
  GetItemCommodityStatus = function(loc)
    if type(loc) ~= 'table' then error('bad argument #1 to GetItemCommodityStatus (Usage: local status = C_AuctionHouse.GetItemCommodityStatus(item))') end
    local id = BAGS[loc.bag][loc.slot][1]
    return ITEMS[id] and (ITEMS[id][4] and 2 or 1) or 0
  end,
  -- everything at once
  ReplicateItems = function() QUERIES = QUERIES + 1; if not CAN_ALL then return end; CAN_ALL = false; REPL = {}; for i, a in ipairs(AUCTIONS) do REPL[i] = a end; event('REPLICATE_ITEM_LIST_UPDATE') end,
  GetNumReplicateItems = function() return #REPL end,
  GetReplicateItemInfo = function(i)
    local a = REPL[i + 1]
    if not a then return nil end
    return ITEMS[a[1]][1], 'tex', a[2], 1, true, 1, '', 1, 1, PER_UNIT and a[3] or a[3] * a[2], 0, false, nil, 'Seller', nil, 0, a[1], true
  end,
  -- the price list: one entry per item, two entries a page here so that "more" is asked for
  SendBrowseQuery = function()
    QUERIES = QUERIES + 1
    local by, order = {}, {}
    for _, a in ipairs(AUCTIONS) do
      local g = by[a[1]]
      if not g then g = { itemKey = { itemID = a[1], itemLevel = 7 }, minPrice = a[3], totalQuantity = 0 }; by[a[1]] = g; order[#order + 1] = g end
      if a[3] < g.minPrice then g.minPrice = a[3] end
      g.totalQuantity = g.totalQuantity + a[2]
    end
    groups, shown = order, math.min(2, #order)
    event('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
  end,
  GetBrowseResults = function() local l = {}; for i = 1, shown do l[i] = groups[i] end; return l end,
  HasFullBrowseResults = function() return shown >= #groups end,
  RequestMoreBrowseResults = function()
    QUERIES = QUERIES + 1
    local added = {}
    for i = shown + 1, math.min(#groups, shown + 2) do added[#added + 1] = groups[i] end
    shown = shown + #added
    event('AUCTION_HOUSE_BROWSE_RESULTS_ADDED', added)
  end,
  -- one item
  SendSearchQuery = function(key)
    QUERIES = QUERIES + 1
    LASTKEY = key
    if ITEMS[key.itemID] and ITEMS[key.itemID][4] then event('COMMODITY_SEARCH_RESULTS_UPDATED', key.itemID) else event('ITEM_SEARCH_RESULTS_UPDATED', key) end
  end,
  GetNumCommoditySearchResults = function(id) return #of(id) end,
  GetCommoditySearchResultInfo = function(id, i) local a = of(id)[i]; if a then return { itemID = id, quantity = a[2], unitPrice = a[3], auctionID = a[5], containsOwnerItem = a[4] or false } end end,
  HasFullCommoditySearchResults = function() return true end,
  GetNumItemSearchResults = function(key) return #of(key.itemID) end,
  GetItemSearchResultInfo = function(key, i) local a = of(key.itemID)[i]; if a then return { itemKey = key, quantity = a[2], buyoutAmount = a[3], auctionID = a[5], containsOwnerItem = a[4] or false } end end,
  HasFullItemSearchResults = function() return true end,
  GetAuctionInfoByID = function() return nil end,
  -- buying
  PlaceBid = function(auctionID, amount)
    BIDS[#BIDS + 1] = { auction = auctionID, bid = amount }
    for _, a in ipairs(AUCTIONS) do if a[5] == auctionID and amount >= a[3] then GONE = a end end
  end,
  StartCommoditiesPurchase = function(id, qty)
    local left, total = qty, 0
    for _, a in ipairs(of(id)) do if not a[4] and left > 0 then local n = math.min(left, a[2]); total = total + n * a[3]; left = left - n end end
    event('COMMODITY_PRICE_UPDATED', total / qty, total + (PRICE_JUMP or 0))
  end,
  ConfirmCommoditiesPurchase = function(id, qty)
    CONFIRMED[#CONFIRMED + 1] = { id = id, qty = qty }
    local left = qty
    for _, a in ipairs(of(id)) do if not a[4] and left > 0 then local n = math.min(left, a[2]); a[2] = a[2] - n; left = left - n end end
    for k = #AUCTIONS, 1, -1 do if AUCTIONS[k][2] <= 0 then table.remove(AUCTIONS, k) end end
    event('COMMODITY_PURCHASE_SUCCEEDED')
  end,
  CancelCommoditiesPurchase = function() end,
  -- selling
  PostCommodity = function(loc, duration, qty, unit) POSTS[#POSTS + 1] = { kind = 'commodity', id = BAGS[loc.bag][loc.slot][1], duration = duration, qty = qty, unit = unit } end,
  PostItem = function(loc, duration, qty, bid, buyout) POSTS[#POSTS + 1] = { kind = 'item', id = BAGS[loc.bag][loc.slot][1], duration = duration, qty = qty, bid = bid, unit = buyout } end,
  CalculateCommodityDeposit = function() return DEPOSIT end,
  CalculateItemDeposit = function() return DEPOSIT end,
  -- your own auctions: OWNED[i] = { auctionID, itemKey = { itemID }, status, quantity, buyoutAmount }
  QueryOwnedAuctions = function() event('OWNED_AUCTIONS_UPDATED') end,
  GetNumOwnedAuctions = function() return #OWNED end,
  GetOwnedAuctionInfo = function(i) return OWNED[i] end,
  CanCancelAuction = function() return true end,
  CancelAuction = function(id) CANCELLED[#CANCELLED + 1] = id end,
}
function auction(id, units, price, mine) NEXT_ID = NEXT_ID + 1; AUCTIONS[#AUCTIONS + 1] = { id, units, price, mine or false, NEXT_ID }; return NEXT_ID end

-- mail: MAIL[i] = { kind, item name, bid, buyout }
MAIL = {}
function GetInboxNumItems() return #MAIL end
function GetInboxInvoiceInfo(i) local m = MAIL[i]; if m then return m[1], m[2], 'Buyer', m[3], m[4] or m[3], 0, 0 end end
function GetInboxHeaderInfo(i) local m = MAIL[i]; if m then return nil, nil, 'Auction House', 'Auction successful', m[1] == 'seller' and m[3] or 0 end end
function TakeInboxMoney(i) if MAIL[i] then MAIL[i][3] = 0 end end
function AutoLootMailItem(i) if MAIL[i] then MAIL[i][3] = 0 end end
function TakeInboxItem() end

-- the guild's addon channel
SENT = {}
function IsInGuild() return true end
C_ChatInfo = { SendAddonMessage = function(_, text) SENT[#SENT + 1] = text end, RegisterAddonMessagePrefix = function() end }

-- a profession: RECIPES[recipe id] = what GetRecipeSchematic returns
PROF, RECIPES = 'Alchemy', {}
C_TradeSkillUI = {
  GetBaseProfessionInfo = function() return { professionName = PROF } end,
  GetAllRecipeIDs = function() local l = {}; for id in pairs(RECIPES) do l[#l + 1] = id end; table.sort(l); return l end,
  GetRecipeInfo = function(id) return { learned = true, name = RECIPES[id].name } end,
  GetRecipeSchematic = function(id) return RECIPES[id] end,
}

function fire(event, ...) local f = EVENTS[event]; if f then f.scripts.OnEvent(f, event, ...) end end
-- lets the game run for a while: frames tick, and what the server was asked is answered one event a step
function run(seconds)
  for _ = 1, math.floor(seconds / 0.1) do
    CLOCK = CLOCK + 0.1
    if GONE then
      for k = #AUCTIONS, 1, -1 do if AUCTIONS[k] == GONE then table.remove(AUCTIONS, k) end end
      GONE = nil
    end
    local e = table.remove(PENDING, 1)
    if e then fire(unpack(e)) end
    for i = 1, #FRAMES do local f = FRAMES[i].scripts.OnUpdate; if f then f(FRAMES[i], 0.1) end end
  end
end
