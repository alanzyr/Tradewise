// One-off edit script for version 0.3.0 (kept as a record): history as its own function, shared prices in the tooltip,
// won bids and fees in the ledger, the deposit of a post.  usage: node tools/patch4.js   (from the addon folder)
const fs = require('fs');
const edit = (f, pairs) => {
  let s = fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
  for (const [a, b] of pairs) { if (s.split(a).length !== 2) throw new Error(f + ' miss ' + a.slice(0, 70)); s = s.replace(a, () => b); }
  fs.writeFileSync(f, s);
};
fs.appendFileSync('Buy.lua', fs.readFileSync('tools/patch-buy.lua.txt', 'utf8'));
edit('Prices.lua', [[
`  it.lad = P.ladder(list)
  if TW.on('history') then
    local h, day = it.h, math.floor(now / 86400)
    local n = #h
    if n >= P.HIST and h[n - 3] == day then
      -- a later scan on the same day: keep the lowest price seen that day and the newest market value
      h[n - 2] = mkt
      if min < h[n - 1] then h[n - 1] = min end
      h[n] = qty
    else
      h[n + 1], h[n + 2], h[n + 3], h[n + 4] = day, mkt, min, qty
    end
    local keep = (TW.db.opt.keepDays or 30) * P.HIST
    while #h > keep do for _ = 1, P.HIST do table.remove(h, 1) end end
  end
end`,
`  it.lad = P.ladder(list)
  it.from = nil
  P.day(it, now, mkt, min, qty)
end

-- one price of one day into an item's history
function P.day(it, now, mkt, min, qty)
  if not TW.on('history') then return end
  local h, day = it.h, math.floor(now / 86400)
  local n = #h
  if n >= P.HIST and h[n - 3] == day then
    -- a later scan on the same day: keep the lowest price seen that day and the newest market value
    h[n - 2] = mkt
    if min < h[n - 1] then h[n - 1] = min end
    h[n] = qty
  elseif n >= P.HIST and h[n - 3] > day then
    return                      -- older than what is there: history only grows forward
  else
    h[n + 1], h[n + 2], h[n + 3], h[n + 4] = day, mkt, min, qty
  end
  local keep = (TW.db.opt.keepDays or 30) * P.HIST
  while #h > keep do for _ = 1, P.HIST do table.remove(h, 1) end end
end`]]);
edit('Tooltip.lua', [["tip:AddDoubleLine(it.qty .. ' for sale', 'seen ' .. TW.ago(it.t),", "tip:AddDoubleLine(it.qty .. ' for sale', (it.from and ('from ' .. it.from .. ', ') or 'seen ') .. TW.ago(it.t),"]]);
edit('Ledger.lua', [
  ["--   bought  when you buy an auction out (the buyout button, in any addon or the game's own window)\n--   sold    when you take the money of a \"sold\" mail out of the mailbox\n-- Not recorded: auctions won by bidding, deposits, and money taken before the addon was installed.",
   "--   bought  when you buy an auction out (the buyout button, in any addon or the game's own window), and when you take\n--           an item you won by bidding out of the mailbox\n--   sold    when you take the money of a \"sold\" mail out of the mailbox\n--   fee     the deposit of an auction posted from the Sell tab, when the game tells it\n-- Not recorded: deposits of auctions posted elsewhere, and anything from before the addon was installed."],
  ["    local kind, item = GetInboxInvoiceInfo(i)\n    local _, _, _, _, money = GetInboxHeaderInfo(i)\n    if kind == 'seller' and money and money > 0 then inbox[i] = { item = item, money = money } end",
   "    local kind, item, _, bid, buyout = GetInboxInvoiceInfo(i)\n    local _, _, _, _, money = GetInboxHeaderInfo(i)\n    if kind == 'seller' and money and money > 0 then inbox[i] = { item = item, money = money, k = 's' }\n    -- an auction won by a bid; one bought out was recorded when the button was pressed\n    elseif kind == 'buyer' and bid and bid > 0 and (not buyout or buyout == 0 or bid < buyout) then inbox[i] = { item = item, money = bid, k = 'b' } end"],
  ["  add('s', idOf(m.item), m.item, 1, m.money)\nend", "  add(m.k, idOf(m.item), m.item, 1, m.money)\nend\n\nfunction Ledger.fee(id, name, amount) add('f', id, name, 1, amount) end"],
  ["  local s = { sold = 0, soldN = 0, bought = 0, boughtN = 0 }", "  local s = { sold = 0, soldN = 0, bought = 0, boughtN = 0, fees = 0 }"],
  ["      if e.k == 's' then s.sold, s.soldN = s.sold + e.a, s.soldN + 1 else s.bought, s.boughtN = s.bought + e.a, s.boughtN + 1 end\n    end\n  end\n  s.net = s.sold - s.bought",
   "      if e.k == 's' then s.sold, s.soldN = s.sold + e.a, s.soldN + 1\n      elseif e.k == 'f' then s.fees = s.fees + e.a\n      else s.bought, s.boughtN = s.bought + e.a, s.boughtN + 1 end\n    end\n  end\n  s.net = s.sold - s.bought - s.fees"],
  ["    if type(AutoLootMailItem) == 'function' then hooksecurefunc('AutoLootMailItem', took) end", "    if type(AutoLootMailItem) == 'function' then hooksecurefunc('AutoLootMailItem', took) end\n    if type(TakeInboxItem) == 'function' then hooksecurefunc('TakeInboxItem', took) end"],
]);
edit('Sell.lua', [
  ["  local ok, err\n  if PostAuction then", "  local dep = Sell.deposit(duration, size, stacks)\n  local ok, err\n  if PostAuction then"],
  ["  TW.db.lastPost = {", "  if dep and dep > 0 and TW.Ledger then TW.Ledger.fee(id, (TW.info(id)), dep) end\n  TW.db.lastPost = {"],
]);
console.log('patch4 done');
