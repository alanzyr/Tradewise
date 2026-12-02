// One-off edit script (kept as a record): version 0.4.3.
// The saved log of 0.4.2 showed the Sell tab stopping right after an item was chosen, with nothing after it. The
// likely cause: C_AuctionHouse.GetItemCommodityStatus wants the item's place in the bags (an ItemLocation), not its
// id, and raises an error for a number; that error ended the click silently, because the game hides addon errors
// unless told otherwise. Now the status is asked with the place and inside a pcall, and every error in the addon's
// own handlers is written to chat and to the saved log.   usage: node tools/patch12.js   (from the addon folder)
const fs = require('fs');
const edit = (f, pairs) => {
  let s = fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
  for (const [a, b] of pairs) { if (s.split(a).length !== 2) throw new Error(f + ' miss ' + a.slice(0, 70)); s = s.replace(a, () => b); }
  fs.writeFileSync(f, s);
};
edit('Tradewise.toc', [["## Version: 0.4.2", "## Version: 0.4.3"]]);
edit('Core.lua', [
  ["TW.version = '0.4.2'", "TW.version = '0.4.3'"],
  ["function TW.today()", "-- Runs a handler of the addon. An error in it is written to chat (once per error) and to the saved log instead of\n-- vanishing: the game hides addon errors unless it is told to show them. Returns whether it went well.\nlocal told = {}\nfunction TW.call(fn, ...)\n  local ok, err = pcall(fn, ...)\n  if not ok then\n    err = tostring(err)\n    TW.log('ERROR', err)\n    if not told[err] then told[err] = true; TW.print('|cffff5555error|r ' .. err) end\n  end\n  return ok, err\nend\nfunction TW.safe(fn) return function(...) TW.call(fn, ...) end end\n\nfunction TW.today()"],
  ["  for i = 1, #l do l[i](...) end\nend", "  for i = 1, #l do TW.call(l[i], ...) end\nend"],
  ["  for i = 1, #h do h[i](...) end\nend)", "  for i = 1, #h do TW.call(h[i], ...) end\nend)"],
  ["SlashCmdList['TRADEWISE'] = function(msg)", "SlashCmdList['TRADEWISE'] = TW.safe(function(msg)"],
  ["  else if TW.ui then TW.ui.toggle() end end\nend", "  else if TW.ui then TW.ui.toggle() end end\nend)"],
]);
edit('Scan.lua', [
  ["      if not job.quiet then TW.log('lookup ask', job.id, job.ask or 'bare key', 'status', a.GetItemCommodityStatus and a.GetItemCommodityStatus(job.id)) end\n", "      if not job.quiet then TW.log('lookup ask', job.id, job.ask or 'bare key') end\n"],
  // an error in the scan must not come back every frame
  ["  ticker:SetScript('OnUpdate', onUpdate)", "  ticker:SetScript('OnUpdate', function()\n    if S.state == 'idle' then return end\n    if not TW.call(onUpdate) then S.stop('ended: an error, see above') end\n  end)"],
]);
edit('Sell.lua', [
  ["function Sell.commodity(id)\n  local a = C_AuctionHouse\n  if not a or not a.GetItemCommodityStatus then return nil end\n  local st = a.GetItemCommodityStatus(id)\n",
   "-- The game answers this for an item in your bags (it wants the item's place, not its id).\nfunction Sell.commodity(id)\n  local a, e = C_AuctionHouse, Sell.carried(id)\n  if not a or not a.GetItemCommodityStatus or not e then return nil end\n  local loc = Sell.location(e.bag, e.slot)\n  local ok, st = false, nil\n  if loc then ok, st = pcall(a.GetItemCommodityStatus, loc) end\n  if not ok then ok, st = pcall(a.GetItemCommodityStatus, id) end\n  if not ok then return nil end\n"],
  ["local function location(bag, slot)\n  return ItemLocation and ItemLocation.CreateFromBagAndSlot and ItemLocation:CreateFromBagAndSlot(bag, slot) or nil\nend",
   "local function location(bag, slot)\n  if not (ItemLocation and ItemLocation.CreateFromBagAndSlot) then return nil end\n  local ok, loc = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)\n  return ok and loc or nil\nend\nSell.location = location"],
  ["local function carried(id)\n  for _, b in ipairs(Sell.bags()) do if b.id == id then return b end end\nend", "local function carried(id)\n  for _, b in ipairs(Sell.bags()) do if b.id == id then return b end end\nend\nSell.carried = carried"],
  // when the game does not say what kind of item it is, what the lookup saw decides
  ["function Sell.post(id, qty, unit, duration)\n  local ok, why = post(id, qty, unit, duration)", "function Sell.post(id, qty, unit, duration, seen)\n  local ok, why = post(id, qty, unit, duration, seen)"],
  ["post = function(id, qty, unit, duration)\n", "post = function(id, qty, unit, duration, seen)\n"],
  ["  local commodity = Sell.commodity(id)\n  local dep = Sell.deposit(id, qty, duration)", "  local commodity = Sell.commodity(id)\n  if commodity == nil then commodity = seen end        -- seen: what the price lookup found it to be\n  local dep = Sell.deposit(id, qty, duration)"],
]);
// Sell.commodity is defined before carried() and location() are local names in scope: it reaches them through Sell
edit('UI.lua', [
  ["    local ok, why = TW.Sell.post(s.id, qty, unit, TW.db.opt.duration)", "    local ok, why = TW.Sell.post(s.id, qty, unit, TW.db.opt.duration, s.live and s.live.commodity)"],
  ["  b:SetScript('OnClick', onClick)\n  return b", "  b:SetScript('OnClick', TW.safe(onClick))\n  return b"],
  ["    row:SetScript('OnClick', function(self, btn)", "    row:SetScript('OnClick', TW.safe(function(self, btn)"],
  ["      elseif opt.onClick then opt.onClick(d, btn)\n      else U.browse(d.id) end\n    end)", "      elseif opt.onClick then opt.onClick(d, btn)\n      else U.browse(d.id) end\n    end))"],
  ["  for _, e in ipairs({ s.price, s.qty }) do e:SetScript('OnTextChanged', function() sellTotal() end) end", "  for _, e in ipairs({ s.price, s.qty }) do e:SetScript('OnTextChanged', TW.safe(function() sellTotal() end)) end"],
  ["  win:SetScript('OnShow', function() syncScanButton(); U.showTab(U.tab) end)", "  win:SetScript('OnShow', TW.safe(function() syncScanButton(); U.showTab(U.tab) end))"],
]);
edit('tools/mock.lua', [["  GetItemCommodityStatus = function(id) return ITEMS[id] and (ITEMS[id][4] and 2 or 1) or 0 end,",
  "  -- wants the item's place in the bags, as the game does; a bare id is an error\n  GetItemCommodityStatus = function(loc)\n    if type(loc) ~= 'table' then error('bad argument #1 to GetItemCommodityStatus (Usage: local status = C_AuctionHouse.GetItemCommodityStatus(item))') end\n    local id = BAGS[loc.bag][loc.slot][1]\n    return ITEMS[id] and (ITEMS[id][4] and 2 or 1) or 0\n  end,"]]);
edit('tools/test.lua', [["local logged = table.concat(TW.db.log, '\\n')\n",
  "-- an error in one of the addon's own handlers is told, not swallowed\nlocal chat0 = #CHAT\nTW.listen('TEST_ERROR', function() error('boom') end)\nTW.fire('TEST_ERROR'); TW.fire('TEST_ERROR')\nok('an error in the addon is written to chat once and to the saved log', #CHAT == chat0 + 1 and CHAT[#CHAT]:find('boom', 1, true) and TW.db.log[#TW.db.log]:find('ERROR', 1, true), CHAT[#CHAT])\nlocal logged = table.concat(TW.db.log, '\\n')\n"]]);
console.log('patch12 done');
