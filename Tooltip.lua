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

TW.listen('READY', function()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
      if (tip == GameTooltip or tip == ItemRefTooltip) and data and data.id then add(tip, data.id) end
    end)
    return
  end
  -- older game versions: the tooltip tells through a script
  for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tip and tip.HookScript then
      pcall(tip.HookScript, tip, 'OnTooltipSetItem', function(self)
        local _, link = self:GetItem()
        add(self, TW.itemId(link))
      end)
    end
  end
end)
