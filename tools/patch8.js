// One-off edit script (kept as a record): version 0.4.0, the move to the game's modern functions after /tw probe on
// Forever showed C_AuctionHouse, C_TradeSkillUI and C_Item and none of the Classic ones. Scan.lua, Sell.lua, Mine.lua
// and Craft.lua were rewritten by hand; this edits the rest.   usage: node tools/patch8.js   (from the addon folder)
const fs = require('fs');
const edit = (f, pairs) => {
  let s = fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
  for (const [a, b] of pairs) { if (s.split(a).length !== 2) throw new Error(f + ' miss ' + a.slice(0, 70)); s = s.replace(a, () => b); }
  fs.writeFileSync(f, s);
};
const cut = (f, from, to, put) => {
  let s = fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
  const a = s.indexOf(from), b = to ? s.indexOf(to, a) : s.length;
  if (a < 0 || b < 0) throw new Error(f + ' cut ' + from.slice(0, 50));
  fs.writeFileSync(f, s.slice(0, a) + put + s.slice(b));
};

edit('Tradewise.toc', [["## Version: 0.3.1", "## Version: 0.4.0"]]);
edit('Core.lua', [
  ["TW.version = '0.3.1'", "TW.version = '0.4.0'"],
  ["function TW.info(id)\n  local name, _, quality, _, _, _, _, _, _, icon, sell = GetItemInfo(id)\n  return name, quality, sell, icon\nend",
   "function TW.info(id)\n  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo\n  if not get or not id then return nil end\n  local name, link, quality, _, _, _, _, stack, _, icon, sell = get(id)\n  return name, quality, sell, icon, link, stack\nend\n\nfunction TW.icon(id)\n  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end\n  if GetItemIcon then return GetItemIcon(id) end\n  local _, _, _, icon = TW.info(id)\n  return icon\nend"],
  // an event this game does not know must not stop the addon
  ["  if not handlers[name] then handlers[name] = {}; f:RegisterEvent(name) end\n  table.insert(handlers[name], fn)",
   "  if not handlers[name] then\n    handlers[name] = {}\n    -- the game raises an error for an event it does not know; the addon then simply never hears it\n    if not pcall(f.RegisterEvent, f, name) then TW.unknownEvents[#TW.unknownEvents + 1] = name end\n  end\n  table.insert(handlers[name], fn)"],
  ["local f = CreateFrame('Frame')\nTW.frame = f", "local f = CreateFrame('Frame')\nTW.frame = f\nTW.unknownEvents = {}"],
  ["  local names = { 'QueryAuctionItems', 'GetAuctionItemInfo', 'GetAuctionItemLink', 'GetNumAuctionItems', 'CanSendAuctionQuery', 'PostAuction', 'StartAuction',\n    'PlaceAuctionBid', 'CancelAuction', 'ClickAuctionSellItemButton', 'GetAuctionSellItemInfo', 'GetOwnerAuctionItems', 'SortAuctionItems', 'GetInboxInvoiceInfo',\n    'GetItemInfo', 'GetItemInfoInstant', 'GetTradeSkillInfo', 'GetCraftInfo', 'TooltipDataProcessor', 'AuctionFrame', 'AuctionHouseFrame', 'C_AuctionHouse', 'C_Container', 'C_Item', 'C_TradeSkillUI', 'C_Timer' }",
   "  local names = { 'QueryAuctionItems', 'GetInboxInvoiceInfo', 'GetInboxHeaderInfo', 'GetInboxNumItems', 'TakeInboxMoney', 'TakeInboxItem', 'AutoLootMailItem', 'GetItemInfo', 'GetItemIcon', 'GetMoney',\n    'TooltipDataProcessor', 'AuctionHouseFrame', 'ItemLocation', 'ChatEdit_InsertLink', 'hooksecurefunc', 'SendAddonMessage', 'IsInGuild',\n    'C_AuctionHouse', 'C_Container', 'C_Item', 'C_TradeSkillUI', 'C_Timer', 'C_ChatInfo', 'C_Mail' }"],
  ["  if CanSendAuctionQuery then p.canQuery = { pcall(CanSendAuctionQuery) } end\n",
   "  -- the functions of the tables the addon talks to, by name\n  p.fn = {}\n  for _, t in ipairs({ 'C_TradeSkillUI', 'C_Container', 'C_ChatInfo', 'C_Mail' }) do\n    if type(_G[t]) == 'table' then\n      local l = {}\n      for k, v in pairs(_G[t]) do if type(v) == 'function' then l[#l + 1] = k end end\n      table.sort(l)\n      p.fn[t] = l\n    end\n  end\n  if type(C_Item) == 'table' then p.item = { GetItemInfo = type(C_Item.GetItemInfo), GetItemIconByID = type(C_Item.GetItemIconByID) } end\n  if type(Enum) == 'table' then p.enum = { ItemCommodityStatus = Enum.ItemCommodityStatus, AuctionHouseSortOrder = Enum.AuctionHouseSortOrder, AuctionStatus = Enum.AuctionStatus } end\n  if type(C_AuctionHouse) == 'table' and C_AuctionHouse.SupportsCopperValues then p.copper = { pcall(C_AuctionHouse.SupportsCopperValues) } end\n  p.unknownEvents = TW.unknownEvents\n"],
]);

