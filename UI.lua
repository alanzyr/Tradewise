-- Tradewise: the window. Tabs: Prices, Tips, Buy list, Sell, Auctions, Crafting, Ledger, Settings. A tab whose feature is
-- turned off is not shown.
local _, TW = ...
local U = { tab = 'prices', pages = {}, tabs = {}, sortKey = 'name', sortUp = true, search = '', sell = {}, buy = {} }
TW.ui = U

local WIDTH, HEIGHT, ROW_H = 740, 500, 20
local TABS = { { 'prices', 'Prices' }, { 'tips', 'Tips', 'tips' }, { 'buy', 'Buy list', 'buylist' }, { 'sell', 'Sell', 'sell' }, { 'mine', 'Auctions', 'sell' },
  { 'craft', 'Crafting', 'crafting' }, { 'ledger', 'Ledger', 'ledger' }, { 'settings', 'Settings' } }

local function qualityColor(q)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
  if c then return c.r, c.g, c.b end
  return 1, 1, 1
end

local function icon(id) return TW.icon(id) end

function U.name(id, it)
  if it and it.n then return it.n end
  local name, q = TW.info(id)
  if name and it then it.n, it.q = name, q end
  return name or ('Item ' .. id)
end

-- shows the item in the game's own browse tab, where it can be bought
function U.browse(id)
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
end

