// One-off edit script for version 0.3.0 (kept as a record): the window gets a tab for your own auctions, Find and
// Buy on the buy list, and fees in the ledger.  usage: node tools/patch5.js   (from the addon folder)
const fs = require('fs');
let s = fs.readFileSync('UI.lua', 'utf8').replace(/\r\n/g, '\n');
const rep = (a, b) => { if (s.split(a).length !== 2) throw new Error('miss ' + a.slice(0, 70)); s = s.replace(a, () => b); };

rep("-- Tradewise: the window. Tabs: Prices, Tips, Buy list, Sell, Crafting, Ledger, Settings.", "-- Tradewise: the window. Tabs: Prices, Tips, Buy list, Sell, Auctions, Crafting, Ledger, Settings.");
rep("{ 'sell', 'Sell', 'sell' },\n", "{ 'sell', 'Sell', 'sell' }, { 'mine', 'Auctions', 'sell' },\n");
rep("b:Show(); x = x + 94", "b:Show(); x = x + 86");
rep("local b = button(win, t[2], 90, function() U.showTab(t[1]) end)", "local b = button(win, t[2], 84, function() U.showTab(t[1]) end)");

// buy list: Find and Buy
rep(`  local s = button(page, 'Save', 60, save)
  s:SetPoint('LEFT', b.max, 'RIGHT', 8, 0)
  local rm = button(page, 'Remove', 70, function() if b.id then TW.Buy.set(b.id, nil); selectBuy(nil) end end)
  rm:SetPoint('LEFT', s, 'RIGHT', 6, 0)
  local show = button(page, 'Show on auction house', 170, function() if b.id and not U.browse(b.id) then TW.print('Open the auction house first.') end end)
  show:SetPoint('LEFT', rm, 'RIGHT', 6, 0)
end`,
`  local s = button(page, 'Save', 55, save)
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
      else b.status:SetText(string.format('%d auction%s at or under your price: %d units for %s. Each click on Buy buys the cheapest.', n, n == 1 and '' or 's', units, TW.money(cost))) end
    end)
  end)
  find:SetPoint('LEFT', rm, 'RIGHT', 16, 0)
  tooltip(find, 'Find', 'Looks the item up on the auction house and shows what is at or under your price.')
  local buy = button(page, 'Buy', 60, function()
    if not b.id then return end
    local ok, units, paid = TW.Buy.buy(b.id)
    if ok then b.status:SetText(string.format('Bought %d for %s. Click Buy again for the next one.', units, TW.money(paid)))
    else b.status:SetText(units) end
  end)
  buy:SetPoint('LEFT', find, 'RIGHT', 6, 0)
  tooltip(buy, 'Buy', 'Buys the cheapest auction at or under your price on the page Find brought up. One auction for every click.')
  local show = button(page, 'Browse', 70, function() if b.id and not U.browse(b.id) then TW.print('Open the auction house first.') end end)
  show:SetPoint('LEFT', buy, 'RIGHT', 6, 0)
  tooltip(show, 'Browse', 'Shows the item in the game\\'s own browse tab.')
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
end`);

rep("  buildSell(U.pages.sell)\n", "  buildSell(U.pages.sell)\n  buildMine(U.pages.mine)\n");
rep("  elseif U.tab == 'craft' then\n    local rows = craftData()", `  elseif U.tab == 'mine' then
    local rows, under = mineData(), 0
    for _, r in ipairs(rows) do if r.undercut then under = under + 1 end end
    U.mineHead:SetText(not TW.ahOpen and 'Open the auction house to see your auctions.'
      or string.format('%d auction%s, %d undercut%s.', #rows, #rows == 1 and '' or 's', under, U.mineChecked and '' or ' as far as the last scan tells. Press Check prices to be sure'))
    U.mineList.set(rows, TW.ahOpen and 'You have no auctions running.' or '')
  elseif U.tab == 'craft' then
    local rows = craftData()`);
rep("TW.listen('BUYLIST', function() U.refresh() end)", "TW.listen('BUYLIST', function() U.refresh() end)\nTW.listen('MINE', function() if U.tab == 'mine' then U.refresh() end end)");

// ledger: fees
rep("lines[#lines + 1] = string.format('%s:  sold %d for %s,  bought %d for %s,  net %s', p[2], s.soldN, TW.money(s.sold), s.boughtN, TW.money(s.bought), TW.money(s.net))",
    "lines[#lines + 1] = string.format('%s:  sold %d for %s,  bought %d for %s,%s  net %s', p[2], s.soldN, TW.money(s.sold), s.boughtN, TW.money(s.bought), s.fees > 0 and ('  fees ' .. TW.money(s.fees) .. ',') or '', TW.money(s.net))");
rep("e.k == 's' and '|cff40ff40Sold|r' or '|cffffd100Bought|r'", "e.k == 's' and '|cff40ff40Sold|r' or e.k == 'f' and '|cffaaaaaaDeposit|r' or '|cffffd100Bought|r'");
rep("'Nothing recorded yet. Sales are recorded when you take the gold out of the mailbox, purchases when you buy out.'", "'Nothing recorded yet. Sales are recorded when you take the gold out of the mailbox, purchases when you buy.'");
fs.writeFileSync('UI.lua', s);
console.log('patch5 done');
