// One-off edit script (kept as a record): the window for version 0.4.0. Selling is by units at a price for one,
// buying a commodity takes a price from the game first, and the game's own window is reached the modern way.
// usage: node tools/patch9.js   (from the addon folder)
const fs = require('fs');
let s = fs.readFileSync('UI.lua', 'utf8').replace(/\r\n/g, '\n');
const rep = (a, b) => { if (s.split(a).length !== 2) throw new Error('miss ' + a.slice(0, 70)); s = s.replace(a, () => b); };
const cut = (from, to, put) => { const a = s.indexOf(from), b = s.indexOf(to, a); if (a < 0 || b < 0) throw new Error('cut ' + from); s = s.slice(0, a) + put + s.slice(b); };

rep("local function icon(id)\n  if GetItemIcon then return GetItemIcon(id) end\n  local _, _, _, ic = TW.info(id)\n  return ic\nend", "local function icon(id) return TW.icon(id) end");
rep(`function U.browse(id)
  if not (TW.ahOpen and BrowseName and AuctionFrameBrowse_Search) then return false end
  if AuctionFrameTab_OnClick and AuctionFrameTab1 then pcall(AuctionFrameTab_OnClick, AuctionFrameTab1) end
  BrowseName:SetText(U.name(id))
  pcall(AuctionFrameBrowse_Search)
  return true
end`,
`function U.browse(id)
  local f = AuctionHouseFrame
  if not (TW.ahOpen and f) then return false end
  local bar = f.SearchBar
  local ok = pcall(function()
    if f.SetDisplayMode and AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy then f:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy) end
    bar.SearchBox:SetText(U.name(id))
    bar:StartSearch()
  end)
  if not ok then TW.print('Type "' .. U.name(id) .. '" in the search box of the auction house.') end
  return true
end`);
rep("        local _, link = GetItemInfo(d.id)\n        if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end", "        local _, _, _, _, link = TW.info(d.id)\n        if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end");

// buy list: the Buy button shows what the step did, and a price from the game is shown when it arrives
rep(`    local ok, units, paid = TW.Buy.buy(b.id)
    if ok then b.status:SetText(string.format('Bought %d for %s. Click Buy again for the next one.', units, TW.money(paid)))
    else b.status:SetText(units) end`,
`    local _, text = TW.Buy.buy(b.id)
    b.status:SetText(text)`);
rep("else b.status:SetText(string.format('%d auction%s at or under your price: %d units for %s. Each click on Buy buys the cheapest.', n, n == 1 and '' or 's', units, TW.money(cost))) end",
    "else b.status:SetText(string.format('%d units at or under your price, %s for all of them. Click Buy.', units, TW.money(cost))) end");
rep("tooltip(buy, 'Buy', 'Buys the cheapest auction at or under your price on the page Find brought up. One auction for every click.')",
    "tooltip(buy, 'Buy', 'Buys what Find found at or under your price. An item sold auction by auction: one auction for every click. A commodity: the first click asks the auction house for the price of all the units, the second confirms.')");
rep("TW.listen('BUYLIST', function() U.refresh() end)",
    "TW.listen('BUYLIST', function() U.refresh() end)\nTW.listen('BUYQUOTE', function(q)\n  if not (U.buy.status and U.tab == 'buy') then return end\n  if q then U.buy.status:SetText(string.format('The auction house asks %s for %d. Click Buy to confirm.', TW.money(q.total), q.units))\n  else U.buy.status:SetText('The auction house could not give a price. Press Find again.') end\nend)");

