-- Tradewise: selling. What you carry, a price a little under the lowest other seller, and the post itself.
-- A post is always two clicks: the first checks the price right now, the second posts. The game only lets an addon
-- post from a click, and this way you see the price before anything is put up.
-- The auction house here sells by the unit: you post a number of units at a price for one.
local _, TW = ...
local Sell = {}
TW.Sell = Sell

Sell.DURATION = { 'Short', 'Medium', 'Long' }

local function slotInfo(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local i = C_Container.GetContainerItemInfo(bag, slot)
    if i then return i.itemID, i.stackCount or 1, i.isBound end
  end
  return nil
end
local function numSlots(bag)
  return C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag) or 0
end
local function location(bag, slot)
  if not (ItemLocation and ItemLocation.CreateFromBagAndSlot) then return nil end
  local ok, loc = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
  return ok and loc or nil
end
Sell.location = location

-- the smallest step of a price: copper where the auction house takes copper, otherwise silver
function Sell.step()
  local a = C_AuctionHouse
  if a and a.SupportsCopperValues and not a.SupportsCopperValues() then return 100 end
  return 1
end
local function round(price) local s = Sell.step(); return math.max(s, math.floor(price / s) * s) end

-- What is in the bags and not bound to you: { id, count, bag, slot (of the largest stack) } per item.
function Sell.bags()
  local by, out = {}, {}
  for bag = 0, 4 do
    for slot = 1, numSlots(bag) do
      local id, count, bound = slotInfo(bag, slot)
      if id and not bound then
        local e = by[id]
        if not e then e = { id = id, count = 0, stack = 0 }; by[id] = e; out[#out + 1] = e end
        e.count = e.count + count
        if count > e.stack then e.stack, e.bag, e.slot = count, bag, slot end
      end
    end
  end
  return out
end

-- The price for one unit, and why. live is the answer of a lookup (or nil when none was made).
function Sell.price(id, live)
  local opt, it = TW.db.opt, TW.Prices.get(id)
  local normal = it and (TW.Prices.average(it, 1, 14) or it.mkt) or nil
  local _, _, vendor = TW.info(id)
  local under = math.max(opt.undercut, Sell.step())
  local price, why
  local other = live and live.other or (not live and it and it.min) or nil
  if live and live.mine and (not live.other or live.mine <= live.other) then
    price, why = live.mine, 'you are already the cheapest: your own price'
  elseif other then
    price, why = other - under, TW.moneyText(under) .. ' under the lowest'
  elseif normal then
    price, why = normal, 'nobody else sells it: its normal price'
  elseif vendor and vendor > 0 then
    price, why = vendor * 3, 'no price known: three times the vendor price'
  else return nil, 'no price known: type one' end
  if normal then
    local floor = normal * opt.floorPct / 100
    if price < floor then price, why = floor, 'the lowest is far under normal: ' .. opt.floorPct .. ' % of the normal price' end
  end
  if vendor and vendor > 0 and price <= vendor then price, why = vendor + Sell.step(), 'never under the vendor price' end
  return round(price + 0.5), why
end

-- is the item sold like a commodity (one price list for all sellers) or auction by auction? nil when the game does not say
-- The game answers this for an item in your bags (it wants the item's place, not its id).
function Sell.commodity(id)
  local a, e = C_AuctionHouse, Sell.carried(id)
  if not a or not a.GetItemCommodityStatus or not e then return nil end
  local loc = Sell.location(e.bag, e.slot)
  local ok, st = false, nil
  if loc then ok, st = pcall(a.GetItemCommodityStatus, loc) end
  if not ok then ok, st = pcall(a.GetItemCommodityStatus, id) end
  if not ok then return nil end
  local E = Enum and Enum.ItemCommodityStatus
  if st == (E and E.Commodity or 2) then return true end
  if st == (E and E.Item or 1) then return false end
  return nil
end

local function carried(id)
  for _, b in ipairs(Sell.bags()) do if b.id == id then return b end end
end
Sell.carried = carried

-- the game's key for the item you carry: gear comes in variants, and the key says which one
function Sell.key(id)
  local a, e = C_AuctionHouse, carried(id)
  if not a or not a.GetItemKeyFromItem or not e then return nil end
  local loc = location(e.bag, e.slot)
  local ok, key = pcall(a.GetItemKeyFromItem, loc)
  if ok and type(key) == 'table' and key.itemID == id then return key end
  return nil
end

-- the deposit the game asks for, or nil when it does not tell
function Sell.deposit(id, qty, duration)
  local a, e = C_AuctionHouse, carried(id)
  if not a or not e then return nil end
  local ok, d
  if Sell.commodity(id) and a.CalculateCommodityDeposit then ok, d = pcall(a.CalculateCommodityDeposit, id, duration, qty)
  elseif a.CalculateItemDeposit then
    local loc = location(e.bag, e.slot)
    if loc then ok, d = pcall(a.CalculateItemDeposit, loc, duration, qty) end
  end
  if ok and type(d) == 'number' then return d end
  return nil
end

-- Posts `qty` units at `unit` copper each. Must be called from a click. Returns true, or false and why.
local post
function Sell.post(id, qty, unit, duration, seen)
  local ok, why = post(id, qty, unit, duration, seen)
  TW.log('post', id, 'qty', qty, 'unit', unit, 'duration', duration, 'commodity', Sell.commodity(id), '->', ok, why)
  return ok, why
end

post = function(id, qty, unit, duration, seen)
  local a = C_AuctionHouse
  if not TW.ahOpen then return false, 'Open the auction house first.' end
  if type(a) ~= 'table' or not a.PostItem or not a.PostCommodity then return false, 'This game has no function to post an auction with. Type /tw probe.' end
  local e = carried(id)
  if not e then return false, 'You do not carry that item.' end
  if qty < 1 or qty > e.count then return false, 'You carry ' .. e.count .. ', not ' .. qty .. '.' end
  local loc = location(e.bag, e.slot)
  if not loc then return false, 'The game could not point at the item in your bags.' end
  unit = round(unit)
  local commodity = Sell.commodity(id)
  if commodity == nil then commodity = seen end        -- seen: what the price lookup found it to be
  local dep = Sell.deposit(id, qty, duration)
  local ok, confirm
  if commodity then
    ok, confirm = pcall(a.PostCommodity, loc, duration, qty, unit)
    if ok and confirm and a.ConfirmPostCommodity then ok = pcall(a.ConfirmPostCommodity, loc, duration, qty, unit) end
  else
    local bid = round(unit * TW.db.opt.bidPct / 100)
    ok, confirm = pcall(a.PostItem, loc, duration, qty, bid, unit)
    if ok and confirm and a.ConfirmPostItem then ok = pcall(a.ConfirmPostItem, loc, duration, qty, bid, unit) end
  end
  TW.log('post call', commodity and 'PostCommodity' or 'PostItem', loc, 'returned', ok, confirm, 'sellable', a.IsSellItemValid and select(2, pcall(a.IsSellItemValid, loc, false)))
  if not ok then return false, 'The game refused the post: ' .. tostring(confirm) end
  if dep and dep > 0 and TW.Ledger then TW.Ledger.fee(id, (TW.info(id)), dep) end
  TW.db.lastPost = { at = time(), id = id, qty = qty, unit = unit, duration = duration, commodity = commodity, confirm = confirm }
  return true
end
