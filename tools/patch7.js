// One-off edit script (kept as a record): Enchanting in the Crafting tab, version 0.3.1.
// Enchanting has its own window in Classic (the "craft" functions). A recipe that makes an item (a rod, an oil, a wand)
// is treated like any other; an enchant put straight on gear has no item to sell, so only its material cost is shown.
// usage: node tools/patch7.js   (from the addon folder)
const fs = require('fs');
const edit = (f, pairs) => {
  let s = fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
  for (const [a, b] of pairs) { if (s.split(a).length !== 2) throw new Error(f + ' miss ' + a.slice(0, 70)); s = s.replace(a, () => b); }
  fs.writeFileSync(f, s);
};
edit('Core.lua', [["TW.version = '0.3.0'", "TW.version = '0.3.1'"]]);
edit('Tradewise.toc', [["## Version: 0.3.0", "## Version: 0.3.1"]]);
edit('Craft.lua', [
  ["-- Written for the Classic profession functions (GetNumTradeSkills ...). Enchanting, whose recipes make no item, is left out.",
   "-- Written for the Classic profession functions (GetNumTradeSkills ...). Enchanting has its own window there (the\n-- \"craft\" functions): a recipe that makes an item counts like any other, an enchant put straight on gear has nothing\n-- to sell, so it is remembered under its name with only its materials."],
  ["-- Every remembered recipe with its numbers:",
`-- the Enchanting window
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

-- Every remembered recipe with its numbers:`],
  ["      local product = items[id]\n      local row = { id = id, name = rec.n, prof = prof, cost = math.floor(cost + 0.5), missing = missing, r = rec.r, made = rec.made }",
   "      local product = not rec.noItem and items[id] or nil\n      local row = { id = not rec.noItem and id or nil, name = rec.n, prof = prof, cost = math.floor(cost + 0.5), missing = missing, r = rec.r, made = rec.made, noItem = rec.noItem }"],
  ["    if (a.profit ~= nil) ~= (b.profit ~= nil) then return a.profit ~= nil end\n    if a.profit and a.profit ~= b.profit then return a.profit > b.profit end\n    return a.name < b.name",
   "    if (a.profit ~= nil) ~= (b.profit ~= nil) then return a.profit ~= nil end\n    if a.profit and a.profit ~= b.profit then return a.profit > b.profit end\n    if (a.noItem or false) ~= (b.noItem or false) then return not a.noItem end\n    if a.name ~= b.name then return a.name < b.name end\n    return a.prof < b.prof"],
  ["TW.event('TRADE_SKILL_UPDATE', read)", "TW.event('TRADE_SKILL_UPDATE', read)\nTW.event('CRAFT_SHOW', readCraft)\nTW.event('CRAFT_UPDATE', readCraft)"],
]);
edit('UI.lua', [
  ["      local d = self.d\n      if not d or not d.id then return end\n      GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')\n      if not pcall(GameTooltip.SetHyperlink, GameTooltip, 'item:' .. d.id) then GameTooltip:SetText(U.name(d.id), 1, 1, 1) end\n      if d.note then GameTooltip:AddLine(' '); GameTooltip:AddLine(d.note, 1, 0.82, 0, true) end\n      local hint = type(opt.hint) == 'function' and opt.hint(d) or opt.hint\n      GameTooltip:AddLine((hint and (hint .. ' ') or '') .. 'Shift-click: link in chat.', 0.6, 0.6, 0.6, true)",
   "      local d = self.d\n      if not d or not (d.id or d.note) then return end\n      GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')\n      if not d.id then                                   -- a row that is no item: an enchant\n        GameTooltip:SetText(d.name or '', 1, 1, 1)\n        GameTooltip:AddLine(d.note, 1, 0.82, 0, true)\n        GameTooltip:Show()\n        return\n      end\n      if not pcall(GameTooltip.SetHyperlink, GameTooltip, 'item:' .. d.id) then GameTooltip:SetText(U.name(d.id), 1, 1, 1) end\n      if d.note then GameTooltip:AddLine(' '); GameTooltip:AddLine(d.note, 1, 0.82, 0, true) end\n      local hint = type(opt.hint) == 'function' and opt.hint(d) or opt.hint\n      GameTooltip:AddLine((hint and (hint .. ' ') or '') .. 'Shift-click: link in chat.', 0.6, 0.6, 0.6, true)"],
  ["r.value and TW.money(r.value) or '-', r.profit and TW.money(r.profit) or '?' }",
   "r.noItem and 'no item' or r.value and TW.money(r.value) or '-', r.noItem and '-' or r.profit and TW.money(r.profit) or '?' }"],
  ["    r.note = 'Materials: ' .. table.concat(parts, ', ') .. '.' .. (r.value and '' or ' The result was not for sale when last scanned.') .. ' Profit is after the 5 % cut.'",
   "    r.note = 'Materials: ' .. table.concat(parts, ', ') .. '.'\n      .. (r.noItem and ' This enchant goes straight on gear, so there is no item to sell and no profit to work out: the cost is what to charge at least.'\n        or ((r.value and '' or ' The result was not for sale when last scanned.') .. ' Profit is after the 5 % cut.'))"],
  ["U.craftHead:SetText(#rows == 0 and 'Open a profession window once and its recipes are remembered here.'",
   "U.craftHead:SetText(#rows == 0 and 'Open a profession window once (Enchanting too) and its recipes are remembered here.'"],
]);
edit('tools/mock.lua', [["-- a profession: SKILLS[i] =", "-- Enchanting: CRAFTS[i] = { name, product id or nil, { reagent id, count, ... } }\nCRAFTS = {}\nCRAFT_LINE = 'Enchanting'\nfunction GetCraftDisplaySkillLine() return CRAFT_LINE end\nfunction GetNumCrafts() return #CRAFTS end\nfunction GetCraftInfo(i) return CRAFTS[i][1], nil, CRAFTS[i][3] and 'optimal' or 'header' end\nfunction GetCraftItemLink(i) return CRAFTS[i][2] and ('item:' .. CRAFTS[i][2]) or '|Henchant:13890|h[x]|h' end\nfunction GetCraftNumReagents(i) return #CRAFTS[i][3] / 2 end\nfunction GetCraftReagentInfo(i, j) return 'r', 'tex', CRAFTS[i][3][j * 2], 0 end\nfunction GetCraftReagentItemLink(i, j) return 'item:' .. CRAFTS[i][3][j * 2 - 1] end\n-- a profession: SKILLS[i] ="]]);
edit('tools/test.lua', [["MAIL = { { 'seller', 'Arcanite Bar', 285000 }, { 'buyer', 'Something', 0 } }",
`CRAFTS = { { 'Boots' }, { 'Enchant Boots - Minor Speed', nil, { 100, 2, 300, 1 } }, { 'Runed Arcanite Rod', 200, { 100, 1 } } }
fire('CRAFT_SHOW')
crafts = TW.Craft.rows()
local ench, rod
for _, c in ipairs(crafts) do if c.name == 'Enchant Boots - Minor Speed' then ench = c elseif c.name == 'Runed Arcanite Rod' then rod = c end end
ok('enchanting: an enchant shows its material cost and no profit', TW.Craft.count() == 4 and ench and ench.noItem and ench.id == nil and ench.cost == 200 + lotus and ench.profit == nil, ench and ench.cost)
ok('enchanting: a recipe that makes an item counts like any other', rod and rod.prof == 'Enchanting' and rod.id == 200 and rod.profit == math.floor(290000 * 0.95 - 100 + 0.5), rod and rod.profit)
ok('recipes with a profit come first, enchants after the items', crafts[1].profit ~= nil and crafts[#crafts].noItem == true)
CRAFT_LINE = nil
CRAFTS = { { 'Growl', nil, { 100, 1 } } }
fire('CRAFT_SHOW')
ok('the pet training window is not taken for a profession', TW.Craft.count() == 4)
CRAFT_LINE = 'Enchanting'

MAIL = { { 'seller', 'Arcanite Bar', 285000 }, { 'buyer', 'Something', 0 } }`],
  ["#TW.ui.buyList.data == 1 and #TW.ui.craftList.data == 2 and", "#TW.ui.buyList.data == 1 and #TW.ui.craftList.data == 4 and"],
]);
console.log('patch7 done');