edit('Prices.lua', [
  ["function P.get(id)", "-- What a browse scan knows of an item: its lowest price and how many are for sale. The market value is then that\n-- lowest price, and the ladder says one unit at it, until a lookup of the item fills in the rest.\nfunction P.storeBrief(realm, id, min, qty, now)\n  local it = realm.items[id]\n  if not it then it = { h = {} }; realm.items[id] = it end\n  it.mkt, it.min, it.qty, it.auc, it.t = min, min, qty, nil, now\n  it.lad = { min, 1 }\n  it.brief, it.from = true, nil\n  P.day(it, now, min, min, qty)\nend\n\nfunction P.get(id)"],
  ["  it.lad = P.ladder(list)\n  it.from = nil\n", "  it.lad = P.ladder(list)\n  it.from, it.brief = nil, nil\n"],
]);

edit('Tips.lua', [
  ["    if it.t == realm.lastScan and it.lad then", "    if it.t and it.t >= realm.lastScan and it.lad then"],
  ["T.KIND = {", "-- The items of the last scan that look like a tip going by their lowest price alone, the largest gap first. A browse\n-- scan knows no more than that price, so these are looked up one by one to learn how many units there are.\nfunction T.candidates(limit)\n  local out, realm = {}, TW.realm()\n  local deal = 1 - TW.db.opt.dealPct / 100\n  for id, it in pairs(realm.items) do\n    if it.brief and it.t and it.t >= realm.lastScan then\n      local _, _, sell = TW.info(id)\n      local gap = 0\n      if sell and sell > it.min then gap = sell - it.min end\n      local normal, days = TW.Prices.average(it, 1, 14)\n      if normal and days >= T.DEAL_DAYS and it.min <= normal * deal and normal - it.min > gap then gap = normal - it.min end\n      if gap > 0 then out[#out + 1] = { id, gap * math.min(it.qty or 1, 20) } end\n    end\n  end\n  table.sort(out, function(a, b) return a[2] > b[2] end)\n  local ids = {}\n  for i = 1, math.min(limit or 40, #out) do ids[i] = out[i][1] end\n  return ids\nend\n\nT.KIND = {"],
]);

edit('Share.lua', [["    if it.t == t and not it.from then", "    if it.t and it.t >= t and not it.from then"]]);

// the tooltip: the game's own way of handing tooltips out first
cut('Tooltip.lua', 'local function hook(tip)', null,
`TW.listen('READY', function()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
      if (tip == GameTooltip or tip == ItemRefTooltip) and data and data.id then add(tip, data.id) end
    end)
    return
  end
  -- older game versions: the tooltip tells through a script
  for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tip and tip.HookScript then
      pcall(tip.HookScript, tip, 'OnTooltipSetItem', function(self)
        local _, link = self:GetItem()
        add(self, TW.itemId(link))
      end)
    end
  end
end)
`);

// the buy list: find and buy with the modern functions
cut('Buy.lua', '-- ===== finding and buying, from the addon\'s own window =====', null,
`-- ===== finding and buying, from the addon's own window =====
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
function Buy.buy(id)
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
`);

// the ledger: purchases through the modern functions
edit('Ledger.lua', [
  ["local function bought(list, index, bid)\n  if type(GetAuctionItemInfo) ~= 'function' then return end\n  local name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemId = GetAuctionItemInfo(list, index)\n  if not buyout or buyout <= 0 or not bid or bid < buyout then return end\n  add('b', itemId or TW.itemId(GetAuctionItemLink and GetAuctionItemLink(list, index)), name, count, buyout)\nend",
   "-- an auction bought out (C_AuctionHouse.PlaceBid with the buyout as the bid), from this addon or the game's window\nlocal function bought(auctionID, bid)\n  local a = C_AuctionHouse\n  local known = TW.Scan.byAuction[auctionID]\n  local info = a.GetAuctionInfoByID and a.GetAuctionInfoByID(auctionID) or nil\n  local id = (info and info.itemKey and info.itemKey.itemID) or (known and known.id)\n  local buyout = (info and info.buyoutAmount) or (known and known.buyout)\n  local qty = (info and info.quantity) or (known and known.qty) or 1\n  if not buyout or buyout <= 0 or not bid or bid < buyout then return end\n  add('b', id, id and TW.info(id) or nil, qty, bid)\nend\n\n-- a commodity purchase: asked for, priced by the game, confirmed, and then it either succeeds or fails\nlocal pending\nlocal function commodityStart(id, qty) pending = { id = id, qty = qty } end\nTW.event('COMMODITY_PRICE_UPDATED', function(_, total) if pending then pending.total = total end end)\nTW.event('COMMODITY_PURCHASE_SUCCEEDED', function()\n  if pending and pending.total then add('b', pending.id, (TW.info(pending.id)), pending.qty, pending.total) end\n  pending = nil\nend)\nTW.event('COMMODITY_PURCHASE_FAILED', function() pending = nil end)"],
  ["    if type(PlaceAuctionBid) == 'function' then hooksecurefunc('PlaceAuctionBid', bought) end\n",
   "    local a = C_AuctionHouse\n    if type(a) == 'table' and a.PlaceBid then hooksecurefunc(a, 'PlaceBid', bought) end\n    if type(a) == 'table' and a.StartCommoditiesPurchase then hooksecurefunc(a, 'StartCommoditiesPurchase', commodityStart) end\n"],
]);
console.log('patch8 done');