cut('-- ===== Sell =====', '-- ===== Crafting =====',
`-- ===== Sell =====
local function sellData()
  local out = {}
  for _, e in ipairs(TW.Sell.bags()) do
    local it = TW.Prices.get(e.id)
    local name, q = TW.info(e.id)
    e.name = name or U.name(e.id, it)
    local normal = it and TW.Prices.average(it, 1, 14) or nil
    e.cells = { e.name, tostring(e.count), it and TW.money(it.min) or '-', normal and TW.money(normal) or '-', it and TW.money(it.min * e.count) or '-' }
    local r, g, b = qualityColor(q or (it and it.q))
    e.color = { 1, r, g, b }
    e.sort = it and it.min * e.count or -1
    out[#out + 1] = e
  end
  table.sort(out, function(a, b) if a.sort ~= b.sort then return a.sort > b.sort end; return a.name < b.name end)
  return out
end

local function sellTotal()
  local s = U.sell
  local unit, qty = TW.parseMoney(s.price:GetText()), tonumber(s.qty:GetText())
  if not (s.id and unit and unit > 0 and qty and qty > 0) then s.total:SetText(''); return nil end
  local text = string.format('%d for %s in all', qty, TW.money(unit * qty))
  local dep = TW.Sell.deposit(s.id, qty, TW.db.opt.duration)
  if dep and dep > 0 then text = text .. ', deposit ' .. TW.money(dep) end
  s.total:SetText(text)
  return unit, qty
end

local function sellPrice(live)
  local s = U.sell
  s.live = live
  local price, why = TW.Sell.price(s.id, live)
  if price then s.price:SetText(TW.moneyText(price)) end
  local head
  if live then
    if live.units == 0 then head = 'Nobody sells it right now.'
    else head = string.format('Right now: %d for sale, lowest %s%s.', live.units, TW.money(live.min), live.mine and (', yours ' .. TW.money(live.mine)) or '') end
  else head = TW.ahOpen and 'Checking the price right now ...' or 'Price from the last scan. Open the auction house to check it and post.' end
  s.info:SetText(head .. (why and ('  Suggested: ' .. why .. '.') or ''))
  sellTotal()
end

local function selectSell(d)
  local s = U.sell
  s.id, s.live = d and d.id or nil, nil
  U.sellList.selected = s.id
  U.sellList.draw()
  if not d then s.name:SetText('Click an item in the list to sell it.'); s.info:SetText(''); s.total:SetText(''); return end
  s.name:SetText(d.name)
  s.qty:SetText(tostring(d.count))
  sellPrice(nil)
  if TW.ahOpen then
    local id = d.id
    if TW.Scan.isLookup() then TW.Scan.stop() end
    TW.Scan.lookup(id, d.name, function(res, why)
      if U.sell.id ~= id then return end
      if res then sellPrice(res) else U.sell.info:SetText('The price could not be checked: ' .. tostring(why)) end
    end)
  end
end

local function buildSell(page)
  U.sellList = newList(page, {
    { 'Item', 250, icon = true }, { 'In bags', 60, right = true }, { 'Lowest', 90, right = true }, { 'Normal', 90, right = true }, { 'Worth', 100, right = true },
  }, { rows = 12, top = 6, onClick = function(d) selectSell(d) end, hint = 'Click: choose it. The price is then checked on the auction house.' })
  local s = U.sell
  s.name = label(page, 'GameFontNormal', 'Click an item in the list to sell it.')
  s.name:SetPoint('BOTTOMLEFT', page, 'BOTTOMLEFT', 4, 92)
  s.info = label(page)
  s.info:SetPoint('BOTTOMLEFT', page, 'BOTTOMLEFT', 4, 74)
  s.info:SetPoint('RIGHT', page, 'RIGHT', -4, 0)
  local l1 = label(page, nil, 'Price for one')
  l1:SetPoint('BOTTOMLEFT', page, 'BOTTOMLEFT', 4, 46)
  s.price = input(page, 110)
  s.price:SetPoint('LEFT', l1, 'RIGHT', 12, 0)
  tooltip(s.price, 'Price for one', 'Write it as 1g 50s, 80s or 25c. A bare number is gold.')
  local l2 = label(page, nil, 'How many')
  l2:SetPoint('LEFT', s.price, 'RIGHT', 16, 0)
  s.qty = input(page, 50)
  s.qty:SetPoint('LEFT', l2, 'RIGHT', 12, 0)
  for _, e in ipairs({ s.price, s.qty }) do e:SetScript('OnTextChanged', function() sellTotal() end) end
  s.dur = button(page, '', 90, function(self)
    TW.db.opt.duration = TW.db.opt.duration % 3 + 1
    self:SetText(TW.Sell.DURATION[TW.db.opt.duration])
    sellTotal()
  end)
  s.dur:SetPoint('LEFT', s.qty, 'RIGHT', 16, 0)
  tooltip(s.dur, 'How long the auction runs', 'Short, medium or long: the three lengths the auction house offers. Click to change.')
  s.total = label(page)
  s.total:SetPoint('BOTTOMLEFT', page, 'BOTTOMLEFT', 4, 24)
  s.post = button(page, 'Post', 90, function()
    local unit, qty = sellTotal()
    if not unit then TW.print('Choose an item and give a price and how many.'); return end
    local ok, why = TW.Sell.post(s.id, qty, unit, TW.db.opt.duration)
    if ok then TW.print(string.format('Posted %d %s at %s each.', qty, s.name:GetText() or '', TW.money(unit)))
    else TW.print(why) end
  end)
  s.post:SetPoint('BOTTOMRIGHT', page, 'BOTTOMRIGHT', -4, 0)
  s.check = button(page, 'Check price', 100, function()
    if s.id then for _, d in ipairs(U.sellList.data) do if d.id == s.id then selectSell(d) end end end
  end)
  s.check:SetPoint('RIGHT', s.post, 'LEFT', -6, 0)
end

`);
rep("number(page, X, y, 'copper under the lowest when selling', nil,", "number(page, X, y, 'copper under the lowest when selling', 'Where the auction house does not take copper, the step is one silver.',");
rep("local host = AuctionFrame or AuctionHouseFrame", "local host = AuctionHouseFrame or AuctionFrame");
fs.writeFileSync('UI.lua', s);
console.log('patch9 done');
