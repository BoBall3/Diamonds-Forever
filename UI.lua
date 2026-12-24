-- UI.lua — Flat dark reskin & intuitive layout for Diamonds Forever
local ADDON_NAME, DF = ...
DF.UI = {}

-- Theme Palette
local C = {
  bg        = { 0.055, 0.067, 0.090, 0.98 },
  panel     = { 0.086, 0.106, 0.133, 1.00 },
  rowEven   = { 0.095, 0.118, 0.155, 0.55 },
  rowOdd    = { 0.065, 0.080, 0.108, 0.30 },
  rowHover  = { 0.150, 0.210, 0.310, 0.65 },
  border    = { 0.180, 0.220, 0.290, 1.00 },
  btn       = { 0.118, 0.145, 0.192, 1.00 },
  btnHover  = { 0.175, 0.220, 0.295, 1.00 },
  blue      = { 0.376, 0.647, 0.980, 1.00 },
  green     = { 0.063, 0.725, 0.506, 1.00 },
  amber     = { 0.961, 0.620, 0.043, 1.00 },
  red       = { 0.937, 0.267, 0.267, 1.00 },
  muted     = { 0.545, 0.584, 0.647, 1.00 },
  text      = { 0.910, 0.930, 0.960, 1.00 },
}

local FLAT_BACKDROP = {
  bgFile   = "Interface\\Buttons\\WHITE8x8",
  edgeFile = "Interface\\Buttons\\WHITE8x8",
  edgeSize = 1,
  insets   = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function applyFlat(f, bg, border)
  bg = bg or C.bg
  border = border or C.border
  f:SetBackdrop(FLAT_BACKDROP)
  f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
  f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end

local function createFlatButton(parent, w, h, label, accent)
  local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
  btn:SetSize(w, h)
  applyFlat(btn, C.btn, accent or C.border)
  btn._baseBg = C.btn
  btn._accent = accent or C.border
  btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  btn.text:SetPoint("CENTER")
  btn.text:SetText(label or "")
  btn:SetScript("OnEnter", function(self)
    if self:IsEnabled() then
      self:SetBackdropColor(C.btnHover[1], C.btnHover[2], C.btnHover[3], 1)
      self:SetBackdropBorderColor(C.blue[1], C.blue[2], C.blue[3], 0.9)
    end
  end)
  btn:SetScript("OnLeave", function(self)
    self:SetBackdropColor(self._baseBg[1], self._baseBg[2], self._baseBg[3], 1)
    self:SetBackdropBorderColor(self._accent[1], self._accent[2], self._accent[3], self._accent[4] or 1)
  end)
  function btn:SetText(t) self.text:SetText(t or "") end
  return btn
end

local function createFlatEditBox(parent, w, h, numeric)
  local eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  eb:SetSize(w, h)
  eb:SetAutoFocus(false)
  eb:SetFontObject("GameFontHighlightSmall")
  eb:SetTextInsets(6, 6, 0, 0)
  if numeric then eb:SetNumeric(true); eb:SetJustifyH("CENTER") end
  applyFlat(eb, { 0.04, 0.05, 0.07, 1 }, C.border)
  eb:SetScript("OnEditFocusGained", function(self)
    self:SetBackdropBorderColor(C.blue[1], C.blue[2], C.blue[3], 1)
  end)
  eb:SetScript("OnEditFocusLost", function(self)
    self:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
  end)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  return eb
end

local function createTabButton(parent, w, h, label)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(w, h)
  btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  btn.text:SetPoint("CENTER", 0, 1)
  btn.text:SetText(label)
  btn.line = btn:CreateTexture(nil, "OVERLAY")
  btn.line:SetHeight(2)
  btn.line:SetPoint("BOTTOMLEFT", 4, 0)
  btn.line:SetPoint("BOTTOMRIGHT", -4, 0)
  btn.line:SetColorTexture(C.blue[1], C.blue[2], C.blue[3], 1)
  btn.line:Hide()
  function btn:SetActive(active)
    if active then
      self.text:SetTextColor(C.blue[1], C.blue[2], C.blue[3])
      self.line:Show()
    else
      self.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
      self.line:Hide()
    end
  end
  btn:SetScript("OnEnter", function(self)
    if not self.line:IsShown() then self.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end
  end)
  btn:SetScript("OnLeave", function(self)
    if not self.line:IsShown() then self.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end
  end)
  return btn
end

-- Forward declarations
local refreshChecklistTab, refreshCatalogTab, refreshReagentsTab, refreshCharsTab
local refreshAHQuickList, refreshCraftCompanionList, updateModeToggles
local ahListOffset, craftListOffset = 0, 0
local checklistCollapsed, catalogCollapsed = {}, {}

-- ============================================================================
-- MAIN FRAME
-- ============================================================================
local frame = CreateFrame("Frame", "DiamondsForeverMainFrame", UIParent, "BackdropTemplate")
frame:SetSize(980, 580)
frame:SetPoint("CENTER")
frame:SetFrameStrata("HIGH")
frame:SetToplevel(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
frame:SetClipsChildren(true)
applyFlat(frame, C.bg, C.border)
frame:Hide()

-- Header bar
local headerBar = CreateFrame("Frame", nil, frame, "BackdropTemplate")
headerBar:SetPoint("TOPLEFT", 1, -1)
headerBar:SetPoint("TOPRIGHT", -1, -1)
headerBar:SetHeight(58)
applyFlat(headerBar, C.panel, C.border)

local logoTex = headerBar:CreateTexture(nil, "OVERLAY")
logoTex:SetSize(46, 46)
logoTex:SetPoint("LEFT", 12, 0)
logoTex:SetTexture("Interface\\AddOns\\DiamondsForever\\DiamondsForever-logo-v9.png")

local titleFs = headerBar:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
titleFs:SetPoint("LEFT", logoTex, "RIGHT", 12, 0)
local tFont, _, tFlags = titleFs:GetFont()
if tFont then titleFs:SetFont(tFont, 22, tFlags or "") end
titleFs:SetText("|cFF60A5FADiamonds Forever|r")

local closeBtn = createFlatButton(headerBar, 24, 24, "|cFF94A3B8×|r")
closeBtn:SetPoint("RIGHT", -10, 0)
closeBtn:SetScript("OnClick", function() frame:Hide() end)

local quickCraftBtn = createFlatButton(headerBar, 90, 24, "|cFF10B981Quick Craft|r", { 0.06, 0.55, 0.38, 0.8 })
quickCraftBtn:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)

local quickBuyBtn = createFlatButton(headerBar, 84, 24, "|cFF60A5FAQuick Buy|r", { 0.25, 0.45, 0.78, 0.8 })
quickBuyBtn:SetPoint("RIGHT", quickCraftBtn, "LEFT", -6, 0)

local scanBtn = createFlatButton(headerBar, 96, 24, "Scan Bags")
scanBtn:SetPoint("RIGHT", quickBuyBtn, "LEFT", -6, 0)

-- Minimap button
local minimapBtn = CreateFrame("Button", "DiamondsForeverMinimapBtn", Minimap or UIParent)
minimapBtn:SetSize(28, 28)
minimapBtn:SetFrameStrata("MEDIUM")
minimapBtn:SetPoint("BOTTOMLEFT", Minimap or UIParent, "BOTTOMLEFT", 4, 4)
local mmIcon = minimapBtn:CreateTexture(nil, "ARTWORK")
mmIcon:SetAllPoints(true)
mmIcon:SetTexture("Interface\\AddOns\\DiamondsForever\\DiamondsForever-logo-v9.png")
minimapBtn:SetScript("OnClick", function()
  if SlashCmdList["DIAMONDSFOREVER"] then SlashCmdList["DIAMONDSFOREVER"]("") end
end)

-- Tabs bar
local tabBar = CreateFrame("Frame", nil, frame)
tabBar:SetPoint("TOPLEFT", 12, -62)
tabBar:SetPoint("TOPRIGHT", -12, -62)
tabBar:SetHeight(28)

local tabDivider = frame:CreateTexture(nil, "ARTWORK")
tabDivider:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
tabDivider:SetHeight(1)
tabDivider:SetPoint("TOPLEFT", 1, -90)
tabDivider:SetPoint("TOPRIGHT", -1, -90)

local tabChecklist = createTabButton(tabBar, 120, 28, "Checklist")
tabChecklist:SetPoint("LEFT", 0, 0)
local tabCatalog = createTabButton(tabBar, 130, 28, "Select Consumes")
tabCatalog:SetPoint("LEFT", tabChecklist, "RIGHT", 6, 0)
local tabReagents = createTabButton(tabBar, 115, 28, "Reagents")
tabReagents:SetPoint("LEFT", tabCatalog, "RIGHT", 6, 0)
local tabChars = createTabButton(tabBar, 115, 28, "Characters")
tabChars:SetPoint("LEFT", tabReagents, "RIGHT", 6, 0)

local activePresetBadge = tabBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
activePresetBadge:SetPoint("RIGHT", -4, 0)
activePresetBadge:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
activePresetBadge:SetText("Tip: Click any item to open in AH")

-- Panels
local function createPanel()
  local p = CreateFrame("Frame", nil, frame)
  p:SetPoint("TOPLEFT", 12, -94)
  p:SetPoint("BOTTOMRIGHT", -12, 10)
  p:SetClipsChildren(true)
  return p
end

local checklistPanel = createPanel()
local catalogPanel   = createPanel(); catalogPanel:Hide()
local reagentsPanel  = createPanel(); reagentsPanel:Hide()
local charsPanel     = createPanel(); charsPanel:Hide()

-- ============================================================================
-- TAB 1: CHECKLIST
-- ============================================================================
local hdrBar = CreateFrame("Frame", nil, checklistPanel)
hdrBar:SetPoint("TOPLEFT", 0, -2)
hdrBar:SetPoint("TOPRIGHT", -22, -2)
hdrBar:SetHeight(22)

local hdrLine = hdrBar:CreateTexture(nil, "ARTWORK")
hdrLine:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
hdrLine:SetHeight(1)
hdrLine:SetPoint("BOTTOMLEFT", 0, 0)
hdrLine:SetPoint("BOTTOMRIGHT", 0, 0)

local function makeCol(parent, text, x, w, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  fs:SetPoint("LEFT", x, 0); fs:SetWidth(w); fs:SetJustifyH(justify or "LEFT")
  fs:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
  fs:SetText(text)
  return fs
end

makeCol(hdrBar, "CONSUMABLE", 8, 210, "LEFT")
makeCol(hdrBar, "HAVE", 222, 42, "CENTER")
makeCol(hdrBar, "NEED", 268, 48, "CENTER")
makeCol(hdrBar, "AH EA (DEFICIT)", 322, 125, "RIGHT")
makeCol(hdrBar, "CRAFT EA (DEFICIT)", 454, 125, "RIGHT")
makeCol(hdrBar, "RECOMMENDATION", 594, 210, "LEFT")
makeCol(hdrBar, "RECIPE", 810, 90, "CENTER")

local checkScroll = CreateFrame("ScrollFrame", "DFChecklistScroll", checklistPanel, "UIPanelScrollFrameTemplate")
checkScroll:SetPoint("TOPLEFT", 0, -26)
checkScroll:SetPoint("BOTTOMRIGHT", -24, 76)
checkScroll:SetClipsChildren(true)
checkScroll:EnableMouseWheel(true)
checkScroll:SetScript("OnMouseWheel", function(self, delta)
  local cur = self:GetVerticalScroll()
  local maxS = math.max(0, self:GetVerticalScrollRange())
  self:SetVerticalScroll(math.max(0, math.min(maxS, cur - (delta * 36))))
end)

local checkChild = CreateFrame("Frame", nil, checkScroll)
checkChild:SetSize(920, 400)
checkScroll:SetScrollChild(checkChild)

-- Compact Bottom Footer (Summary + Single Control Bar)
local footerBox = CreateFrame("Frame", nil, checklistPanel, "BackdropTemplate")
footerBox:SetPoint("BOTTOMLEFT", 0, 0)
footerBox:SetPoint("BOTTOMRIGHT", 0, 0)
footerBox:SetHeight(70)
applyFlat(footerBox, C.panel, C.border)

local summaryFs = footerBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
summaryFs:SetPoint("TOPLEFT", 12, -9)
summaryFs:SetPoint("TOPRIGHT", -12, -9)
summaryFs:SetJustifyH("LEFT")
local sFont, _, sFlags = summaryFs:GetFont()
if sFont then summaryFs:SetFont(sFont, 15, sFlags or "") end

local presetsBtn = createFlatButton(footerBox, 118, 24, "Presets / Lists ▾", C.blue)
presetsBtn:SetPoint("BOTTOMLEFT", 10, 8)

local saveNameBox = createFlatEditBox(footerBox, 150, 24, false)
saveNameBox:SetPoint("LEFT", presetsBtn, "RIGHT", 12, 0)

local saveListBtn = createFlatButton(footerBox, 78, 24, "Save List")
saveListBtn:SetPoint("LEFT", saveNameBox, "RIGHT", 6, 0)

local resetNeedBtn = createFlatButton(footerBox, 96, 24, "|cFFF59E0BReset Needs|r")
resetNeedBtn:SetPoint("BOTTOMRIGHT", -10, 8)
resetNeedBtn:SetScript("OnClick", function() DF.resetChecklistToDefaults(false) end)

saveListBtn:SetScript("OnClick", function()
  local typed = DF.trim(saveNameBox:GetText())
  if typed == "" then typed = (UnitName and UnitName("player") or "Custom") .. " List"; saveNameBox:SetText(typed) end
  DF.saveCurrentConsumeList(typed)
  saveNameBox:ClearFocus()
end)

-- Presets Flyout Menu (replaces 4 stacked bottom bars)
local presetMenu = CreateFrame("Frame", "DFPresetMenu", UIParent, "BackdropTemplate")
presetMenu:SetSize(250, 340)
presetMenu:SetFrameStrata("FULLSCREEN_DIALOG")
presetMenu:SetClampedToScreen(true)
applyFlat(presetMenu, C.panel, C.blue)
presetMenu:Hide()

local presetScroll = CreateFrame("ScrollFrame", "DFPresetScroll", presetMenu, "UIPanelScrollFrameTemplate")
presetScroll:SetPoint("TOPLEFT", 6, -6)
presetScroll:SetPoint("BOTTOMRIGHT", -24, 6)
local presetChild = CreateFrame("Frame", nil, presetScroll)
presetChild:SetSize(214, 400)
presetScroll:SetScrollChild(presetChild)
local presetMenuItems = {}

local function rebuildPresetMenu()
  for _, w in ipairs(presetMenuItems) do w:Hide() end
  local y, idx = 0, 0
  local function addHeader(text)
    idx = idx + 1
    local h = presetMenuItems[idx]
    if not h or not h._isHdr then
      h = presetChild:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
      h._isHdr = true
      presetMenuItems[idx] = h
    end
    h:ClearAllPoints(); h:SetPoint("TOPLEFT", 4, -y); h:SetWidth(206); h:SetJustifyH("LEFT")
    h:SetText("|cFFF59E0B" .. text .. "|r"); h:Show()
    y = y + 18
  end
  local function addOption(label, onClick, onDelete)
    idx = idx + 1
    local row = presetMenuItems[idx]
    if not row or row._isHdr then
      row = CreateFrame("Frame", nil, presetChild)
      row:SetSize(210, 22)
      row.btn = createFlatButton(row, 210, 20, "")
      row.btn:SetPoint("LEFT", 0, 0)
      row.btn.text:ClearAllPoints(); row.btn.text:SetPoint("LEFT", 8, 0)
      row.del = createFlatButton(row, 20, 20, "|cFFEF4444×|r")
      row.del:SetPoint("RIGHT", 0, 0)
      presetMenuItems[idx] = row
    end
    row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -y)
    row.btn:SetWidth(onDelete and 186 or 210)
    row.btn:SetText(label)
    row.btn:SetScript("OnClick", function() onClick(); presetMenu:Hide() end)
    if onDelete then
      row.del:Show()
      row.del:SetScript("OnClick", function() onDelete(); rebuildPresetMenu() end)
    else
      row.del:Hide()
    end
    row:Show()
    y = y + 23
  end

  -- Saved Lists
  DF.ensureSavedLists()
  local savedNames = {}
  for k in pairs(ConsumesPersonalDB.savedLists or {}) do savedNames[#savedNames + 1] = k end
  table.sort(savedNames)
  if #savedNames > 0 then
    addHeader("SAVED LISTS")
    for _, n in ipairs(savedNames) do
      local cap = n
      addOption(cap, function() DF.loadNamedConsumeList(cap); saveNameBox:SetText(cap) end, function() DF.deleteNamedConsumeList(cap) end)
    end
    y = y + 6
  end

  -- Role Presets
  addHeader("ROLE PRESETS")
  addOption("|cFF10B981Healer Raid Preset|r", function() DF.applyRolePreset("Healer") end)
  addOption("|cFF60A5FATank Raid Preset|r", function() DF.applyRolePreset("Tank") end)
  y = y + 6

  -- Current Class Specs
  local charObj = DF.ensureDB()
  local mySpecs = DF.CLASS_SPEC_PRESETS[charObj.cls]
  if mySpecs and #mySpecs > 0 then
    addHeader(string.upper(charObj.cls) .. " SPECS")
    for sIdx, sp in ipairs(mySpecs) do
      local cIdx = sIdx
      addOption(DF.colorizeClass(charObj.cls, sp.spec), function() DF.applySpecPreset(charObj.cls, cIdx) end)
    end
    y = y + 6
  end

  -- All Classes
  addHeader("ALL CLASS PRESETS")
  for _, clsName in ipairs(DF.CLASSES) do
    local capCls = clsName
    addOption(DF.colorizeClass(capCls, capCls), function() DF.applyClassPreset(capCls) end)
  end

  presetChild:SetHeight(math.max(200, y + 8))
end

presetsBtn:SetScript("OnClick", function(self)
  if presetMenu:IsShown() then
    presetMenu:Hide()
  else
    rebuildPresetMenu()
    presetMenu:ClearAllPoints()
    presetMenu:SetPoint("BOTTOMLEFT", self, "TOPLEFT", 0, 4)
    presetMenu:Show()
  end
end)

-- Checklist Rows
local checklistRows, checklistCatHeaders = {}, {}
refreshChecklistTab = function()
  local charObj = DF.ensureDB()
  for _, r in ipairs(checklistRows) do r:Hide() end
  for _, h in ipairs(checklistCatHeaders) do h:Hide() end

  local totalBuyDeficit, totalCraftDeficit, totalBestDeficit = 0, 0, 0
  local y, rowIdx, hdrIdx = 0, 0, 0

  for _, catName in ipairs(DF.CATEGORY_ORDER) do
    local matchedItems = {}
    for _, item in ipairs(DF.CONSUME_CATALOG) do
      if item.category == catName and charObj.selected[item.name] then
        matchedItems[#matchedItems + 1] = item
      end
    end
    if #matchedItems > 0 then
      hdrIdx = hdrIdx + 1
      local catHdr = checklistCatHeaders[hdrIdx]
      if not catHdr then
        catHdr = CreateFrame("Button", nil, checkChild)
        catHdr:SetSize(916, 22)
        catHdr.bg = catHdr:CreateTexture(nil, "BACKGROUND")
        catHdr.bg:SetAllPoints(true)
        catHdr.bg:SetColorTexture(0.10, 0.14, 0.21, 0.85)
        catHdr.fs = catHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        catHdr.fs:SetPoint("LEFT", 8, 0)
        checklistCatHeaders[hdrIdx] = catHdr
      end
      local isCollapsed = checklistCollapsed[catName] and true or false
      local arrowTag = isCollapsed and "|cFFF59E0B▸|r " or "|cFF60A5FA▾|r "
      catHdr:ClearAllPoints(); catHdr:SetPoint("TOPLEFT", 0, -y)
      catHdr.fs:SetText(arrowTag .. "|cFF60A5FA" .. catName .. "|r  |cFF94A3B8(" .. #matchedItems .. ")|r")
      local capCat = catName
      catHdr:SetScript("OnClick", function() checklistCollapsed[capCat] = not checklistCollapsed[capCat]; refreshChecklistTab() end)
      catHdr:Show(); y = y + 24

      for _, item in ipairs(matchedItems) do
        local have = DF.getAccountItemCount(item.name)
        local need = tonumber(charObj.needs[item.name]) or item.defaultNeed or 10
        local deficit = math.max(0, need - have)
        local buyEach = DF.getBuyCostEach(item)
        local craftEach = DF.getCraftCostEach(item)
        local canCraft = DF.canAnyCharacterCraft(item)
        local buyDefCost = deficit * buyEach
        local craftDefCost = craftEach and (deficit * craftEach) or buyDefCost
        totalBuyDeficit = totalBuyDeficit + buyDefCost
        totalCraftDeficit = totalCraftDeficit + (craftEach and craftDefCost or buyDefCost)

        local bestDisplay
        if deficit == 0 then
          bestDisplay = "|cFF10B981Ready|r"
        elseif craftEach and craftEach < buyEach then
          totalBestDeficit = totalBestDeficit + craftDefCost
          bestDisplay = string.format("|cFF10B981Craft|r saves %.2fg (%.2fg)", buyDefCost - craftDefCost, craftDefCost)
        else
          totalBestDeficit = totalBestDeficit + buyDefCost
          bestDisplay = string.format("|cFFF59E0BBuy AH|r (%.2fg)", buyDefCost)
        end

        if not isCollapsed then
          rowIdx = rowIdx + 1
          local row = checklistRows[rowIdx]
          if not row then
            row = CreateFrame("Frame", nil, checkChild); row:SetSize(916, 25)
            row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints(true)
            row.nameBtn = CreateFrame("Button", nil, row); row.nameBtn:SetPoint("LEFT", 8, 0); row.nameBtn:SetSize(210, 22)
            row.nameFs = row.nameBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.nameFs:SetAllPoints(true); row.nameFs:SetJustifyH("LEFT")
            row.haveFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.haveFs:SetPoint("LEFT", 222, 0); row.haveFs:SetWidth(42); row.haveFs:SetJustifyH("CENTER")
            row.needBox = createFlatEditBox(row, 44, 20, true); row.needBox:SetPoint("LEFT", 270, 0)
            row.buyFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.buyFs:SetPoint("LEFT", 322, 0); row.buyFs:SetWidth(125); row.buyFs:SetJustifyH("RIGHT")
            row.craftFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.craftFs:SetPoint("LEFT", 454, 0); row.craftFs:SetWidth(125); row.craftFs:SetJustifyH("RIGHT")
            row.bestFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.bestFs:SetPoint("LEFT", 594, 0); row.bestFs:SetWidth(210); row.bestFs:SetJustifyH("LEFT")
            row.recipeBtn = CreateFrame("Button", nil, row); row.recipeBtn:SetPoint("LEFT", 810, 0); row.recipeBtn:SetSize(90, 20)
            row.recipeFs = row.recipeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.recipeFs:SetAllPoints(true); row.recipeFs:SetJustifyH("CENTER")
            checklistRows[rowIdx] = row
          end

          row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -y)
          local bgC = ((rowIdx % 2) == 0) and C.rowEven or C.rowOdd
          row.bg:SetColorTexture(bgC[1], bgC[2], bgC[3], bgC[4])

          row.nameFs:SetText(item.name)
          local capName, capDef = item.name, deficit
          row.nameBtn:SetScript("OnClick", function()
            if DF.UI.ShowAH then DF.UI.ShowAH() end
            DF.populateAHForItem(capName, capDef)
          end)
          row.haveFs:SetText(deficit == 0 and ("|cFF10B981" .. have .. "|r") or tostring(have))
          row.needBox:SetText(tostring(need))
          local capItemName = item.name
          row.needBox:SetScript("OnEnterPressed", function(self)
            charObj.needs[capItemName] = tonumber(self:GetText()) or 0
            self:ClearFocus(); refreshChecklistTab()
          end)
          row.buyFs:SetText(string.format("%.2fg |cFF8B95A5(%.1fg)|r", buyEach, buyDefCost))
          row.craftFs:SetText(craftEach and string.format("|cFF10B981%.2fg|r |cFF8B95A5(%.1fg)|r", craftEach, craftDefCost) or "|cFF64748B—|r")
          row.bestFs:SetText(bestDisplay)
          row.recipeFs:SetText(item.craftable and (canCraft and "|cFF10B981Learned|r" or "|cFFEF4444Missing|r") or "|cFF64748BN/A|r")
          local capRecipeItem = item
          row.recipeBtn:SetScript("OnClick", function()
            if not capRecipeItem.craftable then return end
            local curChar = DF.ensureDB()
            curChar.knownRecipes = curChar.knownRecipes or {}
            local rk = DF.lowerKey(capRecipeItem.name)
            if DF.canAnyCharacterCraft(capRecipeItem) then
              curChar.knownRecipes[rk] = nil; curChar.knownRecipes[capRecipeItem.name] = nil
            else
              curChar.knownRecipes[rk] = capRecipeItem.profession or "Profession"
            end
            DF.UI.RefreshVisible()
          end)
          row:Show(); y = y + 26
        end
      end
      y = y + 4
    end
  end

  checkChild:SetHeight(math.max(260, y + 12))
  summaryFs:SetText(string.format(
    "Deficit Cost  —  Buy All AH: |cFFF59E0B%.2fg|r   •   Craft All: |cFF60A5FA%.2fg|r   •   Best Mix: |cFF10B981%.2fg|r",
    totalBuyDeficit, totalCraftDeficit, totalBestDeficit
  ))
end

-- ============================================================================
-- TAB 2: SELECT CONSUMES (CATALOG)
-- ============================================================================
local catSearchBox = createFlatEditBox(catalogPanel, 220, 24, false)
catSearchBox:SetPoint("TOPLEFT", 0, -4)
local catSearchHint = catSearchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
catSearchHint:SetPoint("LEFT", 8, 0); catSearchHint:SetText("Search consumes...")

local selectAllBtn = createFlatButton(catalogPanel, 90, 24, "Select All")
selectAllBtn:SetPoint("LEFT", catSearchBox, "RIGHT", 8, 0)
local clearAllBtn = createFlatButton(catalogPanel, 90, 24, "Uncheck All")
clearAllBtn:SetPoint("LEFT", selectAllBtn, "RIGHT", 6, 0)
local expandAllCatBtn = createFlatButton(catalogPanel, 86, 24, "Expand All")
expandAllCatBtn:SetPoint("LEFT", clearAllBtn, "RIGHT", 12, 0)
local collapseAllCatBtn = createFlatButton(catalogPanel, 90, 24, "Collapse All")
collapseAllCatBtn:SetPoint("LEFT", expandAllCatBtn, "RIGHT", 6, 0)

local catScroll = CreateFrame("ScrollFrame", "DFCatalogScroll", catalogPanel, "UIPanelScrollFrameTemplate")
catScroll:SetPoint("TOPLEFT", 0, -34); catScroll:SetPoint("BOTTOMRIGHT", -24, 4)
catScroll:SetClipsChildren(true); catScroll:EnableMouseWheel(true)
catScroll:SetScript("OnMouseWheel", function(self, delta)
  local cur = self:GetVerticalScroll(); local maxS = math.max(0, self:GetVerticalScrollRange())
  self:SetVerticalScroll(math.max(0, math.min(maxS, cur - (delta * 36))))
end)

local catChild = CreateFrame("Frame", nil, catScroll); catChild:SetSize(920, 1200); catScroll:SetScrollChild(catChild)
local catalogRows, catalogCatHeaders = {}, {}

refreshCatalogTab = function()
  local charObj = DF.ensureDB()
  local rawFilter = catSearchBox:GetText() or ""
  catSearchHint:SetShown(rawFilter == "")
  local filter = DF.lowerKey(rawFilter)
  for _, r in ipairs(catalogRows) do r:Hide() end
  for _, h in ipairs(catalogCatHeaders) do h:Hide() end

  local y, rowIdx, hdrIdx = 0, 0, 0
  for _, catName in ipairs(DF.CATEGORY_ORDER) do
    local matched = {}
    for _, item in ipairs(DF.CONSUME_CATALOG) do
      if item.category == catName and (filter == "" or string.find(DF.lowerKey(item.name), filter, 1, true) or string.find(DF.lowerKey(item.category), filter, 1, true)) then
        matched[#matched + 1] = item
      end
    end
    if #matched > 0 then
      hdrIdx = hdrIdx + 1
      local hdr = catalogCatHeaders[hdrIdx]
      if not hdr then
        hdr = CreateFrame("Button", nil, catChild); hdr:SetSize(916, 22)
        hdr.bg = hdr:CreateTexture(nil, "BACKGROUND"); hdr.bg:SetAllPoints(true); hdr.bg:SetColorTexture(0.10, 0.14, 0.21, 0.85)
        hdr.fs = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); hdr.fs:SetPoint("LEFT", 8, 0)
        catalogCatHeaders[hdrIdx] = hdr
      end
      local isCollapsed = (filter == "") and (catalogCollapsed[catName] and true or false)
      local arrowTag = isCollapsed and "|cFFF59E0B▸|r " or "|cFF60A5FA▾|r "
      local selInCat = 0
      for _, it in ipairs(matched) do if charObj.selected[it.name] then selInCat = selInCat + 1 end end
      hdr:ClearAllPoints(); hdr:SetPoint("TOPLEFT", 0, -y)
      hdr.fs:SetText(string.format("%s|cFF60A5FA%s|r  |cFF94A3B8(%d/%d selected)|r", arrowTag, catName, selInCat, #matched))
      local capCat = catName
      hdr:SetScript("OnClick", function() catalogCollapsed[capCat] = not catalogCollapsed[capCat]; refreshCatalogTab() end)
      hdr:Show(); y = y + 24

      if not isCollapsed then
        for _, item in ipairs(matched) do
          rowIdx = rowIdx + 1
          local row = catalogRows[rowIdx]
          if not row then
            row = CreateFrame("Frame", nil, catChild); row:SetSize(916, 24)
            row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints(true)
            row.cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate"); row.cb:SetSize(22, 22); row.cb:SetPoint("LEFT", 6, 0)
            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.label:SetPoint("LEFT", 34, 0); row.label:SetWidth(260); row.label:SetJustifyH("LEFT")
            row.meta = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.meta:SetPoint("LEFT", 300, 0); row.meta:SetWidth(600); row.meta:SetJustifyH("LEFT"); row.meta:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
            catalogRows[rowIdx] = row
          end
          row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -y)
          local bgC = ((rowIdx % 2) == 0) and C.rowEven or C.rowOdd
          row.bg:SetColorTexture(bgC[1], bgC[2], bgC[3], bgC[4])
          row.cb:SetChecked(charObj.selected[item.name] and true or false)
          local capName = item.name
          row.cb:SetScript("OnClick", function(self) charObj.selected[capName] = self:GetChecked() and true or false end)
          row.label:SetText(item.name)
          local craftCost, buyCost = DF.getCraftCostEach(item), DF.getBuyCostEach(item)
          row.meta:SetText(item.craftable and (item.profession .. string.format("  •  AH %.2fg  |  Craft %.2fg", buyCost, craftCost or 0)) or string.format("AH / Vendor  •  %.2fg", buyCost))
          row:Show(); y = y + 25
        end
      end
      y = y + 4
    end
  end
  catChild:SetHeight(math.max(260, y + 12))
end

catSearchBox:SetScript("OnTextChanged", function() refreshCatalogTab() end)
selectAllBtn:SetScript("OnClick", function() local c = DF.ensureDB(); for _, it in ipairs(DF.CONSUME_CATALOG) do c.selected[it.name] = true end; refreshCatalogTab() end)
clearAllBtn:SetScript("OnClick", function() local c = DF.ensureDB(); for _, it in ipairs(DF.CONSUME_CATALOG) do c.selected[it.name] = false end; refreshCatalogTab() end)
expandAllCatBtn:SetScript("OnClick", function() for _, cn in ipairs(DF.CATEGORY_ORDER) do catalogCollapsed[cn] = false end; refreshCatalogTab() end)
collapseAllCatBtn:SetScript("OnClick", function() for _, cn in ipairs(DF.CATEGORY_ORDER) do catalogCollapsed[cn] = true end; refreshCatalogTab() end)

-- ============================================================================
-- TAB 3: REAGENTS
-- ============================================================================
local regTopBar = CreateFrame("Frame", nil, reagentsPanel)
regTopBar:SetPoint("TOPLEFT", 0, -2); regTopBar:SetPoint("TOPRIGHT", 0, -2); regTopBar:SetHeight(24)

local regHdr = regTopBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
regHdr:SetPoint("LEFT", 4, 0)
regHdr:SetText("Missing crafting materials across all synced characters:")

local regModeToggle = createFlatButton(regTopBar, 148, 22, "Mode: Best Mix", C.green)
regModeToggle:SetPoint("RIGHT", 0, 0)
regModeToggle:SetScript("OnClick", function()
  DF.setBuyMode(DF.isLearnedOnlyMode() and "bestmix" or "learned")
end)

local regColHdr = CreateFrame("Frame", nil, reagentsPanel)
regColHdr:SetPoint("TOPLEFT", 0, -28); regColHdr:SetPoint("TOPRIGHT", -22, -28); regColHdr:SetHeight(20)
local regHdrLine = regColHdr:CreateTexture(nil, "ARTWORK"); regHdrLine:SetColorTexture(C.border[1], C.border[2], C.border[3], 1); regHdrLine:SetHeight(1); regHdrLine:SetPoint("BOTTOMLEFT", 0, 0); regHdrLine:SetPoint("BOTTOMRIGHT", 0, 0)
makeCol(regColHdr, "REAGENT", 8, 240, "LEFT")
makeCol(regColHdr, "HAVE", 254, 60, "CENTER")
makeCol(regColHdr, "NEED", 320, 60, "CENTER")
makeCol(regColHdr, "SHORT", 386, 60, "CENTER")
makeCol(regColHdr, "EST. COST", 456, 110, "RIGHT")

local regScroll = CreateFrame("ScrollFrame", "DFReagentScroll", reagentsPanel, "UIPanelScrollFrameTemplate")
regScroll:SetPoint("TOPLEFT", 0, -50); regScroll:SetPoint("BOTTOMRIGHT", -24, 34); regScroll:SetClipsChildren(true)
local regChild = CreateFrame("Frame", nil, regScroll); regChild:SetSize(900, 380); regScroll:SetScrollChild(regChild)
local regTotalFs = reagentsPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); regTotalFs:SetPoint("BOTTOMLEFT", 6, 8)

local regRows = {}
refreshReagentsTab = function()
  for _, r in ipairs(regRows) do r:Hide() end
  local missingList = DF.computeReagentDeficits()
  if #missingList == 0 then
    regTotalFs:SetText("|cFF10B981All crafting reagents covered!|r (Or buying finished consumes is cheaper.)")
    return
  end
  local totalRegCost, y = 0, 0
  for idx, r in ipairs(missingList) do
    totalRegCost = totalRegCost + r.cost
    local row = regRows[idx]
    if not row then
      row = CreateFrame("Frame", nil, regChild); row:SetSize(900, 23)
      row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints(true)
      row.nameFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.nameFs:SetPoint("LEFT", 8, 0); row.nameFs:SetWidth(240); row.nameFs:SetJustifyH("LEFT")
      row.haveFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.haveFs:SetPoint("LEFT", 254, 0); row.haveFs:SetWidth(60); row.haveFs:SetJustifyH("CENTER")
      row.needFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.needFs:SetPoint("LEFT", 320, 0); row.needFs:SetWidth(60); row.needFs:SetJustifyH("CENTER")
      row.shortFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.shortFs:SetPoint("LEFT", 386, 0); row.shortFs:SetWidth(60); row.shortFs:SetJustifyH("CENTER")
      row.costFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.costFs:SetPoint("LEFT", 456, 0); row.costFs:SetWidth(110); row.costFs:SetJustifyH("RIGHT")
      regRows[idx] = row
    end
    row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -y)
    local bgC = ((idx % 2) == 0) and C.rowEven or C.rowOdd
    row.bg:SetColorTexture(bgC[1], bgC[2], bgC[3], bgC[4])
    row.nameFs:SetText("|cFF60A5FA" .. r.name .. "|r"); row.haveFs:SetText(tostring(r.have)); row.needFs:SetText(tostring(r.need))
    row.shortFs:SetText("|cFFF59E0B" .. r.short .. "|r"); row.costFs:SetText(string.format("%.2fg", r.cost))
    row:Show(); y = y + 24
  end
  regChild:SetHeight(math.max(240, y + 10))
  regTotalFs:SetText(string.format("Total Missing Reagents: |cFF10B981%.2fg|r", totalRegCost))
end

-- ============================================================================
-- TAB 4: CHARACTERS
-- ============================================================================
local charsFs = charsPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
charsFs:SetPoint("TOPLEFT", 8, -8); charsFs:SetPoint("BOTTOMRIGHT", -8, 8)
charsFs:SetJustifyH("LEFT"); charsFs:SetJustifyV("TOP")

refreshCharsTab = function()
  DF.ensureDB()
  local lines = { "|cFF60A5FASynced Characters (Bags, Bank & Professions)|r", "" }
  for ck, c in pairs(ConsumesPersonalDB.characters or {}) do
    local label = c.displayName or c.name or ck
    if c.cls and not string.find(label, c.cls, 1, true) then label = label .. " (" .. c.cls .. ")" end
    local profList = {}
    for pName, pInfo in pairs(c.professions or {}) do
      profList[#profList + 1] = string.format("%s (%d/%d)", pName, pInfo.rank or 0, pInfo.maxRank or 300)
    end
    lines[#lines + 1] = "  • " .. DF.colorizeClass(c.cls or "Priest", label) .. " — " .. (#profList > 0 and table.concat(profList, ", ") or "|cFF8B95A5Open a profession window to record recipes|r")
  end
  charsFs:SetText(table.concat(lines, "\n"))
end

-- Tab Switching
local function showTab(which)
  presetMenu:Hide()
  checklistPanel:Hide(); catalogPanel:Hide(); reagentsPanel:Hide(); charsPanel:Hide()
  tabChecklist:SetActive(which == "checklist")
  tabCatalog:SetActive(which == "catalog")
  tabReagents:SetActive(which == "reagents")
  tabChars:SetActive(which == "chars")
  if which == "checklist" then refreshChecklistTab(); checklistPanel:Show()
  elseif which == "catalog" then refreshCatalogTab(); catalogPanel:Show()
  elseif which == "reagents" then updateModeToggles(); refreshReagentsTab(); reagentsPanel:Show()
  elseif which == "chars" then refreshCharsTab(); charsPanel:Show() end
end

tabChecklist:SetScript("OnClick", function() showTab("checklist") end)
tabCatalog:SetScript("OnClick", function() showTab("catalog") end)
tabReagents:SetScript("OnClick", function() showTab("reagents") end)
tabChars:SetScript("OnClick", function() showTab("chars") end)

-- ============================================================================
-- QUICK BUY COMPANION (AH)
-- ============================================================================
local ahQuickFrame = CreateFrame("Frame", "DiamondsForeverAHFrame", UIParent, "BackdropTemplate")
ahQuickFrame:SetSize(356, 460)
ahQuickFrame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 18, 120)
ahQuickFrame:SetFrameStrata("DIALOG"); ahQuickFrame:SetToplevel(true); ahQuickFrame:SetFrameLevel(50)
ahQuickFrame:SetMovable(true); ahQuickFrame:EnableMouse(true); ahQuickFrame:RegisterForDrag("LeftButton")
ahQuickFrame:SetScript("OnDragStart", ahQuickFrame.StartMoving); ahQuickFrame:SetScript("OnDragStop", ahQuickFrame.StopMovingOrSizing)
ahQuickFrame:SetClipsChildren(true)
applyFlat(ahQuickFrame, C.bg, C.blue)
ahQuickFrame:Hide()

local ahHdr = CreateFrame("Frame", nil, ahQuickFrame, "BackdropTemplate")
ahHdr:SetPoint("TOPLEFT", 1, -1); ahHdr:SetPoint("TOPRIGHT", -1, -1); ahHdr:SetHeight(32)
applyFlat(ahHdr, C.panel, C.border)

local ahTitleFs = ahHdr:CreateFontString(nil, "OVERLAY", "GameFontNormal")
ahTitleFs:SetPoint("LEFT", 10, 0); ahTitleFs:SetText("|cFF60A5FAQuick Buy|r")

local ahCloseBtn = createFlatButton(ahHdr, 22, 22, "|cFF94A3B8×|r")
ahCloseBtn:SetPoint("RIGHT", -6, 0); ahCloseBtn:SetScript("OnClick", function() ahQuickFrame:Hide() end)

local ahSyncBtn = createFlatButton(ahQuickFrame, 162, 24, "Sync AH (Shift: All)")
ahSyncBtn:SetPoint("TOPLEFT", 10, -40)
ahSyncBtn:SetScript("OnClick", function()
  pcall(DF.scanCharacterData)
  ahListOffset = 0
  pcall(refreshAHQuickList)
  if IsShiftKeyDown and IsShiftKeyDown() then DF.startAllConsumesAndReagentsAHScan()
  else DF.startTrackedAHScan() end
end)

local ahModeToggle = createFlatButton(ahQuickFrame, 168, 24, "Mode: Best Mix", C.green)
ahModeToggle:SetPoint("LEFT", ahSyncBtn, "RIGHT", 6, 0)
ahModeToggle:SetScript("OnClick", function()
  DF.setBuyMode(DF.isLearnedOnlyMode() and "bestmix" or "learned")
end)

local ahStatusFs = ahQuickFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
ahStatusFs:SetPoint("TOPLEFT", 12, -72); ahStatusFs:SetWidth(332); ahStatusFs:SetJustifyH("LEFT")
ahStatusFs:SetTextColor(C.amber[1], C.amber[2], C.amber[3])
ahStatusFs:SetText("Click any item below to search & prefill qty in AH.")

local ahListBox = CreateFrame("Frame", nil, ahQuickFrame)
ahListBox:SetPoint("TOPLEFT", 10, -96); ahListBox:SetPoint("BOTTOMRIGHT", -10, 62)
ahListBox:SetClipsChildren(true); ahListBox:EnableMouseWheel(true)

local ahFooterFs = ahQuickFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
ahFooterFs:SetPoint("BOTTOMLEFT", 12, 42); ahFooterFs:SetWidth(332); ahFooterFs:SetJustifyH("LEFT")
ahFooterFs:SetTextColor(C.muted[1], C.muted[2], C.muted[3])

local ahBuyNowBtn = createFlatButton(ahQuickFrame, 336, 26, "Re-Search & Prefill Selected", C.blue)
ahBuyNowBtn:SetPoint("BOTTOM", 0, 10)
ahBuyNowBtn:Disable()
ahBuyNowBtn:SetScript("OnClick", function()
  if DF.queuedBuyTarget then DF.populateAHForItem(DF.queuedBuyTarget.name, DF.queuedBuyTarget.qty) end
end)

local ahQuickRows = {}
local MAX_VISIBLE_AH_ROWS = 11

refreshAHQuickList = function()
  local charObj = DF.ensureDB()
  for _, r in ipairs(ahQuickRows) do r:Hide() end

  local entries, seenBuy = {}, {}
  for _, item in ipairs(DF.CONSUME_CATALOG) do
    if charObj.selected and charObj.selected[item.name] then
      local have = DF.getAccountItemCount(item.name)
      local need = tonumber(charObj.needs[item.name]) or item.defaultNeed or 10
      local buyName = DF.resolveAHBuyName(item.name)
      local bought = math.max(DF.getSessionPurchased(item.name), DF.getSessionPurchased(buyName))
      local deficit = math.max(0, need - have - bought)
      if deficit > 0 then
        local buyEach = DF.getBuyCostEach(item)
        local craftEach = DF.getCraftCostEach(item)
        local craftCheaper = item.craftable and (#DF.getEffectiveReagents(item) > 0) and craftEach and (craftEach < buyEach)
        local queueAsBuy = DF.isLearnedOnlyMode() and (not (craftCheaper and DF.canAnyCharacterCraft(item))) or (not DF.shouldCraftItem(item))
        if queueAsBuy then
          seenBuy[DF.lowerKey(item.name)] = true
          entries[#entries + 1] = { kind = "Buy", name = buyName, qty = deficit, price = buyEach }
        end
      end
    end
  end

  for _, mat in ipairs(DF.computeReagentDeficits()) do
    local remShort = math.max(0, (tonumber(mat.short) or 0) - DF.getSessionPurchased(mat.name))
    if remShort > 0 and not seenBuy[DF.lowerKey(mat.name)] then
      local unitP = tonumber(ConsumesPersonalDB.prices[mat.name]) or tonumber(DF.DEFAULT_PRICES[mat.name]) or 0
      entries[#entries + 1] = { kind = "Mat", name = mat.name, qty = remShort, price = unitP }
    end
  end

  if #entries == 0 then
    ahStatusFs:SetText("|cFF10B981All tracked consumes & mats are covered!|r")
    ahFooterFs:SetText("0 items needed  •  Est. Total: |cFF10B9810.00g|r")
    return
  end

  for _, e in ipairs(entries) do e.totalCost = (tonumber(e.qty) or 1) * (tonumber(e.price) or 0) end
  table.sort(entries, function(a, b)
    if a.totalCost ~= b.totalCost then return a.totalCost < b.totalCost end
    return tostring(a.name) < tostring(b.name)
  end)

  local maxOff = math.max(0, #entries - MAX_VISIBLE_AH_ROWS)
  ahListOffset = math.max(0, math.min(maxOff, ahListOffset))
  local grandTotal = 0
  for _, e in ipairs(entries) do grandTotal = grandTotal + e.totalCost end
  local firstIdx, lastIdx = 1 + ahListOffset, math.min(#entries, ahListOffset + MAX_VISIBLE_AH_ROWS)
  ahFooterFs:SetText(string.format("%d-%d of %d (scroll)  •  Est. Total: |cFF10B981%.2fg|r", firstIdx, lastIdx, #entries, grandTotal))

  local y, shown = 0, 0
  for i = firstIdx, lastIdx do
    shown = shown + 1
    local e = entries[i]
    local row = ahQuickRows[shown]
    if not row then
      row = CreateFrame("Button", nil, ahListBox)
      row:SetSize(336, 25)
      row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints(true)
      row.leftFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.leftFs:SetPoint("LEFT", 8, 0); row.leftFs:SetWidth(245); row.leftFs:SetJustifyH("LEFT")
      row.rightFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.rightFs:SetPoint("RIGHT", -8, 0); row.rightFs:SetWidth(75); row.rightFs:SetJustifyH("RIGHT")
      row:SetScript("OnEnter", function(self) self.bg:SetColorTexture(C.rowHover[1], C.rowHover[2], C.rowHover[3], C.rowHover[4]) end)
      row:SetScript("OnLeave", function(self) local b = self._bg; self.bg:SetColorTexture(b[1], b[2], b[3], b[4]) end)
      ahQuickRows[shown] = row
    end
    row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -y)
    row._bg = ((shown % 2) == 0) and C.rowEven or C.rowOdd
    row.bg:SetColorTexture(row._bg[1], row._bg[2], row._bg[3], row._bg[4])
    local tag = (e.kind == "Mat") and "|cFF60A5FA[Mat]|r " or "|cFFF59E0B[Buy]|r "
    row.leftFs:SetText(string.format("%s%s |cFF94A3B8x%d|r", tag, e.name, e.qty))
    row.rightFs:SetText(string.format("|cFF10B981%.2fg|r", e.totalCost))
    local capName, capQty = e.name, e.qty
    row:SetScript("OnClick", function() DF.populateAHForItem(capName, capQty) end)
    row:Show(); y = y + 26
  end

  ahListBox:SetScript("OnMouseWheel", function(self, delta)
    ahListOffset = (delta > 0) and math.max(0, ahListOffset - 1) or math.min(maxOff, ahListOffset + 1)
    refreshAHQuickList()
  end)
end

-- ============================================================================
-- QUICK CRAFT COMPANION (PROFESSIONS)
-- ============================================================================
local craftFrame = CreateFrame("Frame", "DiamondsForeverCraftFrame", UIParent, "BackdropTemplate")
craftFrame:SetSize(356, 440)
craftFrame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 384, 120)
craftFrame:SetFrameStrata("DIALOG"); craftFrame:SetToplevel(true); craftFrame:SetFrameLevel(50)
craftFrame:SetMovable(true); craftFrame:EnableMouse(true); craftFrame:RegisterForDrag("LeftButton")
craftFrame:SetScript("OnDragStart", craftFrame.StartMoving); craftFrame:SetScript("OnDragStop", craftFrame.StopMovingOrSizing)
craftFrame:SetClipsChildren(true)
applyFlat(craftFrame, C.bg, C.green)
craftFrame:Hide()

local craftHdr = CreateFrame("Frame", nil, craftFrame, "BackdropTemplate")
craftHdr:SetPoint("TOPLEFT", 1, -1); craftHdr:SetPoint("TOPRIGHT", -1, -1); craftHdr:SetHeight(32)
applyFlat(craftHdr, C.panel, C.border)

local craftTitleFs = craftHdr:CreateFontString(nil, "OVERLAY", "GameFontNormal")
craftTitleFs:SetPoint("LEFT", 10, 0); craftTitleFs:SetText("|cFF10B981Quick Craft|r")

local craftCloseBtn = createFlatButton(craftHdr, 22, 22, "|cFF94A3B8×|r")
craftCloseBtn:SetPoint("RIGHT", -6, 0); craftCloseBtn:SetScript("OnClick", function() craftFrame:Hide() end)

local craftRescanBtn = createFlatButton(craftFrame, 336, 24, "Rescan Profs & Bags")
craftRescanBtn:SetPoint("TOPLEFT", 10, -40)
craftRescanBtn:SetScript("OnClick", function()
  pcall(DF.scanCharacterData); craftListOffset = 0; pcall(refreshCraftCompanionList)
end)

local craftStatusFs = craftFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
craftStatusFs:SetPoint("TOPLEFT", 12, -72); craftStatusFs:SetWidth(332); craftStatusFs:SetJustifyH("LEFT")
craftStatusFs:SetTextColor(C.green[1], C.green[2], C.green[3])
craftStatusFs:SetText("Open Alchemy, Cooking, BS, or Eng, then click an item.")

local craftListBox = CreateFrame("Frame", nil, craftFrame)
craftListBox:SetPoint("TOPLEFT", 10, -96); craftListBox:SetPoint("BOTTOMRIGHT", -10, 62)
craftListBox:SetClipsChildren(true); craftListBox:EnableMouseWheel(true)

local craftFooterFs = craftFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
craftFooterFs:SetPoint("BOTTOMLEFT", 12, 42); craftFooterFs:SetWidth(332); craftFooterFs:SetJustifyH("LEFT")
craftFooterFs:SetTextColor(C.muted[1], C.muted[2], C.muted[3])

local craftSelectedBtn = createFlatButton(craftFrame, 336, 26, "Craft Selected Consume", C.green)
craftSelectedBtn:SetPoint("BOTTOM", 0, 10)
craftSelectedBtn:Disable()
craftSelectedBtn:SetScript("OnClick", function()
  if DF.queuedCraftTarget then DF.craftSingleConsume(DF.queuedCraftTarget.name, DF.queuedCraftTarget.qty) end
end)

local craftRows = {}
local MAX_VISIBLE_CRAFT_ROWS = 10

refreshCraftCompanionList = function()
  local charObj = DF.ensureDB()
  local activeProf = DF.getActiveTradeSkillName()
  for _, r in ipairs(craftRows) do r:Hide() end
  craftTitleFs:SetText(activeProf and ("|cFF10B981" .. activeProf .. " — Quick Craft|r") or "|cFF10B981Quick Craft|r")

  local entries = {}
  for _, item in ipairs(DF.CONSUME_CATALOG) do
    if charObj.selected and charObj.selected[item.name] and item.craftable then
      local have = DF.getAccountItemCount(item.name)
      local need = tonumber(charObj.needs[item.name]) or item.defaultNeed or 10
      local deficit = math.max(0, need - have)
      if deficit > 0 then
        local profMatch = (not activeProf) or (item.profession and DF.lowerKey(item.profession) == DF.lowerKey(activeProf))
        if profMatch and DF.canAnyCharacterCraft(item) then
          local buyEach = DF.getBuyCostEach(item)
          local craftEach = DF.getCraftCostEach(item) or buyEach
          entries[#entries + 1] = {
            name = item.name, profession = item.profession or "Craft",
            qty = deficit, totalCost = deficit * craftEach, savesGold = (craftEach < buyEach)
          }
        end
      end
    end
  end

  if #entries == 0 then
    craftStatusFs:SetText("|cFF10B981No learned craftable deficits left!|r")
    craftFooterFs:SetText("0 crafts needed  •  Craft Total: |cFF10B9810.00g|r")
    return
  end

  table.sort(entries, function(a, b)
    if a.savesGold ~= b.savesGold then return a.savesGold end
    if a.totalCost ~= b.totalCost then return a.totalCost < b.totalCost end
    return tostring(a.name) < tostring(b.name)
  end)

  local grandTotal = 0
  for _, e in ipairs(entries) do grandTotal = grandTotal + e.totalCost end
  local maxOff = math.max(0, #entries - MAX_VISIBLE_CRAFT_ROWS)
  craftListOffset = math.max(0, math.min(maxOff, craftListOffset))
  local firstIdx, lastIdx = 1 + craftListOffset, math.min(#entries, craftListOffset + MAX_VISIBLE_CRAFT_ROWS)
  craftFooterFs:SetText(string.format("%d-%d of %d (scroll)  •  Craft Total: |cFF10B981%.2fg|r", firstIdx, lastIdx, #entries, grandTotal))

  local y, shown = 0, 0
  for i = firstIdx, lastIdx do
    shown = shown + 1
    local e = entries[i]
    local row = craftRows[shown]
    if not row then
      row = CreateFrame("Button", nil, craftListBox)
      row:SetSize(336, 25)
      row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints(true)
      row.leftFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.leftFs:SetPoint("LEFT", 8, 0); row.leftFs:SetWidth(245); row.leftFs:SetJustifyH("LEFT")
      row.rightFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.rightFs:SetPoint("RIGHT", -8, 0); row.rightFs:SetWidth(75); row.rightFs:SetJustifyH("RIGHT")
      row:SetScript("OnEnter", function(self) self.bg:SetColorTexture(C.rowHover[1], C.rowHover[2], C.rowHover[3], C.rowHover[4]) end)
      row:SetScript("OnLeave", function(self) local b = self._bg; self.bg:SetColorTexture(b[1], b[2], b[3], b[4]) end)
      craftRows[shown] = row
    end
    row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -y)
    row._bg = ((shown % 2) == 0) and C.rowEven or C.rowOdd
    row.bg:SetColorTexture(row._bg[1], row._bg[2], row._bg[3], row._bg[4])
    row.leftFs:SetText(string.format("|cFF10B981[%s]|r %s |cFF94A3B8x%d|r", string.sub(e.profession, 1, 4), e.name, e.qty))
    row.rightFs:SetText(string.format("|cFF60A5FA%.2fg|r", e.totalCost))
    local capName, capQty = e.name, e.qty
    row:SetScript("OnClick", function()
      DF.queuedCraftTarget = { name = capName, qty = capQty }
      craftSelectedBtn:Enable()
      DF.craftSingleConsume(capName, capQty)
    end)
    row:Show(); y = y + 26
  end

  craftListBox:SetScript("OnMouseWheel", function(self, delta)
    craftListOffset = (delta > 0) and math.max(0, craftListOffset - 1) or math.min(maxOff, craftListOffset + 1)
    refreshCraftCompanionList()
  end)
end

-- ============================================================================
-- WIRE HEADER BUTTONS, PUBLIC UI HOOKS & SLASH COMMANDS
-- ============================================================================
updateModeToggles = function()
  local learned = DF.isLearnedOnlyMode()
  local txt = learned and "|cFFF59E0BMode: Learned Only|r" or "|cFF10B981Mode: Best Mix|r"
  ahModeToggle:SetText(txt)
  regModeToggle:SetText(txt)
end

scanBtn:SetScript("OnClick", function()
  DF.scanCharacterData()
  DEFAULT_CHAT_FRAME:AddMessage("|cFF10B981[Diamonds Forever]|r Scanned bags, professions & recipes.")
  DF.UI.RefreshVisible()
end)

quickBuyBtn:SetScript("OnClick", function()
  if ahQuickFrame:IsShown() then ahQuickFrame:Hide()
  else DF.UI.ShowAH() end
end)

quickCraftBtn:SetScript("OnClick", function()
  if craftFrame:IsShown() then craftFrame:Hide()
  else DF.UI.ShowCraft() end
end)

function DF.UI.SetAHStatus(txt) ahStatusFs:SetText(txt or "") end
function DF.UI.SetAHBuyEnabled(en) if en then ahBuyNowBtn:Enable() else ahBuyNowBtn:Disable() end end
function DF.UI.SetCraftStatus(txt) craftStatusFs:SetText(txt or "") end
function DF.UI.ShowAH() ahListOffset = 0; updateModeToggles(); pcall(refreshAHQuickList); ahQuickFrame:Show() end
function DF.UI.HideAH() ahQuickFrame:Hide() end
function DF.UI.RefreshAHIfShown() if ahQuickFrame:IsShown() then pcall(refreshAHQuickList) end end
function DF.UI.ShowCraft() craftListOffset = 0; pcall(refreshCraftCompanionList); craftFrame:Show() end
function DF.UI.HideCraft() craftFrame:Hide() end

function DF.UI.OnBuyModeChanged()
  ahListOffset = 0
  updateModeToggles()
  if ahQuickFrame:IsShown() then pcall(refreshAHQuickList) end
  if reagentsPanel:IsShown() then pcall(refreshReagentsTab) end
end

function DF.UI.OnPresetApplied(labelText, count)
  checkScroll:SetVerticalScroll(0)
  refreshChecklistTab()
  activePresetBadge:SetText(string.format("|cFF10B981Active: %s (%d)|r", labelText, count))
end

function DF.UI.RefreshVisible()
  if frame:IsShown() then
    if checklistPanel:IsShown() then pcall(refreshChecklistTab)
    elseif catalogPanel:IsShown() then pcall(refreshCatalogTab)
    elseif reagentsPanel:IsShown() then pcall(refreshReagentsTab)
    elseif charsPanel:IsShown() then pcall(refreshCharsTab) end
  end
  if ahQuickFrame:IsShown() then pcall(refreshAHQuickList) end
  if craftFrame:IsShown() then pcall(refreshCraftCompanionList) end
end

SLASH_DIAMONDSFOREVER1 = "/df"
SLASH_DIAMONDSFOREVER2 = "/diamondsforever"
SlashCmdList["DIAMONDSFOREVER"] = function()
  if frame:IsShown() then
    presetMenu:Hide()
    frame:Hide()
  else
    pcall(DF.ensureDB); pcall(DF.ensureSavedLists); pcall(DF.scanCharacterData)
    updateModeToggles()
    showTab("checklist")
    frame:ClearAllPoints(); frame:SetPoint("CENTER"); frame:Show()
  end
end
