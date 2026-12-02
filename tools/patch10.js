// One-off edit script (kept as a record): version 0.4.1, after the first scan that worked in the game (2 Dec 2026:
// price list, 32,162 entries of 7,312 items in 584 s; the fast scan gave no answer in 25 s; of 40 lookups 14 found
// auctions). Lookups now use the item key the price list gave (gear comes in variants that the bare item id does not
// find), the fast scan gets longer to answer and is given up after two silent tries, and the report says how long
// each part took.   usage: node tools/patch10.js   (from the addon folder)
const fs = require('fs');
const edit = (f, pairs) => {
  let s = fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
  for (const [a, b] of pairs) { if (s.split(a).length !== 2) throw new Error(f + ' miss ' + a.slice(0, 70)); s = s.replace(a, () => b); }
  fs.writeFileSync(f, s);
};
edit('Tradewise.toc', [["## Version: 0.4.0", "## Version: 0.4.1"]]);
edit('Core.lua', [["TW.version = '0.4.0'", "TW.version = '0.4.1'"]]);
edit('Scan.lua', [
  ["local S = { state = 'idle', byAuction = {} }", "local S = { state = 'idle', byAuction = {}, keys = {} }"],
  ["local ALL_WAIT, WAIT = 25, 12", "local ALL_WAIT, WAIT = 45, 12"],
  ["search = function(id, cb, quiet)\n  job = { id = id, cb = cb, quiet = quiet, more = 0 }", "search = function(id, cb, quiet, key)\n  job = { id = id, cb = cb, quiet = quiet, more = 0, ask = key or S.keys[id] }"],
  ["-- list (each { price for one, units, yours, auction id }) } or nil and the reason.\nfunction S.lookup(id, name, cb)", "-- list (each { price for one, units, yours, auction id }) } or nil and the reason. key: the game's item key when the\n-- caller has it (gear comes in variants; without a key the one the price list gave is used, else the bare item).\nfunction S.lookup(id, name, cb, key)"],
  ["  startAt = GetTime()\n  search(id, cb, false)", "  startAt = GetTime()\n  search(id, cb, false, key)"],
  ["      a.SendSearchQuery(a.MakeItemKey(job.id), sorts(), false)", "      a.SendSearchQuery(job.ask or a.MakeItemKey(job.id), sorts(), false)"],
  ["      if not e then e = { min = r.minPrice, qty = 0 }; by[id] = e end\n      if r.minPrice < e.min then e.min = r.minPrice end", "      if not e then e = { min = r.minPrice, qty = 0, key = r.itemKey }; by[id] = e end\n      if r.minPrice < e.min then e.min, e.key = r.minPrice, r.itemKey end"],
  ["  for id, e in pairs(by) do TW.Prices.storeBrief(realm, id, e.min, e.qty, scanTime); items = items + 1 end\n  S.diag.items, S.diag.entries = items, #results",
   "  S.keys = {}\n  for id, e in pairs(by) do TW.Prices.storeBrief(realm, id, e.min, e.qty, scanTime); S.keys[id] = e.key; items = items + 1 end\n  S.diag.items, S.diag.entries, S.diag.listSecs = items, #results, math.floor(GetTime() - startAt + 0.5)"],
  ["    search(ids[i], function() if S.state ~= 'idle' then nextOne() end end, true)", "    search(ids[i], function(res) if res and res.auctions > 0 then S.diag.refinedOk = S.diag.refinedOk + 1 end; if S.state ~= 'idle' then nextOne() end end, true)"],
  ["  S.diag.refined = #ids\n", "  S.diag.refined, S.diag.refinedOk = #ids, 0\n"],
  ["      TW.print('The fast scan got no answer (the game allows it about every 15 minutes). Reading the price list instead.')\n      startBrowse()",
   "      TW.db.allSilent = (TW.db.allSilent or 0) + 1\n      TW.print('The fast scan got no answer' .. (TW.db.allSilent >= 2 and ' again, so it is not tried any more' or ' (the game allows it about every 15 minutes)') .. '. Reading the price list instead.')\n      startBrowse()"],
  ["  if S.state ~= 'waitAll' then return end\n  rows = AH().GetNumReplicateItems() or 0", "  if S.state ~= 'waitAll' then return end\n  TW.db.allSilent = 0\n  rows = AH().GetNumReplicateItems() or 0"],
  ["  if TW.db.opt.fastScan and a.ReplicateItems and a.GetNumReplicateItems and scanTime - (TW.db.lastAll or 0) >= ALL_EVERY then", "  if TW.db.opt.fastScan and a.ReplicateItems and a.GetNumReplicateItems and (TW.db.allSilent or 0) < 2 and scanTime - (TW.db.lastAll or 0) >= ALL_EVERY then"],
]);
edit('Sell.lua', [["-- the deposit the game asks for, or nil when it does not tell", "-- the game's key for the item you carry: gear comes in variants, and the key says which one\nfunction Sell.key(id)\n  local a, e = C_AuctionHouse, carried(id)\n  if not a or not a.GetItemKeyFromItem or not e then return nil end\n  local loc = location(e.bag, e.slot)\n  local ok, key = pcall(a.GetItemKeyFromItem, loc)\n  if ok and type(key) == 'table' and key.itemID == id then return key end\n  return nil\nend\n\n-- the deposit the game asks for, or nil when it does not tell"]]);
edit('UI.lua', [
  ["      if res then sellPrice(res) else U.sell.info:SetText('The price could not be checked: ' .. tostring(why)) end\n    end)", "      if res then sellPrice(res) else U.sell.info:SetText('The price could not be checked: ' .. tostring(why)) end\n    end, TW.Sell.key(id))"],
  ["check(page, X, y, 'Fast scan when the game allows it', 'One query for the whole auction house, about every 15 minutes. Otherwise the scan goes page by page, which takes longer.',\n    function() return opt.fastScan end, function(v) opt.fastScan = v end)",
   "check(page, X, y, 'Fast scan when the game allows it', 'Every auction in one go, about every 15 minutes. Otherwise the price list is read, which takes several minutes. Given up after two tries without an answer; ticking this again tries anew.',\n    function() return opt.fastScan end, function(v) opt.fastScan = v; if v then TW.db.allSilent = 0 end end)"],
]);
edit('tools/mock.lua', [
  ["  MakeItemKey = function(id) return", "  GetItemKeyFromItem = function(loc) return { itemID = BAGS[loc.bag][loc.slot][1], itemLevel = 60, itemSuffix = 0 } end,\n  MakeItemKey = function(id) return"],
  ["    QUERIES = QUERIES + 1\n    if ITEMS[key.itemID] and ITEMS[key.itemID][4] then", "    QUERIES = QUERIES + 1\n    LASTKEY = key\n    if ITEMS[key.itemID] and ITEMS[key.itemID][4] then"],
  ["      if not g then g = { itemKey = { itemID = a[1] }, minPrice", "      if not g then g = { itemKey = { itemID = a[1], itemLevel = 7 }, minPrice"],
]);
edit('tools/test.lua', [
  ["ok('what looks like a tip is looked up: every unit is known', TW.db.diag.refined == 1 and", "ok('the lookup asks with the key the price list gave', LASTKEY and LASTKEY.itemID == 100 and LASTKEY.itemLevel == 7 and TW.db.diag.refinedOk == 1)\nok('what looks like a tip is looked up: every unit is known', TW.db.diag.refined == 1 and"],
  ["ok('sell tab: a click checks the price and fills it in',", "ok('sell tab: the lookup asks with the key of the item you carry', LASTKEY.itemLevel == 60)\nok('sell tab: a click checks the price and fills it in',"],
  ["-- closing the auction house ends a scan", "-- a fast scan that stays silent twice is not tried a third time\nTW.db.allSilent, TW.db.lastAll = 0, 0\nCAN_ALL = false\nfor _ = 1, 2 do TW.db.lastAll = 0; TW.Scan.start(); run(120) end\nTW.db.lastAll = 0; TW.Scan.start(); run(1)\nok('the fast scan is given up after two silent tries', TW.db.allSilent == 2 and TW.Scan.state ~= 'waitAll', TW.db.allSilent)\nrun(120)\n\n-- closing the auction house ends a scan"],
]);
console.log('patch10 done');