local function tooltip(owner, title, text)
  owner:SetScript('OnEnter', function(self)
    GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
    GameTooltip:SetText(title, 1, 0.82, 0)
    if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  owner:SetScript('OnLeave', function() GameTooltip:Hide() end)
end

local function label(parent, font, text)
  local fs = parent:CreateFontString(nil, 'OVERLAY', font or 'GameFontHighlightSmall')
  fs:SetJustifyH('LEFT')
  if text then fs:SetText(text) end
  return fs
end

local function button(parent, text, w, onClick)
  local b = CreateFrame('Button', nil, parent, 'UIPanelButtonTemplate')
  b:SetSize(w, 22)
  b:SetText(text)
  b:SetScript('OnClick', TW.safe(onClick))
  return b
end

local function input(parent, w, onEnter)
  local e = CreateFrame('EditBox', nil, parent, 'InputBoxTemplate')
  e:SetSize(w, 20)
  e:SetAutoFocus(false)
  e:SetScript('OnEnterPressed', function(self) self:ClearFocus(); if onEnter then onEnter(self) end end)
  e:SetScript('OnEscapePressed', function(self) self:ClearFocus() end)
  return e
end

-- ===== a list: a header row and rows, scrolled with the mouse wheel =====
-- cols: { { title, width, sort key, right = true, icon = true } }.  data rows: { id =, cells = { ... }, note =, color = }
-- opt: rows (how many), top (space above), bottom (space under), onSort(key), onClick(row, button), hint (tooltip line)
local function newList(parent, cols, opt)
  opt = opt or {}
  local ROWS = opt.rows or 17
  local L = { rows = {}, data = {}, offset = 0, cols = cols }
  local box = CreateFrame('Frame', nil, parent)
  box:SetPoint('TOPLEFT', parent, 'TOPLEFT', 0, -(opt.top or 30))
  box:SetPoint('RIGHT', parent, 'RIGHT', 0, 0)
  box:SetHeight(20 + ROWS * ROW_H)
  L.box = box
  local x = 4
  for _, c in ipairs(cols) do
    local h = CreateFrame('Button', nil, box)
    h:SetSize(c[2], 18)
    h:SetPoint('TOPLEFT', box, 'TOPLEFT', x, 0)
    local fs = h:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall')
    fs:SetAllPoints(h)
    fs:SetJustifyH(c.right and 'RIGHT' or 'LEFT')
    fs:SetText(c[1])
    if c[3] and opt.onSort then h:SetScript('OnClick', function() opt.onSort(c[3]) end) end
    c.x = x
    x = x + c[2] + 6
  end
  for r = 1, ROWS do
    local row = CreateFrame('Button', nil, box)
    row:SetHeight(ROW_H)
    row:SetPoint('TOPLEFT', box, 'TOPLEFT', 0, -20 - (r - 1) * ROW_H)
    row:SetPoint('RIGHT', box, 'RIGHT', 0, 0)
    if row.RegisterForClicks then row:RegisterForClicks('LeftButtonUp', 'RightButtonUp') end
    local hl = row:CreateTexture(nil, 'HIGHLIGHT')
    hl:SetAllPoints(row)
    hl:SetColorTexture(1, 1, 1, 0.10)
    row.mark = row:CreateTexture(nil, 'BACKGROUND')
    row.mark:SetAllPoints(row)
    row.mark:SetColorTexture(1, 0.82, 0, 0.16)
    row.mark:Hide()
    row.icon = row:CreateTexture(nil, 'ARTWORK')
    row.icon:SetSize(ROW_H - 4, ROW_H - 4)
    row.cells = {}
    for i, c in ipairs(cols) do
      local fs = row:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
      fs:SetPoint('LEFT', row, 'LEFT', c.x + (c.icon and ROW_H or 0), 0)
      fs:SetWidth(c[2] - (c.icon and ROW_H or 0))
      fs:SetHeight(ROW_H)
      fs:SetJustifyH(c.right and 'RIGHT' or 'LEFT')
      if fs.SetWordWrap then fs:SetWordWrap(false) end
      row.cells[i] = fs
      if c.icon then row.icon:SetPoint('LEFT', row, 'LEFT', c.x, 0) end
    end
    row:SetScript('OnEnter', function(self)
      local d = self.d
      if not d or not (d.id or d.note) then return end
      GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
      if not d.id then                                   -- a row that is no item: an enchant
        GameTooltip:SetText(d.name or '', 1, 1, 1)
        GameTooltip:AddLine(d.note, 1, 0.82, 0, true)
        GameTooltip:Show()
        return
      end
      if not pcall(GameTooltip.SetHyperlink, GameTooltip, 'item:' .. d.id) then GameTooltip:SetText(U.name(d.id), 1, 1, 1) end
      if d.note then GameTooltip:AddLine(' '); GameTooltip:AddLine(d.note, 1, 0.82, 0, true) end
      local hint = type(opt.hint) == 'function' and opt.hint(d) or opt.hint
      GameTooltip:AddLine((hint and (hint .. ' ') or '') .. 'Shift-click: link in chat.', 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    row:SetScript('OnLeave', function() GameTooltip:Hide() end)
    row:SetScript('OnClick', TW.safe(function(self, btn)
      local d = self.d
      if not d or not d.id then return end
      if IsShiftKeyDown and IsShiftKeyDown() then
        local _, _, _, _, link = TW.info(d.id)
        if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
      elseif opt.onClick then opt.onClick(d, btn)
      else U.browse(d.id) end
    end))
    L.rows[r] = row
  end
  L.foot = label(parent, 'GameFontDisableSmall')
  L.foot:SetPoint('TOPLEFT', box, 'BOTTOMLEFT', 4, -2)
  L.foot:SetPoint('RIGHT', parent, 'RIGHT', -4, 0)
  function L.draw()
    local n = #L.data
    if L.offset > n - ROWS then L.offset = n - ROWS end
    if L.offset < 0 then L.offset = 0 end
    for r = 1, ROWS do
      local row, d = L.rows[r], L.data[L.offset + r]
      row.d = d
      if d then
        for i = 1, #cols do row.cells[i]:SetText(d.cells[i] or ''); row.cells[i]:SetTextColor(1, 1, 1) end
        if d.color then row.cells[d.color[1]]:SetTextColor(d.color[2], d.color[3], d.color[4]) end
        local ic = d.id and icon(d.id)
        if ic then row.icon:SetTexture(ic); row.icon:Show() else row.icon:Hide() end
        if L.selected and d.id == L.selected then row.mark:Show() else row.mark:Hide() end
        row:Show()
      else row:Hide() end
    end
    local shown = n == 0 and '' or string.format('%d-%d of %d.  Mouse wheel scrolls, with Shift a page.', L.offset + 1, math.min(n, L.offset + ROWS), n)
    L.foot:SetText((L.empty and n == 0) and L.empty or (shown .. (L.extra and ('  ' .. L.extra) or '')))
  end
  function L.set(data, empty, extra) L.data, L.empty, L.extra = data, empty, extra; L.draw() end
  box:EnableMouseWheel(true)
  box:SetScript('OnMouseWheel', function(_, delta)
    L.offset = L.offset - delta * ((IsShiftKeyDown and IsShiftKeyDown()) and ROWS or 3)
    L.draw()
  end)
  return L
end

-- ===== Prices =====
local function pricesData()
  local realm, out, q = TW.realm(), {}, U.search:lower()
  for id, it in pairs(realm.items) do
    local name = U.name(id, it)
    if q == '' or name:lower():find(q, 1, true) then
      local normal = TW.on('history') and TW.Prices.average(it, 1, 14) or nil
      out[#out + 1] = { id = id, name = name, min = it.min, mkt = it.mkt, normal = normal or 0, qty = it.qty, t = it.t,
        vs = normal and (it.min / normal - 1) * 100 or 0 }
    end
  end
  local key, up = U.sortKey, U.sortUp
  table.sort(out, function(a, b)
    local x, y = a[key], b[key]
    if x == y then return a.name < b.name end
    if up then return x < y else return x > y end
  end)
  for i = 1, #out do
    local d = out[i]
    local r, g, b = qualityColor(realm.items[d.id].q)
    d.cells = { (TW.on('buylist') and TW.Buy.has(d.id) and '|cffffd100+|r ' or '') .. d.name, TW.money(d.min), TW.money(d.mkt), d.normal > 0 and TW.money(d.normal) or '-',
      d.normal > 0 and string.format('%+d %%', math.floor(d.vs + 0.5)) or '-', tostring(d.qty), TW.ago(d.t) }
    d.color = { 1, r, g, b }
  end
  return out
end

local function buildPrices(page)
  local edit = input(page, 220)
  edit:SetPoint('TOPLEFT', page, 'TOPLEFT', 60, -4)
  local lab = label(page, 'GameFontNormalSmall', 'Search')
  lab:SetPoint('RIGHT', edit, 'LEFT', -10, 0)
  edit:SetScript('OnTextChanged', function(self) U.search = self:GetText() or ''; U.list.offset = 0; U.refresh() end)
  edit:SetScript('OnEscapePressed', function(self) self:SetText(''); self:ClearFocus() end)
  U.list = newList(page, {
    { 'Item', 220, 'name', icon = true }, { 'Lowest', 80, 'min', right = true }, { 'Market', 80, 'mkt', right = true },
    { 'Normal', 80, 'normal', right = true }, { 'vs normal', 60, 'vs', right = true }, { 'For sale', 55, 'qty', right = true }, { 'Seen', 75, 't', right = true },
  }, {
    onSort = function(key)
      if U.sortKey == key then U.sortUp = not U.sortUp else U.sortKey, U.sortUp = key, true end
      U.refresh()
    end,
    onClick = function(d, btn)
      if btn == 'RightButton' and TW.on('buylist') then
        if TW.Buy.has(d.id) then TW.Buy.set(d.id, nil); TW.print(d.name .. ' is off the buy list.')
        else local max = TW.Buy.suggest(d.id); TW.Buy.set(d.id, max); TW.print(d.name .. ' is on the buy list at up to ' .. TW.money(max) .. ' each. Change it under Buy list.') end
      else U.browse(d.id) end
    end,
    hint = function() return (TW.ahOpen and 'Click: show it on the auction house. ' or '') .. (TW.on('buylist') and 'Right-click: on or off the buy list.' or '') end,
  })
end

-- ===== Tips =====
local function tipsData()
  local tips, waiting = TW.Tips.build()
  for i = 1, #tips do
    local t = tips[i]
    local trend = t.kind == 'rising' or t.kind == 'falling'
    t.cells = { TW.Tips.KIND[t.kind], U.name(t.id, TW.Prices.get(t.id)), trend and '-' or tostring(t.units), trend and '-' or TW.money(t.cost),
      trend and '-' or TW.money(t.profit), t.text }
    local sure = TW.Tips.SURE[t.sure]
    if t.kind == 'vendor' then t.note = string.format('Buy %d for %s and sell them to a vendor: %s profit. Certain.', t.units, TW.money(t.cost), TW.money(t.profit))
    elseif t.kind == 'deal' then t.note = string.format('Buy %d for %s. %s. Sold at the normal price that is %s after the 5 %% cut (%s). Deposits not counted.', t.units, TW.money(t.cost), t.text, TW.money(t.profit), sure)
    else t.note = t.text .. '. A pointer, not a promise.' end
  end
  return tips, waiting
end

local function buildTips(page)
  U.tipHead = label(page)
  U.tipHead:SetPoint('TOPLEFT', page, 'TOPLEFT', 4, -6)
  U.tipHead:SetPoint('RIGHT', page, 'RIGHT', -4, 0)
  U.tipList = newList(page, {
    { 'Kind', 55 }, { 'Item', 190, icon = true }, { 'Units', 40, right = true }, { 'Cost', 80, right = true }, { 'Profit', 80, right = true }, { 'Why', 240 },
  }, { hint = function() return TW.ahOpen and 'Click: show it on the auction house.' or nil end })
end

-- ===== Buy list =====
local function buyData()
  local rows = TW.Buy.rows()
  for _, r in ipairs(rows) do
    local it = TW.Prices.get(r.id)
    r.name = U.name(r.id, it)
    r.cells = { r.name, TW.money(r.max), r.min and TW.money(r.min) or '-', r.units > 0 and tostring(r.units) or '-', r.units > 0 and TW.money(r.cost) or '-', it and TW.ago(r.t) or 'never seen' }
    if r.units > 0 then r.color = { 4, 0.25, 1, 0.25 } end
    r.note = r.units > 0 and string.format('%d for sale at or under your price, %s for all of them (when last scanned).', r.units, TW.money(r.cost)) or 'Nothing at or under your price when last scanned.'
  end
  return rows
end

local function selectBuy(d)
  U.buy.id = d and d.id or nil
  U.buyList.selected = U.buy.id
  if d then U.buy.name:SetText(d.name); U.buy.max:SetText(TW.moneyText(d.max)) else U.buy.name:SetText('Click an item in the list to change its price.'); U.buy.max:SetText('') end
  U.buyList.draw()
end

local function buildBuy(page)
  U.buyHead = label(page, nil)
  U.buyHead:SetPoint('TOPLEFT', page, 'TOPLEFT', 4, -6)
  U.buyHead:SetPoint('RIGHT', page, 'RIGHT', -4, 0)
  U.buyList = newList(page, {
    { 'Item', 230, icon = true }, { 'Your max', 85, right = true }, { 'Lowest', 85, right = true }, { 'Under max', 65, right = true }, { 'Cost', 90, right = true }, { 'Seen', 80, right = true },
  }, { rows = 14, onClick = function(d) selectBuy(d) end, hint = 'Click: choose it, to change the price or show it on the auction house.' })
  local b = U.buy
  b.name = label(page, 'GameFontNormal')
  b.name:SetPoint('BOTTOMLEFT', page, 'BOTTOMLEFT', 4, 38)
  local l = label(page, nil, 'Most you pay for one')
  l:SetPoint('BOTTOMLEFT', page, 'BOTTOMLEFT', 4, 12)
  local function save()
    local v = TW.parseMoney(b.max:GetText())
    if b.id and v and v > 0 then TW.Buy.set(b.id, v) end
  end
  b.max = input(page, 110, save)
  b.max:SetPoint('LEFT', l, 'RIGHT', 12, 0)
  tooltip(b.max, 'Most you pay for one', 'Write it as 1g 50s, 80s or 25c. A bare number is gold. Press Enter to save.')
  local s = button(page, 'Save', 55, save)
  s:SetPoint('LEFT', b.max, 'RIGHT', 8, 0)
  local rm = button(page, 'Remove', 70, function() if b.id then TW.Buy.set(b.id, nil); selectBuy(nil) end end)
  rm:SetPoint('LEFT', s, 'RIGHT', 6, 0)
  b.status = label(page)
  b.status:SetPoint('BOTTOMLEFT', page, 'BOTTOMLEFT', 4, 58)
  b.status:SetPoint('RIGHT', page, 'RIGHT', -4, 0)
  local find = button(page, 'Find', 60, function()
    if not b.id then return end
    local id = b.id
    b.status:SetText('Looking on the auction house ...')
    TW.Buy.find(id, function(n, units, cost)
      if b.id ~= id then return end
      if not n then b.status:SetText(tostring(units))
      elseif n == 0 then b.status:SetText('Nothing at or under your price right now.')
      else b.status:SetText(string.format('%d units at or under your price, %s for all of them. Click Buy.', units, TW.money(cost))) end
    end)
  end)
  find:SetPoint('LEFT', rm, 'RIGHT', 16, 0)
  tooltip(find, 'Find', 'Looks the item up on the auction house and shows what is at or under your price.')
  local buy = button(page, 'Buy', 60, function()
    if not b.id then return end
    local _, text = TW.Buy.buy(b.id)
    b.status:SetText(text)
  end)
  buy:SetPoint('LEFT', find, 'RIGHT', 6, 0)
  tooltip(buy, 'Buy', 'Buys what Find found at or under your price. An item sold auction by auction: one auction for every click. A commodity: the first click asks the auction house for the price of all the units, the second confirms.')
  local show = button(page, 'Browse', 70, function() if b.id and not U.browse(b.id) then TW.print('Open the auction house first.') end end)
  show:SetPoint('LEFT', buy, 'RIGHT', 6, 0)
  tooltip(show, 'Browse', 'Shows the item in the game\'s own browse tab.')
end

-- ===== your own auctions =====
local function mineData()
  local rows = TW.Mine.rows()
  for _, r in ipairs(rows) do
    local status
    if r.undercut then status = (r.checked and '|cffff7070Undercut|r by ' or '|cffffd100Maybe undercut|r by ') .. TW.money(r.unit - r.other)
    elseif r.checked then status = '|cff40ff40Lowest|r'
    else status = 'not checked' end
    r.cells = { r.name, tostring(r.count), TW.money(r.unit), r.other and TW.money(r.other) or '-', status }
    local cr, cg, cb = qualityColor(r.q)
    r.color = { 1, cr, cg, cb }
    r.note = r.checked and 'Checked on the auction house just now.' or 'Compared with the last scan. Press Check prices to be sure.'
  end
  return rows
end

local function buildMine(page)
  U.mineHead = label(page)
  U.mineHead:SetPoint('TOPLEFT', page, 'TOPLEFT', 4, -6)
  U.mineHead:SetPoint('RIGHT', page, 'RIGHT', -4, 0)
  U.mineList = newList(page, {
    { 'Item', 240, icon = true }, { 'Units', 50, right = true }, { 'Your price', 100, right = true }, { 'Lowest other', 100, right = true }, { 'Status', 180 },
  }, { rows = 15, hint = function() return TW.ahOpen and 'Click: show it on the auction house.' or nil end })
  local cancel = button(page, 'Cancel next undercut', 170, function()
    local ok, what = TW.Mine.cancelNext()
    U.mineHead:SetText(ok and ('Cancelled ' .. what .. '. It comes back by mail; post it again from the Sell tab.') or what)
  end)
  cancel:SetPoint('BOTTOMRIGHT', page, 'BOTTOMRIGHT', -4, 0)
  tooltip(cancel, 'Cancel next undercut', 'Cancels one auction that was checked and found undercut. One auction for every click. Cancelling loses its deposit.')
  local chk = button(page, 'Check prices', 110, function()
    U.mineHead:SetText('Checking ...')
    TW.Mine.check(function(i, n) U.mineHead:SetText('Checking ' .. i .. ' of ' .. n .. ' ...') end,
      function(why) U.mineChecked = not why; if U.tab == 'mine' then U.refresh() end; if why then U.mineHead:SetText(why) end end)
  end)
  chk:SetPoint('RIGHT', cancel, 'LEFT', -6, 0)
end

-- ===== Sell =====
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
  TW.log('sell tab: chose', d.id, d.name, 'carried', d.count, 'ah open', TW.ahOpen)
  s.name:SetText(d.name)
  s.qty:SetText(tostring(d.count))
  sellPrice(nil)
  if TW.ahOpen then
    local id = d.id
    if TW.Scan.isLookup() then TW.Scan.stop() end
    TW.Scan.lookup(id, d.name, function(res, why)
      if U.sell.id ~= id then return end
      if res then sellPrice(res) else U.sell.info:SetText('The price could not be checked: ' .. tostring(why)) end
    end, TW.Sell.key(id))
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
  for _, e in ipairs({ s.price, s.qty }) do e:SetScript('OnTextChanged', TW.safe(function() sellTotal() end)) end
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
    if not unit then TW.log('post button: boxes not complete', s.id, s.price:GetText(), s.qty:GetText()); TW.print('Choose an item and give a price and how many.'); return end
    local ok, why = TW.Sell.post(s.id, qty, unit, TW.db.opt.duration, s.live and s.live.commodity)
    if ok then TW.print(string.format('Posted %d %s at %s each.', qty, s.name:GetText() or '', TW.money(unit)))
    else TW.print(why) end
  end)
  s.post:SetPoint('BOTTOMRIGHT', page, 'BOTTOMRIGHT', -4, 0)
  s.check = button(page, 'Check price', 100, function()
    if s.id then for _, d in ipairs(U.sellList.data) do if d.id == s.id then selectSell(d) end end end
  end)
  s.check:SetPoint('RIGHT', s.post, 'LEFT', -6, 0)
end

-- ===== Crafting =====
local function craftData()
  local rows = TW.Craft.rows()
  for _, r in ipairs(rows) do
    r.cells = { r.name, r.prof, #r.missing > 0 and (TW.money(r.cost) .. ' + ?') or TW.money(r.cost), r.noItem and 'no item' or r.value and TW.money(r.value) or '-', r.noItem and '-' or r.profit and TW.money(r.profit) or '?' }
    if r.profit then r.color = r.profit > 0 and { 5, 0.25, 1, 0.25 } or { 5, 1, 0.4, 0.4 } end
    local parts = {}
    for i = 1, #r.r, 2 do
      local it = TW.Prices.get(r.r[i])
      parts[#parts + 1] = r.r[i + 1] .. ' x ' .. U.name(r.r[i], it) .. ' ' .. (it and TW.money(it.min * r.r[i + 1]) or '(no price: not on the auction house, perhaps sold by a vendor)')
    end
    r.note = 'Materials: ' .. table.concat(parts, ', ') .. '.'
      .. (r.noItem and ' This enchant goes straight on gear, so there is no item to sell and no profit to work out: the cost is what to charge at least.'
        or ((r.value and '' or ' The result was not for sale when last scanned.') .. ' Profit is after the 5 % cut.'))
  end
  return rows
end

local function buildCraft(page)
  U.craftHead = label(page)
  U.craftHead:SetPoint('TOPLEFT', page, 'TOPLEFT', 4, -6)
  U.craftHead:SetPoint('RIGHT', page, 'RIGHT', -4, 0)
  U.craftList = newList(page, {
    { 'Makes', 240, icon = true }, { 'Profession', 110 }, { 'Materials', 110, right = true }, { 'Sells for', 100, right = true }, { 'Profit', 100, right = true },
  }, { hint = function() return TW.ahOpen and 'Click: show it on the auction house.' or nil end })
end

-- ===== Ledger =====
local function buildLedger(page)
  U.ledgerHead = label(page, 'GameFontHighlight')
  U.ledgerHead:SetPoint('TOPLEFT', page, 'TOPLEFT', 4, -4)
  U.ledgerHead:SetPoint('RIGHT', page, 'RIGHT', -4, 0)
  if U.ledgerHead.SetSpacing then U.ledgerHead:SetSpacing(4) end
  U.ledgerList = newList(page, { { 'When', 100 }, { '', 60 }, { 'Item', 280, icon = true }, { 'Count', 50, right = true }, { 'Gold', 110, right = true } },
    { rows = 14, top = 96 })
end

local function ledgerRefresh()
  local lines = {}
  for _, p in ipairs({ { 1, 'Today' }, { 7, '7 days' }, { 30, '30 days' } }) do
    local s = TW.Ledger.sum(p[1])
    lines[#lines + 1] = string.format('%s:  sold %d for %s,  bought %d for %s,%s  net %s', p[2], s.soldN, TW.money(s.sold), s.boughtN, TW.money(s.bought), s.fees > 0 and ('  fees ' .. TW.money(s.fees) .. ',') or '', TW.money(s.net))
  end
  local now, week = TW.Ledger.gold(7)
  if now then lines[#lines + 1] = 'Your gold: ' .. TW.money(now) .. (week and ('  (' .. (now >= week and '+' or '') .. TW.money(now - week) .. ' in 7 days)') or '') end
  U.ledgerHead:SetText(table.concat(lines, '\n'))
  local rows = {}
  for _, e in ipairs(TW.Ledger.recent(300)) do
    rows[#rows + 1] = { id = e.id, cells = { TW.ago(e.t), e.k == 's' and '|cff40ff40Sold|r' or e.k == 'f' and '|cffaaaaaaDeposit|r' or '|cffffd100Bought|r', e.n or (e.id and U.name(e.id)) or '?', tostring(e.c or 1), TW.money(e.a) } }
  end
  U.ledgerList.set(rows, 'Nothing recorded yet. Sales are recorded when you take the gold out of the mailbox, purchases when you buy.')
end

-- ===== Settings =====
local function check(page, x, y, text, tipText, get, set)
  local c = CreateFrame('CheckButton', nil, page, 'UICheckButtonTemplate')
  c:SetSize(24, 24)
  c:SetPoint('TOPLEFT', page, 'TOPLEFT', x, y)
  local fs = label(page, 'GameFontHighlight', text)
  fs:SetPoint('LEFT', c, 'RIGHT', 4, 0)
  c:SetScript('OnClick', function(self) set(self:GetChecked() and true or false) end)
  tooltip(c, text, tipText)
  c.sync = function() c:SetChecked(get()) end
  U.controls[#U.controls + 1] = c
end

local function number(page, x, y, text, tipText, get, set)
  local e = input(page, 50)
  e:SetPoint('TOPLEFT', page, 'TOPLEFT', x + 8, y)
  if e.SetNumeric then e:SetNumeric(true) end
  local fs = label(page, 'GameFontHighlight', text)
  fs:SetPoint('LEFT', e, 'RIGHT', 8, 0)
  e:SetScript('OnTextChanged', function(self, byUser) if byUser then local v = tonumber(self:GetText()); if v then set(v) end end end)
  e:SetScript('OnEscapePressed', function(self) self:SetText(tostring(get())); self:ClearFocus() end)
  tooltip(e, text, tipText)
  e.sync = function() e:SetText(tostring(get())) end
  U.controls[#U.controls + 1] = e
end

local function buildSettings(page)
  U.controls = {}
  local h = label(page, 'GameFontNormal', 'Features')
  h:SetPoint('TOPLEFT', page, 'TOPLEFT', 8, -6)
  local y = -24
  for _, m in ipairs(TW.MODULES) do
    check(page, 8, y, m.label, m.tip, function() return TW.on(m.key) end, function(v) TW.setModule(m.key, v) end)
    y = y - 26
  end
  local X = 330
  local h2 = label(page, 'GameFontNormal', 'Options')
  h2:SetPoint('TOPLEFT', page, 'TOPLEFT', X, -6)
  local opt = TW.db.opt
  y = -24
  check(page, X, y, 'Fast scan when the game allows it', 'Every auction in one go, about every 15 minutes. Otherwise the price list is read, which takes several minutes. Given up after two tries without an answer; ticking this again tries anew.',
    function() return opt.fastScan end, function(v) opt.fastScan = v; if v then TW.db.allSilent = 0 end end)
  y = y - 26
  check(page, X, y, 'Show how old a price is in the tooltip', nil, function() return opt.tipAge end, function(v) opt.tipAge = v end)
  y = y - 34
  number(page, X, y, '% under normal makes a deal', 'A tip of the kind Deal is at least this far under the normal price: the average market value of the last 14 days.',
    function() return opt.dealPct end, function(v) opt.dealPct = math.max(5, math.min(90, v)) end)
  y = y - 28
  number(page, X, y, 'gold: smallest profit worth a tip', nil, function() return math.floor(opt.minProfit / 10000) end, function(v) opt.minProfit = math.max(0, v) * 10000 end)
  y = y - 28
  number(page, X, y, 'days of price history kept', nil, function() return opt.keepDays end, function(v) opt.keepDays = math.max(7, math.min(120, v)) end)
  y = y - 28
  number(page, X, y, 'copper under the lowest when selling', 'Where the auction house does not take copper, the step is one silver.', function() return opt.undercut end, function(v) opt.undercut = math.max(0, v) end)
  y = y - 28
  number(page, X, y, '% of normal: never sell under this', 'When the lowest price on the auction house is far under the normal price, the suggested price stops here instead of following it down.',
    function() return opt.floorPct end, function(v) opt.floorPct = math.max(0, math.min(100, v)) end)
  y = y - 28
  number(page, X, y, '% of the buyout as starting bid', nil, function() return opt.bidPct end, function(v) opt.bidPct = math.max(1, math.min(100, v)) end)
  local wipe
  wipe = button(page, 'Forget all prices of this realm', 230, function(self)
    if self.armed then TW.Prices.wipe(); self.armed = false; self:SetText('Forget all prices of this realm'); TW.print('All prices of this realm are forgotten.')
    else self.armed = true; self:SetText('Click again to forget them') end
  end)
  wipe:SetPoint('BOTTOMLEFT', page, 'BOTTOMLEFT', 8, 26)
  wipe:SetScript('OnLeave', function(self) self.armed = false; self:SetText('Forget all prices of this realm') end)
  local note = label(page, 'GameFontDisableSmall', 'Tradewise ' .. TW.version .. '.  /tw help lists the commands.')
  note:SetPoint('BOTTOMLEFT', page, 'BOTTOMLEFT', 8, 6)
end

-- ===== the window =====
local function tabOn(t) return not t[3] or TW.on(t[3]) end

local function layoutTabs()
  if not U.win then return end
  local x = 16
  for _, t in ipairs(TABS) do
    local b = U.tabs[t[1]]
    if tabOn(t) then b:ClearAllPoints(); b:SetPoint('TOPLEFT', U.win, 'TOPLEFT', x, -40); b:Show(); x = x + 86
    else b:Hide(); if U.tab == t[1] then U.tab = 'prices' end end
  end
end

function U.refresh()
  if not U.win or not U.win:IsShown() then return end
  local realm = TW.realm()
  U.status:SetText(string.format('%d items known.  Last scan: %s.', TW.Prices.count(), TW.ago(realm.lastScan)))
  local noScan = realm.lastScan == 0 and 'No prices yet. Open the auction house and press Scan.' or nil
  if U.tab == 'prices' then
    U.list.set(pricesData(), noScan or 'Nothing matches the search.')
  elseif U.tab == 'tips' then
    local tips, waiting = tipsData()
    local days = TW.Prices.realmDays()
    local head = string.format('Price history: %d day%s.', days, days == 1 and '' or 's')
    if not TW.on('history') then head = 'Price history is turned off, so only vendor tips can be found.'
    elseif days < TW.Tips.DEAL_DAYS + 1 then head = head .. '  Vendor tips work now. Deals need ' .. (TW.Tips.DEAL_DAYS + 1) .. ' days of scans, trends ' .. TW.Tips.TREND_DAYS .. '.'
    elseif days < TW.Tips.TREND_DAYS then head = head .. '  Trends need ' .. TW.Tips.TREND_DAYS .. ' days of scans.' end
    U.tipHead:SetText(head)
    U.tipList.set(tips, noScan or 'No tips from the last scan.', waiting > 0 and (waiting .. ' items are still loading; open this tab again in a moment.') or nil)
  elseif U.tab == 'buy' then
    local rows, hits = buyData(), TW.Buy.hits()
    U.buyHead:SetText(#rows == 0 and 'Right-click an item under Prices to put it here, or type /tw buy [item] 1g 50s.'
      or string.format('%d item%s on the list, %d of them for sale at or under your price when last scanned (%s).', #rows, #rows == 1 and '' or 's', hits, TW.ago(realm.lastScan)))
    U.buyList.set(rows, 'The buy list is empty.')
  elseif U.tab == 'sell' then
    U.sell.dur:SetText(TW.Sell.DURATION[TW.db.opt.duration])
    local sd = sellData()
    if U.sellLogged ~= #sd then U.sellLogged = #sd; TW.log('sell tab: lists', #sd, 'items') end
    U.sellList.set(sd, 'Nothing in your bags that can be sold.')
  elseif U.tab == 'mine' then
    local rows, under = mineData(), 0
    for _, r in ipairs(rows) do if r.undercut then under = under + 1 end end
    U.mineHead:SetText(not TW.ahOpen and 'Open the auction house to see your auctions.'
      or string.format('%d auction%s, %d undercut%s.', #rows, #rows == 1 and '' or 's', under, U.mineChecked and '' or ' as far as the last scan tells. Press Check prices to be sure'))
    U.mineList.set(rows, TW.ahOpen and 'You have no auctions running.' or '')
  elseif U.tab == 'craft' then
    local rows = craftData()
    U.craftHead:SetText(#rows == 0 and 'Open a profession window once (Enchanting too) and its recipes are remembered here.'
      or (#rows .. ' recipes remembered. Open a profession window to add or update its recipes. Prices are from the last scan.'))
    U.craftList.set(rows, 'No recipes yet.')
  elseif U.tab == 'ledger' then
    ledgerRefresh()
  elseif U.tab == 'settings' then
    for _, c in ipairs(U.controls) do c.sync() end
  end
end

function U.showTab(key)
  U.tab = key
  layoutTabs()
  for k, p in pairs(U.pages) do if k == U.tab then p:Show() else p:Hide() end end
  for k, b in pairs(U.tabs) do if k == U.tab then b:LockHighlight() else b:UnlockHighlight() end end
  U.refresh()
end

local function scanText()
  return TW.Scan.text .. (TW.Scan.frac and string.format(' (%d %%)', math.floor(TW.Scan.frac * 100)) or '')
end

local function syncScanButton()
  if not U.scan then return end
  local running = TW.Scan.state ~= 'idle'
  U.scan:SetText(running and 'Stop' or 'Scan')
  if running or TW.ahOpen then U.scan:Enable() else U.scan:Disable() end
  if running then U.prog:SetText(scanText()) else U.prog:SetText(TW.ahOpen and '' or 'Open the auction house to scan') end
end

local function toggleScan()
  if TW.Scan.state ~= 'idle' then TW.Scan.stop('stopped') else TW.Scan.start() end
end

local function build()
  local win = CreateFrame('Frame', 'TradewiseWindow', UIParent, BackdropTemplateMixin and 'BackdropTemplate' or nil)
  U.win = win
  win:SetSize(WIDTH, HEIGHT)
  win:SetPoint('CENTER', UIParent, 'CENTER', 0, 30)
  win:SetFrameStrata('HIGH')
  if win.SetBackdrop then
    win:SetBackdrop({ bgFile = 'Interface\\DialogFrame\\UI-DialogBox-Background', edgeFile = 'Interface\\DialogFrame\\UI-DialogBox-Border',
      tile = true, tileSize = 32, edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 } })
  end
  local plate = win:CreateTexture(nil, 'BACKGROUND', nil, -8)
  plate:SetColorTexture(0.04, 0.04, 0.05, 0.94)
  plate:SetPoint('TOPLEFT', win, 'TOPLEFT', 8, -8)
  plate:SetPoint('BOTTOMRIGHT', win, 'BOTTOMRIGHT', -8, 8)
  win:EnableMouse(true)
  win:SetMovable(true)
  win:SetClampedToScreen(true)
  win:RegisterForDrag('LeftButton')
  win:SetScript('OnDragStart', function(self) self:StartMoving() end)
  win:SetScript('OnDragStop', function(self) self:StopMovingOrSizing() end)
  if UISpecialFrames then table.insert(UISpecialFrames, 'TradewiseWindow') end   -- Escape closes it
  local title = label(win, 'GameFontNormalLarge', 'Tradewise')
  title:SetPoint('TOPLEFT', win, 'TOPLEFT', 18, -16)
  U.status = label(win, 'GameFontDisableSmall')
  U.status:SetPoint('LEFT', title, 'RIGHT', 12, -1)
  local close = CreateFrame('Button', nil, win, 'UIPanelCloseButton')
  close:SetPoint('TOPRIGHT', win, 'TOPRIGHT', -6, -6)
  close:SetScript('OnClick', function() win:Hide() end)
  U.scan = button(win, 'Scan', 70, function() toggleScan(); syncScanButton() end)
  U.scan:SetPoint('TOPRIGHT', win, 'TOPRIGHT', -40, -12)
  U.prog = label(win)
  U.prog:SetPoint('RIGHT', U.scan, 'LEFT', -10, 0)
  for _, t in ipairs(TABS) do
    local b = button(win, t[2], 84, function() U.showTab(t[1]) end)
    U.tabs[t[1]] = b
    local page = CreateFrame('Frame', nil, win)
    page:SetPoint('TOPLEFT', win, 'TOPLEFT', 16, -68)
    page:SetPoint('BOTTOMRIGHT', win, 'BOTTOMRIGHT', -16, 14)
    U.pages[t[1]] = page
  end
  buildPrices(U.pages.prices)
  buildTips(U.pages.tips)
  buildBuy(U.pages.buy)
  buildSell(U.pages.sell)
  buildMine(U.pages.mine)
  buildCraft(U.pages.craft)
  buildLedger(U.pages.ledger)
  buildSettings(U.pages.settings)
  win:SetScript('OnShow', TW.safe(function() syncScanButton(); U.showTab(U.tab) end))
  win:Hide()
end

function U.show(tab)
  if not U.win then build() end
  if tab then U.tab = tab end
  U.win:Show()
  U.showTab(U.tab)
end
function U.toggle() if U.win and U.win:IsShown() then U.win:Hide() else U.show() end end

-- two buttons above the game's auction house window
local function ahButtons()
  local host = AuctionHouseFrame or AuctionFrame
  if not host then return end
  if not U.ahScan then
    U.ahOpenBtn = button(host, 'Tradewise', 90, function() U.toggle() end)
    U.ahOpenBtn:SetPoint('BOTTOMRIGHT', host, 'TOPRIGHT', -10, 0)
    U.ahScan = button(host, 'Scan', 70, toggleScan)
    U.ahScan:SetPoint('RIGHT', U.ahOpenBtn, 'LEFT', -4, 0)
    U.ahProg = label(U.ahScan)
    U.ahProg:SetPoint('RIGHT', U.ahScan, 'LEFT', -8, 0)
  end
  if TW.on('ahbutton') then U.ahScan:Show(); U.ahOpenBtn:Show() else U.ahScan:Hide(); U.ahOpenBtn:Hide() end
end

local function syncAll()
  syncScanButton()
  if U.ahScan then
    local running = TW.Scan.state ~= 'idle'
    U.ahScan:SetText(running and 'Stop' or 'Scan')
    U.ahProg:SetText(running and scanText() or '')
  end
end

TW.listen('AH', function(open) if open then ahButtons() end; syncAll(); U.refresh() end)
TW.listen('MODULES', function() ahButtons(); if U.win and U.win:IsShown() then U.showTab(U.tab) end end)
TW.listen('BUYLIST', function() U.refresh() end)
TW.listen('BUYQUOTE', function(q)
  if not (U.buy.status and U.tab == 'buy') then return end
  if q then U.buy.status:SetText(string.format('The auction house asks %s for %d. Click Buy to confirm.', TW.money(q.total), q.units))
  else U.buy.status:SetText('The auction house could not give a price. Press Find again.') end
end)
TW.listen('MINE', function() if U.tab == 'mine' then U.refresh() end end)
TW.listen('RECIPES', function() if U.tab == 'craft' then U.refresh() end end)
TW.listen('LEDGER', function() if U.tab == 'ledger' then U.refresh() end end)
TW.listen('SCAN_START', syncAll)
TW.listen('SCAN_PROGRESS', syncAll)
TW.listen('SCAN_END', syncAll)
TW.listen('SCAN_DONE', function()
  U.refresh()
  if TW.on('tips') then
    local tips, n = TW.Tips.build(), 0
    for i = 1, #tips do if tips[i].profit > 0 then n = n + 1 end end
    if n > 0 then TW.print(n .. ' investment tip' .. (n == 1 and '' or 's') .. ' from this scan. Type /tw tips.') end
  end
  if TW.on('buylist') then
    local hits = TW.Buy.hits()
    if hits > 0 then TW.print(hits .. ' item' .. (hits == 1 and '' or 's') .. ' on your buy list ' .. (hits == 1 and 'is' or 'are') .. ' for sale under your price. See the Buy list tab.') end
  end
end)
TW.event('BAG_UPDATE', function() if U.win and U.win:IsShown() and U.tab == 'sell' then U.sellDirty = true end end)
TW.listen('READY', function()
  -- bags change in bursts; the sell list is redrawn once, a moment later
  local t, acc = CreateFrame('Frame'), 0
  t:SetScript('OnUpdate', function(_, dt)
    if not U.sellDirty then return end
    acc = acc + (dt or 0)
    if acc > 0.5 then acc, U.sellDirty = 0, false; U.refresh() end
  end)
end)
