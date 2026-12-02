// One-off edit script (kept as a record): the stand-in game and the checks grow for version 0.3.0.
// usage: node tools/patch6.js   (from the addon folder)
const fs = require('fs');
const edit = (f, pairs) => {
  let s = fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
  for (const [a, b] of pairs) { if (s.split(a).length !== 2) throw new Error(f + ' miss ' + a.slice(0, 70)); s = s.replace(a, () => b); }
  fs.writeFileSync(f, s);
};
edit('tools/mock.lua', [
  ["function GetNumAuctionItems() return #SHOWN, MATCHED or #AUCTIONS end",
   "OWNED = {}      -- your own auctions: { id, count, buyout, sold (1 when sold) }\nfunction GetNumAuctionItems(kind)\n  if kind == 'owner' then return #OWNED, #OWNED end\n  return #SHOWN, MATCHED or #AUCTIONS\nend"],
  ["function GetAuctionItemInfo(_, i)\n  local a = SHOWN[i]\n  if not a then return nil end",
   "function GetAuctionItemInfo(kind, i)\n  if kind == 'owner' then\n    local o = OWNED[i]\n    if not o then return nil end\n    return ITEMS[o[1]] and ITEMS[o[1]][1], 'tex', o[2], 1, true, 1, '', 1, 1, o[3], 0, false, nil, 'Me', nil, o[4] or 0, o[1], true\n  end\n  local a = SHOWN[i]\n  if not a then return nil end"],
  ["function PlaceAuctionBid() end",
   "BIDS, CANCELLED, SENT = {}, {}, {}\n-- a buyout takes the auction off the page and off the auction house\nfunction PlaceAuctionBid(_, i, bid)\n  local a = SHOWN[i]\n  if not a then return end\n  BIDS[#BIDS + 1] = { id = a[1], bid = bid }\n  if bid >= a[3] then\n    MONEY = MONEY - bid\n    table.remove(SHOWN, i)\n    for k = #AUCTIONS, 1, -1 do if AUCTIONS[k] == a then table.remove(AUCTIONS, k) end end\n  end\nend\nfunction CancelAuction(i) CANCELLED[#CANCELLED + 1] = i end\nfunction GetOwnerAuctionItems() end\nfunction IsInGuild() return true end\nfunction SendAddonMessage(_, text) SENT[#SENT + 1] = text end\nfunction RegisterAddonMessagePrefix() end"],
  ["function GetInboxInvoiceInfo(i) local m = MAIL[i]; if m then return m[1], m[2], 'Buyer', m[3], m[3], 0, 0 end end\nfunction GetInboxHeaderInfo(i) local m = MAIL[i]; if m then return nil, nil, 'Auction House', 'Auction successful', m[3] end end",
   "function GetInboxInvoiceInfo(i) local m = MAIL[i]; if m then return m[1], m[2], 'Buyer', m[3], m[4] or m[3], 0, 0 end end\nfunction GetInboxHeaderInfo(i) local m = MAIL[i]; if m then return nil, nil, 'Auction House', 'Auction successful', m[1] == 'seller' and m[3] or 0 end end\nfunction TakeInboxItem() end"],
]);
let t = fs.readFileSync('tools/test.lua', 'utf8').replace(/\r\n/g, '\n');
const mark = '-- closing the auction house ends a scan';
if (t.split(mark).length !== 2) throw new Error('marker');
t = t.replace(mark, () => fs.readFileSync('tools/t3.lua.txt', 'utf8') + mark);
fs.writeFileSync('tools/test.lua', t);
fs.unlinkSync('tools/t3.lua.txt');
console.log('patch6 done');
