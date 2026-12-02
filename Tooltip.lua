-- Tradewise: prices in item tooltips.
local _, TW = ...

local function add(tip, id)
  if not id or not TW.on('tooltip') then return end
  local it = TW.Prices.get(id)
  if not it then return end
  tip:AddLine(' ')
  tip:AddDoubleLine('|cff66ccffTradewise|r lowest buyout', TW.money(it.min), 1, 1, 1, 1, 1, 1)
  tip:AddDoubleLine('Market value', TW.money(it.mkt), 0.8, 0.8, 0.8, 1, 1, 1)
  if TW.on('history') then
    local avg, days = TW.Prices.average(it, 1, 14)
    if avg and days >= 2 then tip:AddDoubleLine('Normal price (' .. days .. ' days)', TW.money(avg), 0.8, 0.8, 0.8, 1, 1, 1) end
  end
  local _, _, sell = TW.info(id)
  if sell and sell > 0 and it.min < sell then tip:AddLine('Under the vendor price of ' .. TW.money(sell), 0.25, 1, 0.25) end
  if TW.db.opt.tipAge then tip:AddDoubleLine(it.qty .. ' for sale', (it.from and ('from ' .. it.from .. ', ') or 'seen ') .. TW.ago(it.t), 0.6, 0.6, 0.6, 0.6, 0.6, 0.6) end
  tip:Show()
end

local function hook(tip)
  if not tip or not tip.HookScript then return end
  local ok = pcall(tip.HookScript, tip, 'OnTooltipSetItem', function(self)
    local _, link = self:GetItem()
    add(self, TW.itemId(link))
  end)
  return ok
end

TW.listen('READY', function()
  local done = hook(GameTooltip)
  hook(ItemRefTooltip)
  -- newer game versions hand tooltips out this way instead
  if not done and TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
      if tip == GameTooltip or tip == ItemRefTooltip then add(tip, data and data.id) end
    end)
  end
end)
