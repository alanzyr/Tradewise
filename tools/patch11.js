// One-off edit script (kept as a record): version 0.4.2. A short log of what the addon asked the game and what came
// back is kept in the saved file (TradewiseDB.log, the last 80 lines), because a lookup or a post that fails leaves
// nothing else behind to read.   usage: node tools/patch11.js   (from the addon folder)
const fs = require('fs');
const edit = (f, pairs) => {
  let s = fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
  for (const [a, b] of pairs) { if (s.split(a).length !== 2) throw new Error(f + ' miss ' + a.slice(0, 70)); s = s.replace(a, () => b); }
  fs.writeFileSync(f, s);
};
edit('Tradewise.toc', [["## Version: 0.4.1", "## Version: 0.4.2"]]);
edit('Core.lua', [
  ["TW.version = '0.4.1'", "TW.version = '0.4.2'"],
  ["function TW.today()", "-- a line for the log in the saved file: what was asked of the game and what came back\nfunction TW.log(...)\n  if not TW.db then return end\n  local l = TW.db.log\n  if not l then l = {}; TW.db.log = l end\n  local parts = { ... }\n  for i = 1, #parts do\n    local v = parts[i]\n    if type(v) == 'table' then\n      local t = {}\n      for k, x in pairs(v) do if type(x) ~= 'table' then t[#t + 1] = tostring(k) .. '=' .. tostring(x) end end\n      table.sort(t)\n      v = '{' .. table.concat(t, ',') .. '}'\n    end\n    parts[i] = tostring(v)\n  end\n  l[#l + 1] = date and date('%H:%M:%S ') .. table.concat(parts, ' ') or table.concat(parts, ' ')\n  while #l > 80 do table.remove(l, 1) end\nend\n\nfunction TW.today()"],
  ["  db.realms = db.realms or {}\n", "  db.realms = db.realms or {}\n  db.log = db.log or {}\n  db.log[#db.log + 1] = '--- loaded ' .. TW.version\n"],
]);
edit('Scan.lua', [
  ["  if #copy > 0 then TW.Prices.store(TW.realm(), j.id, copy, res.auctions, time()) end\n  job = nil",
   "  if #copy > 0 then TW.Prices.store(TW.realm(), j.id, copy, res.auctions, time()) end\n  if not j.quiet then TW.log('lookup done', j.id, 'commodity', j.commodity, 'auctions', res.auctions, 'units', res.units, 'min', res.min, 'other', res.other, 'mine', res.mine) end\n  job = nil"],
  ["      a.SendSearchQuery(job.ask or a.MakeItemKey(job.id), sorts(), false)", "      if not job.quiet then TW.log('lookup ask', job.id, job.ask or 'bare key', 'status', a.GetItemCommodityStatus and a.GetItemCommodityStatus(job.id)) end\n      a.SendSearchQuery(job.ask or a.MakeItemKey(job.id), sorts(), false)"],
  ["        if j.quiet then job = nil; S.state = 'refine'; j.cb(nil) else S.stop('ended: the auction house did not answer') end", "        if j.quiet then job = nil; S.state = 'refine'; j.cb(nil) else TW.log('lookup: no answer', j.id); S.stop('ended: the auction house did not answer') end"],
  ["TW.event('COMMODITY_SEARCH_RESULTS_UPDATED', function(itemID)\n", "TW.event('COMMODITY_SEARCH_RESULTS_UPDATED', function(itemID)\n  if job and not job.quiet then TW.log('event commodity results', itemID, 'state', S.state) end\n"],
  ["TW.event('ITEM_SEARCH_RESULTS_UPDATED', function(itemKey)\n", "TW.event('ITEM_SEARCH_RESULTS_UPDATED', function(itemKey)\n  if job and not job.quiet then TW.log('event item results', itemKey, 'state', S.state) end\n"],
  ["function S.lookup(id, name, cb, key)\n  local ok, why = S.can()\n  if not ok then cb(nil, why); return false end", "function S.lookup(id, name, cb, key)\n  local ok, why = S.can()\n  if not ok then TW.log('lookup refused', id, why); cb(nil, why); return false end"],
]);
edit('Sell.lua', [
  ["function Sell.post(id, qty, unit, duration)\n  local a = C_AuctionHouse\n", "local post\nfunction Sell.post(id, qty, unit, duration)\n  local ok, why = post(id, qty, unit, duration)\n  TW.log('post', id, 'qty', qty, 'unit', unit, 'duration', duration, 'commodity', Sell.commodity(id), '->', ok, why)\n  return ok, why\nend\n\npost = function(id, qty, unit, duration)\n  local a = C_AuctionHouse\n"],
  ["  if not ok then return false, 'The game refused the post: ' .. tostring(confirm) end", "  TW.log('post call', commodity and 'PostCommodity' or 'PostItem', loc, 'returned', ok, confirm, 'sellable', a.IsSellItemValid and select(2, pcall(a.IsSellItemValid, loc, false)))\n  if not ok then return false, 'The game refused the post: ' .. tostring(confirm) end"],
]);
edit('Buy.lua', [
  ["function Buy.buy(id)\n  local a, f, max = C_AuctionHouse, Buy.found, Buy.has(id)", "local buy\nfunction Buy.buy(id)\n  local ok, text = buy(id)\n  TW.log('buy', id, '->', ok, text)\n  return ok, text\nend\n\nbuy = function(id)\n  local a, f, max = C_AuctionHouse, Buy.found, Buy.has(id)"],
]);
edit('Mine.lua', [["      local ok, err = pcall(a.CancelAuction, r.auction)", "      local ok, err = pcall(a.CancelAuction, r.auction)\n      TW.log('cancel', r.auction, r.id, '->', ok, err)"]]);
edit('UI.lua', [
  ["  if not d then s.name:SetText('Click an item in the list to sell it.'); s.info:SetText(''); s.total:SetText(''); return end\n  s.name:SetText(d.name)", "  if not d then s.name:SetText('Click an item in the list to sell it.'); s.info:SetText(''); s.total:SetText(''); return end\n  TW.log('sell tab: chose', d.id, d.name, 'carried', d.count, 'ah open', TW.ahOpen)\n  s.name:SetText(d.name)"],
  ["    if not unit then TW.print('Choose an item and give a price and how many.'); return end\n    local ok, why = TW.Sell.post(", "    if not unit then TW.log('post button: boxes not complete', s.id, s.price:GetText(), s.qty:GetText()); TW.print('Choose an item and give a price and how many.'); return end\n    local ok, why = TW.Sell.post("],
  ["    U.sellList.set(sellData(), 'Nothing in your bags that can be sold.')", "    local sd = sellData()\n    if U.sellLogged ~= #sd then U.sellLogged = #sd; TW.log('sell tab: lists', #sd, 'items') end\n    U.sellList.set(sd, 'Nothing in your bags that can be sold.')"],
]);
edit('tools/mock.lua', [["function GetRealmName()", "function date() return '' end\nfunction GetRealmName()"]]);
edit('tools/test.lua', [["TW.Prices.wipe()\n", "local logged = table.concat(TW.db.log, '\\n')\nok('the saved log tells what was asked and what came back', logged:find('lookup ask 200', 1, true) and logged:find('lookup done 200', 1, true) and logged:find('post 200 qty', 1, true) and logged:find('PostCommodity', 1, true) and #TW.db.log <= 80, #TW.db.log)\nTW.Prices.wipe()\n"]]);
console.log('patch11 done');
