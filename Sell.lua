-- Tradewise: selling. What you carry, a price a little under the lowest other seller, and the post itself.
-- A post is always two clicks: the first checks the price right now, the second posts. The game only lets an addon
-- post from a click, and this way you see the price before anything is put up.
local _, TW = ...
local Sell = {}
TW.Sell = Sell

Sell.DURATION = { 'Short', 'Medium', 'Long' }

local function slotInfo(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local i = C_Container.GetContainerItemInfo(bag, slot)
    if i then return i.itemID, i.stackCount or 1, i.isBound end
    return nil
  end
  if GetContainerItemInfo then
    local _, count, _, _, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
    id = id or TW.itemId(link)
    if id then return id, count or 1, nil end
  end
  return nil
end
local function numSlots(bag)
  if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
  return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
local function pickup(bag, slot)
  if C_Container and C_Container.PickupContainerItem then C_Container.PickupContainerItem(bag, slot) else PickupContainerItem(bag, slot) end
end

-- What is in the bags and not bound to you: { id, count, bag, slot (of the largest stack), stack (its size) } per item.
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
  local price, why
  local other = live and live.other or (not live and it and it.min) or nil
  if live and live.mine and (not live.other or live.mine <= live.other) then
    price, why = live.mine, 'you are already the cheapest: your own price'
  elseif other then
    price, why = other - opt.undercut, TW.moneyText(opt.undercut) .. ' under the lowest'
  elseif normal then
    price, why = normal, 'nobody else sells it: its normal price'
  elseif vendor and vendor > 0 then
    price, why = vendor * 3, 'no price known: three times the vendor price'
  else return nil, 'no price known: type one' end
  if normal then
    local floor = normal * opt.floorPct / 100
    if price < floor then price, why = floor, 'the lowest is far under normal: ' .. opt.floorPct .. ' % of the normal price' end
  end
  if vendor and vendor > 0 and price <= vendor then price, why = vendor + 1, 'never under the vendor price' end
  return math.max(1, math.floor(price + 0.5)), why
end

-- Posts `stacks` stacks of `size` at `unit` copper each. Must be called from a click. Returns true, or false and why.
function Sell.post(id, size, stacks, unit, duration)
  if not TW.ahOpen then return false, 'Open the auction house first.' end
  if type(PostAuction) ~= 'function' and type(StartAuction) ~= 'function' then return false, 'This game has no function to post an auction with. Type /tw probe.' end
  if type(ClickAuctionSellItemButton) ~= 'function' then return false, 'This game has no auction sell slot for addons. Type /tw probe.' end
  local e
  for _, b in ipairs(Sell.bags()) do if b.id == id then e = b end end
  if not e then return false, 'You do not carry that item.' end
  if size < 1 or stacks < 1 or size * stacks > e.count then return false, 'You carry ' .. e.count .. ', not ' .. (size * stacks) .. '.' end
  local buyout = math.floor(unit * size + 0.5)
  local bid = math.max(1, math.floor(buyout * TW.db.opt.bidPct / 100))
  ClearCursor()
  pickup(e.bag, e.slot)
  ClickAuctionSellItemButton()
  ClearCursor()
  if GetAuctionSellItemInfo and not GetAuctionSellItemInfo() then return false, 'The item did not go into the sell slot. Open the Auctions tab of the auction house and try again.' end
  local dep = Sell.deposit(duration, size, stacks)
  local ok, err
  if PostAuction then ok, err = pcall(PostAuction, bid, buyout, duration, size, stacks)
  else ok, err = pcall(StartAuction, bid, buyout, duration) end
  if not ok then return false, 'The game refused the post: ' .. tostring(err) end
  if dep and dep > 0 and TW.Ledger then TW.Ledger.fee(id, (TW.info(id)), dep) end
  TW.db.lastPost = { at = time(), id = id, size = size, stacks = stacks, unit = unit, duration = duration, api = PostAuction and 'PostAuction' or 'StartAuction' }
  return true
end

-- the deposit the game asks for, when it tells (the item must be in the sell slot for the old function)
function Sell.deposit(duration, size, stacks)
  if GetAuctionDeposit then
    local ok, d = pcall(GetAuctionDeposit, duration, 1, 1, size, stacks)
    if ok and type(d) == 'number' then return d end
  end
  return nil
end
