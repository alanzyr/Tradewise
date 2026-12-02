-- Tradewise: the minimap button. Click: open or close the window. Right-click: scan (the auction house must be open).
-- Drag: move the button around the minimap.
local _, TW = ...

local ICON = 'Interface\\Icons\\INV_Misc_Coin_01'
local button

local function minimap() return Minimap or (MinimapCluster and MinimapCluster.Minimap) end

local function place()
  local mm = minimap()
  if not (button and mm) then return end
  local a = math.rad(tonumber(TW.db.opt.minimapAngle) or 215)
  local r = (mm.GetWidth and mm:GetWidth() or 140) / 2 + 10
  button:ClearAllPoints()
  button:SetPoint('CENTER', mm, 'CENTER', math.cos(a) * r, math.sin(a) * r)
end

-- while dragged: the angle from the minimap's centre to the mouse
local function follow()
  local mm = minimap()
  local mx, my = mm:GetCenter()
  local cx, cy = GetCursorPosition()
  local scale = mm:GetEffectiveScale()
  if not (mx and cx and scale and scale > 0) then return end
  local atan2 = math.atan2 or math.atan                  -- the game's Lua 5.1 has atan2; the test runner's 5.3 takes two arguments in atan
  TW.db.opt.minimapAngle = math.floor(math.deg(atan2(cy / scale - my, cx / scale - mx)) + 0.5) % 360
  place()
end

local function create()
  local mm = minimap()
  if button or not mm then return end
  button = CreateFrame('Button', 'TradewiseMinimapButton', mm)
  button:SetSize(31, 31)
  button:SetFrameStrata('MEDIUM')
  button:SetFrameLevel((mm.GetFrameLevel and mm:GetFrameLevel() or 0) + 8)
  button:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
  button:RegisterForDrag('LeftButton')
  local bg = button:CreateTexture(nil, 'BACKGROUND')
  bg:SetTexture('Interface\\Minimap\\UI-Minimap-Background'); bg:SetSize(20, 20); bg:SetPoint('TOPLEFT', button, 'TOPLEFT', 7, -5)
  local icon = button:CreateTexture(nil, 'ARTWORK')
  icon:SetTexture(ICON); icon:SetSize(17, 17); icon:SetPoint('TOPLEFT', button, 'TOPLEFT', 7, -6); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local border = button:CreateTexture(nil, 'OVERLAY')
  border:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder'); border:SetSize(53, 53); border:SetPoint('TOPLEFT', button, 'TOPLEFT', 0, 0)
  button:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight')
  button:SetScript('OnClick', function(_, mouse)
    if mouse == 'RightButton' then TW.Scan.start() else TW.ui.toggle() end
  end)
  button:SetScript('OnDragStart', function(self) self:SetScript('OnUpdate', follow) end)
  button:SetScript('OnDragStop', function(self) self:SetScript('OnUpdate', nil) end)
  button:SetScript('OnEnter', function(self)
    GameTooltip:SetOwner(self, 'ANCHOR_LEFT')
    GameTooltip:SetText('Tradewise', 1, 0.82, 0)
    GameTooltip:AddLine('Click: open or close the window', 1, 1, 1)
    GameTooltip:AddLine('Right-click: scan the auction house', 1, 1, 1)
    GameTooltip:AddLine('Drag: move this button', 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  button:SetScript('OnLeave', function() GameTooltip:Hide() end)
  place()
end

local function update()
  if not TW.db then return end
  if TW.on('minimap') then
    create()
    if button then place(); button:Show() end
  elseif button then button:Hide() end
end

TW.event('PLAYER_LOGIN', update)
TW.listen('MODULES', update)
