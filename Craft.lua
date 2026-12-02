-- Tradewise: crafting profit. When a profession window is open its recipes are read and remembered, so the Crafting
-- tab can show them later without the window: what the materials cost on the auction house and what the result sells for.
-- Written for the Classic profession functions (GetNumTradeSkills ...). Enchanting has its own window there (the
-- "craft" functions): a recipe that makes an item counts like any other, an enchant put straight on gear has nothing
-- to sell, so it is remembered under its name with only its materials.
local _, TW = ...
local Craft = {}
TW.Craft = Craft

local function read()
  if not TW.on('crafting') or type(GetNumTradeSkills) ~= 'function' then return end
  local prof = GetTradeSkillLine and GetTradeSkillLine() or nil
  if not prof or prof == '' or prof == 'UNKNOWN' then return end
  local book, n = {}, 0
  for i = 1, GetNumTradeSkills() do
    local name, kind = GetTradeSkillInfo(i)
    local product = TW.itemId(GetTradeSkillItemLink and GetTradeSkillItemLink(i))
    if name and kind ~= 'header' and product then
      local lo, hi = 1, 1
      if GetTradeSkillNumMade then lo, hi = GetTradeSkillNumMade(i) end
      local r, complete = {}, true
      for j = 1, GetTradeSkillNumReagents(i) do
        local _, _, count = GetTradeSkillReagentInfo(i, j)
        local rid = TW.itemId(GetTradeSkillReagentItemLink and GetTradeSkillReagentItemLink(i, j))
        if rid and count then r[#r + 1] = rid; r[#r + 1] = count else complete = false end
      end
      if complete and #r > 0 then book[product] = { n = name, made = ((lo or 1) + (hi or lo or 1)) / 2, r = r }; n = n + 1 end
    end
  end
  if n > 0 then TW.db.recipes[prof] = book; TW.fire('RECIPES') end
end

-- the Enchanting window
local function readCraft()
  if not TW.on('crafting') or type(GetNumCrafts) ~= 'function' or type(GetCraftInfo) ~= 'function' then return end
  local prof = GetCraftDisplaySkillLine and GetCraftDisplaySkillLine() or nil
  if not prof or prof == '' then return end                 -- the same window trains hunter pets: that has no skill line
  local book, n = {}, 0
  for i = 1, GetNumCrafts() do
    local name, _, kind = GetCraftInfo(i)
    if name and kind ~= 'header' then
      local r, complete = {}, true
      for j = 1, (GetCraftNumReagents and GetCraftNumReagents(i) or 0) do
        local _, _, count = GetCraftReagentInfo(i, j)
        local rid = TW.itemId(GetCraftReagentItemLink and GetCraftReagentItemLink(i, j))
        if rid and count then r[#r + 1] = rid; r[#r + 1] = count else complete = false end
      end
      if complete and #r > 0 then
        local product = TW.itemId(GetCraftItemLink and GetCraftItemLink(i))     -- an enchant has a link that is no item
        if product then book[product] = { n = name, made = 1, r = r }
        else book['e:' .. name] = { n = name, made = 1, r = r, noItem = true } end
        n = n + 1
      end
    end
  end
  if n > 0 then TW.db.recipes[prof] = book; TW.fire('RECIPES') end
end

-- Every remembered recipe with its numbers: { id, name, prof, cost, value, profit, missing = { reagent ids without a price } }
-- cost: the materials at their lowest buyout. The game does not tell what a vendor sells, so a material without an
-- auction price is listed as missing and the profit is left open.
function Craft.rows()
  local out, items = {}, TW.realm().items
  for prof, book in pairs(TW.db.recipes) do
    for id, rec in pairs(book) do
      local cost, missing = 0, {}
      for i = 1, #rec.r, 2 do
        local it = items[rec.r[i]]
        if it then cost = cost + it.min * rec.r[i + 1] else missing[#missing + 1] = rec.r[i] end
      end
      local product = not rec.noItem and items[id] or nil
      local row = { id = not rec.noItem and id or nil, name = rec.n, prof = prof, cost = math.floor(cost + 0.5), missing = missing, r = rec.r, made = rec.made, noItem = rec.noItem }
      if product then row.value = math.floor(product.min * rec.made + 0.5) end
      if product and #missing == 0 then row.profit = math.floor(row.value * (1 - TW.Tips.CUT) - cost + 0.5) end
      out[#out + 1] = row
    end
  end
  table.sort(out, function(a, b)
    if (a.profit ~= nil) ~= (b.profit ~= nil) then return a.profit ~= nil end
    if a.profit and a.profit ~= b.profit then return a.profit > b.profit end
    if (a.noItem or false) ~= (b.noItem or false) then return not a.noItem end
    if a.name ~= b.name then return a.name < b.name end
    return a.prof < b.prof
  end)
  return out
end

function Craft.count()
  local n = 0
  for _, book in pairs(TW.db.recipes) do for _ in pairs(book) do n = n + 1 end end
  return n
end

TW.event('TRADE_SKILL_SHOW', read)
TW.event('TRADE_SKILL_UPDATE', read)
TW.event('CRAFT_SHOW', readCraft)
TW.event('CRAFT_UPDATE', readCraft)
