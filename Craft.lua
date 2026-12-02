-- Tradewise: crafting profit. When a profession window is open its recipes are read and remembered, so the Crafting
-- tab can show them later without the window: what the materials cost on the auction house and what the result sells for.
-- Read with the game's C_TradeSkillUI functions. A recipe that makes no item (an enchant put straight on gear) has
-- nothing to sell, so it is remembered under its name with only its materials.
local _, TW = ...
local Craft = {}
TW.Craft = Craft

local function profession(T)
  local info = (T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()) or (T.GetChildProfessionInfo and T.GetChildProfessionInfo())
  local name = info and (info.parentProfessionName or info.professionName)
  if name and name ~= '' then return name end
  if T.GetTradeSkillLine then local _, n = T.GetTradeSkillLine(); if type(n) == 'string' and n ~= '' then return n end end
  return nil
end

local function read()
  local T = C_TradeSkillUI
  if not TW.on('crafting') or type(T) ~= 'table' or not T.GetAllRecipeIDs or not T.GetRecipeSchematic then return end
  local okP, prof = pcall(profession, T)
  if not okP or not prof then return end
  local ids = T.GetAllRecipeIDs() or {}
  local book, n, bad = {}, 0, 0
  for _, rid in ipairs(ids) do
    local info = T.GetRecipeInfo and T.GetRecipeInfo(rid)
    if info and info.learned ~= false then
      local ok, sch = pcall(T.GetRecipeSchematic, rid, false)
      if ok and type(sch) == 'table' then
        local r, complete = {}, true
        for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
          -- only what the recipe must have: optional and finishing materials are left out
          if slot.required ~= false and (slot.reagentType == nil or slot.reagentType == 1) then
            local first = slot.reagents and slot.reagents[1]
            if first and first.itemID and slot.quantityRequired then r[#r + 1] = first.itemID; r[#r + 1] = slot.quantityRequired
            else complete = false end
          end
        end
        local name = sch.name or info.name
        if complete and #r > 0 and name then
          local made = ((sch.quantityMin or 1) + (sch.quantityMax or sch.quantityMin or 1)) / 2
          if sch.outputItemID and sch.outputItemID > 0 then book[sch.outputItemID] = { n = name, made = made, r = r }
          else book['e:' .. name] = { n = name, made = 1, r = r, noItem = true } end
          n = n + 1
        end
      else bad = bad + 1 end
    end
  end
  TW.db.craftDiag = { at = time(), prof = prof, recipes = #ids, kept = n, failed = bad }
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
TW.event('TRADE_SKILL_LIST_UPDATE', read)
TW.event('TRADE_SKILL_DATA_SOURCE_CHANGED', read)
