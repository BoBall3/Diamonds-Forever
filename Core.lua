-- Core.lua — Database, bag/bank/profession scanning, deficit math, AH & Craft engine
local ADDON_NAME, DF = ...
DF.ADDON_NAME = ADDON_NAME
ConsumesPersonalDB = ConsumesPersonalDB or {}

-- State
DF.trackedScanQueue = {}
DF.isScanningTrackedAH = false
DF.scanCooldown = 0
DF.queuedBuyTarget = nil
DF.queuedCraftTarget = nil
DF.sessionAHListings = {}
DF.sessionPurchasedQty = {}
DF.pendingCommodityPurchase = nil
DF.lastPurchaseStamp = {}

-- Helpers
function DF.trim(s)
  return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function DF.stripWowCodes(s)
  local txt = tostring(s or "")
  txt = txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  txt = txt:gsub("|T.-|t", ""):gsub("|H.-|h", ""):gsub("|h", "")
  return txt
end

function DF.lowerKey(s)
  return string.lower(DF.trim(DF.stripWowCodes(s or "")))
end

function DF.getCharDisplayName()
  local pvpName = DF.trim((UnitPVPName and UnitPVPName("player")) or "")
  local baseName = DF.trim((UnitName and UnitName("player")) or "")
  if pvpName ~= "" and pvpName ~= baseName then return pvpName end
  if baseName ~= "" then return baseName end
  return "Player"
end

function DF.getCharKey()
  local guid = UnitGUID and UnitGUID("player")
  if guid and guid ~= "" then return guid end
  local name = DF.getCharDisplayName()
  local realm = DF.trim((GetRealmName and GetRealmName()) or "")
  if realm == "" then realm = "Forever" end
  return name .. " - " .. realm
end

function DF.colorizeClass(cls, text)
  local hex = DF.CLASS_COLORS[cls] or "FFE6E9EF"
  return "|c" .. hex .. tostring(text) .. "|r"
end

-- Database
function DF.ensureDB()
  if type(ConsumesPersonalDB.characters) ~= "table" then ConsumesPersonalDB.characters = {} end
  if type(ConsumesPersonalDB.prices) ~= "table" then ConsumesPersonalDB.prices = {} end
  if type(ConsumesPersonalDB.liveRecipes) ~= "table" then ConsumesPersonalDB.liveRecipes = {} end
  if type(ConsumesPersonalDB.verifiedItemIDs) ~= "table" then ConsumesPersonalDB.verifiedItemIDs = {} end

  for itemName, price in pairs(DF.DEFAULT_PRICES) do
    if ConsumesPersonalDB.prices[itemName] == nil then
      ConsumesPersonalDB.prices[itemName] = price
    end
  end
  if type(ConsumesPersonalDB.raidHours) ~= "number" or ConsumesPersonalDB.raidHours <= 0 then
    ConsumesPersonalDB.raidHours = 2.0
  end
  if ConsumesPersonalDB.buyMode ~= "bestmix" and ConsumesPersonalDB.buyMode ~= "learned" then
    ConsumesPersonalDB.buyMode = "bestmix"
  end

  local guid = UnitGUID and UnitGUID("player")
  if guid and guid ~= "" and string.find(guid, "^Player%-") then
    for existingKey in pairs(ConsumesPersonalDB.characters) do
      if type(existingKey) == "string" and not string.find(existingKey, "^Player%-") then
        ConsumesPersonalDB.characters[existingKey] = nil
      end
    end
  end

  local detectedCls = nil
  if UnitClass then
    local clsLoc, clsFile = UnitClass("player")
    for _, c in ipairs(DF.CLASSES) do
      local cu = string.upper(c)
      if (clsFile and cu == string.upper(clsFile)) or (clsLoc and cu == string.upper(clsLoc)) then
        detectedCls = c
        break
      end
    end
  end

  local ck = DF.getCharKey()
  if type(ConsumesPersonalDB.characters[ck]) ~= "table" then
    ConsumesPersonalDB.characters[ck] = {
      name = (UnitName and UnitName("player")) or "Player",
      realm = (GetRealmName and GetRealmName()) or "Forever",
      cls = detectedCls or "Priest",
      professions = {},
      knownRecipes = {},
      selected = {},
      needs = {},
      bagCounts = {},
      lastScan = 0,
    }
  end

  local charObj = ConsumesPersonalDB.characters[ck]
  if detectedCls then charObj.cls = detectedCls end
  charObj.displayName = DF.getCharDisplayName()
  local rlm = DF.trim((GetRealmName and GetRealmName()) or "")
  charObj.realm = (rlm ~= "") and rlm or "Forever"
  charObj.professions = charObj.professions or {}
  charObj.knownRecipes = charObj.knownRecipes or {}
  charObj.selected = charObj.selected or {}
  charObj.needs = charObj.needs or {}
  charObj.bagCounts = charObj.bagCounts or {}

  local hasAnySelected = false
  for _, v in pairs(charObj.selected) do
    if v then hasAnySelected = true break end
  end
  if not hasAnySelected and not charObj._initializedSelection then
    local cp = DF.CLASS_PRESETS[charObj.cls] or DF.CLASS_PRESETS.Warlock
    for _, item in ipairs(DF.CONSUME_CATALOG) do
      charObj.selected[item.name] = cp.selected[item.name] and true or false
      charObj.needs[item.name] = cp.needs[item.name] or item.defaultNeed or 10
    end
    charObj._initializedSelection = true
  else
    for _, item in ipairs(DF.CONSUME_CATALOG) do
      if charObj.selected[item.name] == nil then charObj.selected[item.name] = false end
      if charObj.needs[item.name] == nil then charObj.needs[item.name] = item.defaultNeed or 10 end
    end
  end

  return charObj
end

function DF.ensureSavedLists()
  if type(ConsumesPersonalDB.savedLists) ~= "table" then
    ConsumesPersonalDB.savedLists = {}
  end
  if next(ConsumesPersonalDB.savedLists) == nil then
    local cp = DF.CLASS_PRESETS.Warlock
    ConsumesPersonalDB.savedLists["Warlock Raid"] = {
      selected = cp.selected,
      needs = cp.needs,
    }
  end
end

function DF.recordRecipeMatch(charObj, rawName, profLabel)
  if not rawName or rawName == "" then return end
  charObj.knownRecipes = charObj.knownRecipes or {}
  local low = DF.lowerKey(rawName)
  if low ~= "" then charObj.knownRecipes[low] = profLabel or "Profession" end
  local stripped = DF.trim(tostring(rawName):gsub("%b()", ""))
  if stripped ~= "" then charObj.knownRecipes[DF.lowerKey(stripped)] = profLabel or "Profession" end
end

-- Bag / Bank / Profession Scanning (Single-Pass O(BagSlots))
function DF.buildLiveBagSnapshot()
  local byID, byName = {}, {}
  local cSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local cInfo  = C_Container and C_Container.GetContainerItemInfo
  local gInfo  = GetContainerItemInfo
  local cLink  = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink

  local maxBag = 12
  if NUM_TOTAL_EQUIPPED_BAG_SLOTS and tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) then
    maxBag = math.max(maxBag, tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS))
  end

  for bag = 0, maxBag do
    local numSlots = 0
    if cSlots then
      local ok, n = pcall(cSlots, bag)
      if ok and type(n) == "number" and n > 0 then numSlots = n end
    end

    for slot = 1, numSlots do
      local qty, itemID, link = 0, nil, nil
      if cInfo then
        local ok, info = pcall(cInfo, bag, slot)
        if ok and type(info) == "table" then
          qty = tonumber(info.stackCount) or tonumber(info.count) or 0
          itemID = info.itemID
          link = info.hyperlink or info.itemLink
        end
      elseif gInfo then
        local ok, _, cnt, _, _, _, _, gL, _, _, gID = pcall(gInfo, bag, slot)
        if ok and type(cnt) == "number" and cnt > 0 then
          qty = cnt
          link = gL
          itemID = gID
        end
      end

      if not link and cLink and (qty > 0 or itemID) then
        local ok, l = pcall(cLink, bag, slot)
        if ok and l then link = l end
      end

      if not itemID and type(link) == "string" then
        itemID = tonumber(link:match("|Hitem:(%d+)") or link:match("item:(%d+)"))
      end

      if qty > 0 or link or itemID then
        if qty == 0 then qty = 1 end
        if itemID then
          byID[itemID] = (byID[itemID] or 0) + qty
        end
        if type(link) == "string" then
          local bracketName = link:match("%[(.-)%]")
          if bracketName then
            local lk = DF.lowerKey(bracketName)
            byName[lk] = (byName[lk] or 0) + qty
          end
        end
      end
    end
  end

  return byID, byName
end

function DF.getEffectiveReagents(item)
  if not item then return {} end
  local live = ConsumesPersonalDB and ConsumesPersonalDB.liveRecipes and ConsumesPersonalDB.liveRecipes[DF.lowerKey(item.name)]
  if type(live) == "table" and #live > 0 then return live end
  return item.reagents or {}
end

function DF.scanCharacterData()
  local charObj = DF.ensureDB()
  local counts = {}

  local candidateNames = {}
  for _, item in ipairs(DF.CONSUME_CATALOG) do
    candidateNames[item.name] = true
    for _, reg in ipairs(DF.getEffectiveReagents(item)) do
      candidateNames[reg.item] = true
    end
  end

  local byID, byName = DF.buildLiveBagSnapshot()
  local cCount = (C_Item and C_Item.GetItemCount) or GetItemCount

  for itemName in pairs(candidateNames) do
    local low = DF.lowerKey(itemName)
    local knownID = DF.ITEM_NAME_TO_ID[low]
    local liveQty = (knownID and byID[knownID]) or byName[low] or 0

    if cCount then
      if knownID then
        local ok1, cnt1 = pcall(cCount, knownID, true, false, true)
        if ok1 and type(cnt1) == "number" and cnt1 > liveQty then liveQty = cnt1 end
      else
        local ok2, cnt2 = pcall(cCount, itemName, true, false, true)
        if ok2 and type(cnt2) == "number" and cnt2 > liveQty then liveQty = cnt2 end
      end
    end

    if liveQty > 0 then counts[itemName] = liveQty end
  end
  charObj.bagCounts = counts

  local profs = charObj.professions or {}
  if GetProfessions and GetProfessionInfo then
    local p1, p2, _, _, cook, firstAid = GetProfessions()
    for _, pIdx in ipairs({ p1, p2, cook, firstAid }) do
      if pIdx then
        local ok, pName, _, rank, maxRank = pcall(GetProfessionInfo, pIdx)
        if ok and pName and pName ~= "" then
          profs[pName] = { rank = rank or 0, maxRank = maxRank or 300 }
        end
      end
    end
  elseif GetNumSkillLines and GetSkillLineInfo then
    local numSkills = GetNumSkillLines()
    for i = 1, numSkills do
      local skillName, isHeader, _, skillRank, _, _, skillMaxRank = GetSkillLineInfo(i)
      if not isHeader and skillName then
        local low = string.lower(skillName)
        if low == "alchemy" or low == "cooking" or low == "engineering" or low == "blacksmithing" or low == "tailoring" or low == "leatherworking" or low == "enchanting" or low == "first aid" then
          profs[skillName] = { rank = skillRank or 0, maxRank = skillMaxRank or 300 }
        end
      end
    end
  end
  charObj.professions = profs

  local activeTsName = nil
  local TS = C_TradeSkillUI
  if TS and TS.GetAllRecipeIDs and TS.GetRecipeInfo then
    local okRdy, ready = pcall(function() return (not TS.IsTradeSkillReady) or TS.IsTradeSkillReady() end)
    local okLnk, linkedOrGuild = pcall(function()
      return (TS.IsTradeSkillLinked and TS.IsTradeSkillLinked()) or (TS.IsTradeSkillGuild and TS.IsTradeSkillGuild())
    end)
    if okRdy and ready and not (okLnk and linkedOrGuild) then
      local okBase, baseInfo = pcall(TS.GetBaseProfessionInfo)
      activeTsName = okBase and baseInfo and (baseInfo.professionName or baseInfo.parentProfessionName) or nil
      if activeTsName and activeTsName ~= "" then
        charObj.professions[activeTsName] = {
          rank = (baseInfo and baseInfo.skillLevel) or (charObj.professions[activeTsName] and charObj.professions[activeTsName].rank) or 0,
          maxRank = (baseInfo and baseInfo.maxSkillLevel) or (charObj.professions[activeTsName] and charObj.professions[activeTsName].maxRank) or 300,
        }
        local cleaned = {}
        for k, v in pairs(charObj.knownRecipes or {}) do
          if string.lower(tostring(v or "")) ~= string.lower(activeTsName) then cleaned[k] = v end
        end
        charObj.knownRecipes = cleaned
      end
      local okRecs, recipeIDs = pcall(TS.GetAllRecipeIDs)
      if okRecs and type(recipeIDs) == "table" then
        for _, recipeID in ipairs(recipeIDs) do
          local okInfo, rInfo = pcall(TS.GetRecipeInfo, recipeID)
          if okInfo and rInfo and rInfo.learned and rInfo.name then
            local matchesProf = true
            if activeTsName and TS.GetProfessionInfoByRecipeID then
              local okP, pInfo = pcall(TS.GetProfessionInfoByRecipeID, recipeID)
              local rProf = okP and pInfo and (pInfo.professionName or pInfo.parentProfessionName) or nil
              if rProf and rProf ~= activeTsName then matchesProf = false end
            end
            if matchesProf then
              DF.recordRecipeMatch(charObj, rInfo.name, activeTsName or "Profession")
              if TS.GetRecipeSchematic then
                local okSch, sch = pcall(TS.GetRecipeSchematic, recipeID, false)
                if okSch and sch then
                  local outName = nil
                  if sch.outputItemID and GetItemInfo then
                    outName = GetItemInfo(sch.outputItemID)
                    if outName and outName ~= "" then DF.recordRecipeMatch(charObj, outName, activeTsName or "Profession") end
                  end
                  if type(sch.reagentSlotSchematics) == "table" then
                    local liveRegs = {}
                    for _, slotSch in ipairs(sch.reagentSlotSchematics) do
                      local qtyReq = tonumber(slotSch.quantityRequired) or 1
                      local rItemID = slotSch.reagents and slotSch.reagents[1] and slotSch.reagents[1].itemID
                      if rItemID then
                        local rName = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(rItemID)) or (GetItemInfo and GetItemInfo(rItemID))
                        if rName and rName ~= "" then
                          liveRegs[#liveRegs + 1] = { item = rName, qty = qtyReq }
                          DF.ITEM_NAME_TO_ID[DF.lowerKey(rName)] = rItemID
                        end
                      end
                    end
                    if #liveRegs > 0 then
                      ConsumesPersonalDB.liveRecipes = ConsumesPersonalDB.liveRecipes or {}
                      ConsumesPersonalDB.liveRecipes[DF.lowerKey(rInfo.name)] = liveRegs
                      if outName and outName ~= "" then
                        ConsumesPersonalDB.liveRecipes[DF.lowerKey(outName)] = liveRegs
                      end
                    end
                  end
                end
              end
              if TS.GetRecipeItemLink then
                local okL, rLink = pcall(TS.GetRecipeItemLink, recipeID)
                if okL and type(rLink) == "string" then
                  local bracketName = rLink:match("%[(.-)%]")
                  if bracketName and bracketName ~= "" then DF.recordRecipeMatch(charObj, bracketName, activeTsName or "Profession") end
                end
              end
            end
          end
        end
      end
    end
  end

  if not activeTsName and GetTradeSkillLine then
    local okTs, tsVal = pcall(GetTradeSkillLine)
    if okTs and tsVal and tsVal ~= "" and tsVal ~= "UNKNOWN" then activeTsName = tsVal end
  end
  if not activeTsName and TradeSkillFrameTitleText and TradeSkillFrameTitleText.GetText then
    local titleTxt = TradeSkillFrameTitleText:GetText()
    if titleTxt and titleTxt ~= "" then activeTsName = titleTxt end
  end

  if activeTsName and GetNumTradeSkills and GetTradeSkillInfo then
    local okNum, numSkills = pcall(GetNumTradeSkills)
    if okNum and type(numSkills) == "number" and numSkills > 0 then
      for i = 1, numSkills do
        local okInfo, sName, sType = pcall(GetTradeSkillInfo, i)
        if okInfo and sName and sType ~= "header" then
          DF.recordRecipeMatch(charObj, sName, activeTsName)
          if GetTradeSkillItemLink then
            local okLink, itemLink = pcall(GetTradeSkillItemLink, i)
            if okLink and itemLink then
              local createdName = GetItemInfo and GetItemInfo(itemLink)
              if createdName then DF.recordRecipeMatch(charObj, createdName, activeTsName) end
              local linkItemName = tostring(itemLink):match("%[(.-)%]")
              if linkItemName then DF.recordRecipeMatch(charObj, linkItemName, activeTsName) end
            end
          end
        end
      end
    end
  end

  if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
    local okTabs, numTabs = pcall(GetNumSpellTabs)
    if okTabs and type(numTabs) == "number" then
      for t = 1, numTabs do
        local _, _, offset, numEntries = GetSpellTabInfo(t)
        if offset and numEntries then
          for idx = offset + 1, offset + numEntries do
            local spellName, subName = GetSpellBookItemName(idx, BOOKTYPE_SPELL or "spell")
            if spellName then DF.recordRecipeMatch(charObj, spellName, subName or "Spellbook") end
          end
        end
      end
    end
  end

  charObj.lastScan = time()
end

-- Economics & Counts
function DF.resolveAHBuyName(itemName)
  if DF.lowerKey(itemName) == "dark / demonic rune" then return "Dark Rune" end
  return itemName
end

function DF.getSingleAccountItemCount(itemName)
  local storedTotal = 0
  local target = DF.lowerKey(itemName)
  for _, c in pairs(ConsumesPersonalDB.characters or {}) do
    for k, v in pairs(c.bagCounts or {}) do
      if DF.lowerKey(k) == target then storedTotal = storedTotal + (tonumber(v) or 0) end
    end
  end
  return storedTotal
end

function DF.getAccountItemCount(itemName)
  if DF.lowerKey(itemName) == "dark / demonic rune" then
    return DF.getSingleAccountItemCount("Dark Rune") + DF.getSingleAccountItemCount("Demonic Rune")
  end
  return DF.getSingleAccountItemCount(itemName)
end

function DF.getCraftCostEach(item)
  local regs = DF.getEffectiveReagents(item)
  if not item or not item.craftable or #regs == 0 then return nil end
  local total = 0
  for _, reg in ipairs(regs) do
    local p = tonumber(ConsumesPersonalDB.prices[reg.item]) or tonumber(DF.DEFAULT_PRICES[reg.item]) or 0
    total = total + (p * (tonumber(reg.qty) or 1))
  end
  return total
end

function DF.hasLearnedRecipe(charObj, itemName)
  if not charObj or type(charObj.knownRecipes) ~= "table" then return false end
  local k = DF.lowerKey(itemName)
  if charObj.knownRecipes[k] or charObj.knownRecipes[itemName] then return true end
  if k == "dark / demonic rune" then
    return (charObj.knownRecipes["demonic rune"] or charObj.knownRecipes["dark rune"]) and true or false
  end
  return false
end

function DF.canAnyCharacterCraft(item)
  if not item or not item.craftable then return false end
  for _, c in pairs(ConsumesPersonalDB.characters or {}) do
    if DF.hasLearnedRecipe(c, item.name) then return true end
  end
  return false
end

function DF.getBuyCostEach(item)
  local buyName = DF.resolveAHBuyName(item.name)
  return tonumber(ConsumesPersonalDB.prices[buyName]) or tonumber(ConsumesPersonalDB.prices[item.name])
    or tonumber(DF.DEFAULT_PRICES[buyName]) or tonumber(DF.DEFAULT_PRICES[item.name]) or 0
end

function DF.isLearnedOnlyMode()
  return ConsumesPersonalDB and ConsumesPersonalDB.buyMode == "learned"
end

function DF.setBuyMode(mode)
  DF.ensureDB()
  ConsumesPersonalDB.buyMode = (mode == "learned") and "learned" or "bestmix"
  if DF.UI and DF.UI.OnBuyModeChanged then DF.UI.OnBuyModeChanged() end
end

function DF.shouldCraftItem(item)
  if not item or not item.craftable then return false end
  local regs = DF.getEffectiveReagents(item)
  if #regs == 0 then return false end
  local craftEach = DF.getCraftCostEach(item)
  local buyEach = DF.getBuyCostEach(item)
  if not craftEach or craftEach >= buyEach then return false end
  if DF.isLearnedOnlyMode() and not DF.canAnyCharacterCraft(item) then return false end
  return true
end

function DF.countSelectedConsumes(charObj)
  local cnt = 0
  for _, item in ipairs(DF.CONSUME_CATALOG) do
    if charObj.selected and charObj.selected[item.name] then cnt = cnt + 1 end
  end
  return cnt
end

function DF.computeReagentDeficits()
  local charObj = DF.ensureDB()
  local neededTotals, orderedReagents = {}, {}

  for _, item in ipairs(DF.CONSUME_CATALOG) do
    local regs = DF.getEffectiveReagents(item)
    if charObj.selected[item.name] and item.craftable and #regs > 0 then
      local have = DF.getAccountItemCount(item.name)
      local need = tonumber(charObj.needs[item.name]) or item.defaultNeed or 10
      local deficit = math.max(0, need - have)
      if deficit > 0 and DF.shouldCraftItem(item) then
        for _, reg in ipairs(regs) do
          local rName = reg.item
          local rQty = deficit * (tonumber(reg.qty) or 1)
          if not neededTotals[rName] then
            neededTotals[rName] = 0
            orderedReagents[#orderedReagents + 1] = rName
          end
          neededTotals[rName] = neededTotals[rName] + rQty
        end
      end
    end
  end

  local missingList = {}
  for _, rName in ipairs(orderedReagents) do
    local totalNeed = neededTotals[rName]
    local totalHave = DF.getAccountItemCount(rName)
    local short = math.max(0, totalNeed - totalHave)
    if short > 0 then
      local unitPrice = tonumber(ConsumesPersonalDB.prices[rName]) or tonumber(DF.DEFAULT_PRICES[rName]) or 0
      missingList[#missingList + 1] = {
        name = rName, have = totalHave, need = totalNeed, short = short, cost = short * unitPrice
      }
    end
  end
  return missingList
end

-- Presets & Saved Lists
function DF.applyPresetTable(presetTable, labelText)
  local charObj = DF.ensureDB()
  charObj.selected = {}
  charObj.needs = charObj.needs or {}
  for _, item in ipairs(DF.CONSUME_CATALOG) do
    charObj.selected[item.name] = (presetTable.selected and presetTable.selected[item.name]) and true or false
    if presetTable.needs and presetTable.needs[item.name] ~= nil then
      charObj.needs[item.name] = tonumber(presetTable.needs[item.name]) or item.defaultNeed or 10
    elseif charObj.needs[item.name] == nil then
      charObj.needs[item.name] = item.defaultNeed or 10
    end
  end
  charObj._initializedSelection = true
  if DF.UI and DF.UI.OnPresetApplied then DF.UI.OnPresetApplied(labelText, DF.countSelectedConsumes(charObj)) end
  DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFF10B981[Diamonds Forever]|r Loaded %s (%d consumes).", labelText, DF.countSelectedConsumes(charObj)))
end

function DF.applyRolePreset(roleKey)
  local rp = DF.ROLE_PRESETS[roleKey]
  if rp then DF.applyPresetTable(rp, rp.label) end
end

function DF.applyClassPreset(className)
  local cp = DF.CLASS_PRESETS[className]
  if cp then DF.applyPresetTable(cp, cp.label) end
end

function DF.applySpecPreset(className, specIndex)
  local specs = DF.CLASS_SPEC_PRESETS[className]
  if specs and specs[specIndex] then
    DF.applyPresetTable(specs[specIndex], className .. " — " .. specs[specIndex].spec)
  end
end

function DF.saveCurrentConsumeList(listName)
  local cleanName = DF.trim(listName)
  if cleanName == "" then return false end
  DF.ensureSavedLists()
  local charObj = DF.ensureDB()
  local selCopy, needCopy = {}, {}
  for k, v in pairs(charObj.selected or {}) do if v then selCopy[k] = true end end
  for k, v in pairs(charObj.needs or {}) do needCopy[k] = tonumber(v) or 10 end
  ConsumesPersonalDB.savedLists[cleanName] = { selected = selCopy, needs = needCopy }
  DEFAULT_CHAT_FRAME:AddMessage("|cFF10B981[Diamonds Forever]|r Saved consume list: " .. cleanName)
  return true
end

function DF.loadNamedConsumeList(listName)
  DF.ensureSavedLists()
  local entry = ConsumesPersonalDB.savedLists[listName]
  if type(entry) ~= "table" then return false end
  DF.applyPresetTable(entry, listName)
  return true
end

function DF.deleteNamedConsumeList(listName)
  DF.ensureSavedLists()
  if ConsumesPersonalDB.savedLists[listName] then
    ConsumesPersonalDB.savedLists[listName] = nil
    DEFAULT_CHAT_FRAME:AddMessage("|cFFF59E0B[Diamonds Forever]|r Deleted consume list: " .. listName)
    return true
  end
  return false
end

function DF.resetChecklistToDefaults(resetSelectionToo)
  local charObj = DF.ensureDB()
  charObj.needs = charObj.needs or {}
  if resetSelectionToo then
    local cp = DF.CLASS_PRESETS[charObj.cls] or DF.CLASS_PRESETS.Warlock
    DF.applyPresetTable(cp, cp.label)
    return
  end
  for _, item in ipairs(DF.CONSUME_CATALOG) do
    charObj.needs[item.name] = tonumber(item.defaultNeed) or 10
  end
  if DF.UI and DF.UI.OnPresetApplied then DF.UI.OnPresetApplied("Default Needs", DF.countSelectedConsumes(charObj)) end
  DEFAULT_CHAT_FRAME:AddMessage("|cFF10B981[Diamonds Forever]|r Reset checklist target quantities to catalog defaults.")
end

-- Session Purchases & AH Queues
function DF.getSessionPurchased(itemName)
  local k = DF.lowerKey(itemName)
  return (k ~= "" and tonumber(DF.sessionPurchasedQty[k])) or 0
end

function DF.recordSessionPurchase(itemID, qty, itemNameHint)
  local q = tonumber(qty) or 0
  if q <= 0 then return end
  local matched = {}
  local idNum = tonumber(itemID)
  if itemNameHint and itemNameHint ~= "" then
    local cleanHint = DF.trim(DF.stripWowCodes(itemNameHint))
    if cleanHint ~= "" then matched[DF.lowerKey(cleanHint)] = cleanHint end
  end
  if idNum then
    for _, item in ipairs(DF.CONSUME_CATALOG) do
      if DF.ITEM_NAME_TO_ID[DF.lowerKey(item.name)] == idNum then matched[DF.lowerKey(item.name)] = item.name end
      for _, reg in ipairs(DF.getEffectiveReagents(item)) do
        if DF.ITEM_NAME_TO_ID[DF.lowerKey(reg.item)] == idNum then matched[DF.lowerKey(reg.item)] = reg.item end
      end
    end
    local okN, liveName = pcall(function()
      if C_Item and C_Item.GetItemNameByID then return C_Item.GetItemNameByID(idNum) end
      if GetItemInfo then return GetItemInfo(idNum) end
      return nil
    end)
    if okN and type(liveName) == "string" and liveName ~= "" then matched[DF.lowerKey(liveName)] = liveName end
  end
  if DF.queuedBuyTarget and DF.queuedBuyTarget.name then
    if not idNum or not DF.queuedBuyTarget.itemID or DF.queuedBuyTarget.itemID == idNum then
      matched[DF.lowerKey(DF.queuedBuyTarget.name)] = DF.queuedBuyTarget.name
    end
  end

  local nowT = (GetTime and GetTime()) or time()
  local lastLabel = nil
  for lk, displayName in pairs(matched) do
    local dedupKey = lk .. ":" .. tostring(q)
    if not DF.lastPurchaseStamp[dedupKey] or (nowT - DF.lastPurchaseStamp[dedupKey]) > 0.75 then
      DF.lastPurchaseStamp[dedupKey] = nowT
      DF.sessionPurchasedQty[lk] = (tonumber(DF.sessionPurchasedQty[lk]) or 0) + q
      lastLabel = displayName
    end
  end
  if lastLabel and DF.UI and DF.UI.SetAHStatus then
    DF.UI.SetAHStatus(string.format("|cFF10B981Bought %dx %s!|r Select next item.", q, lastLabel))
  end
  if DF.queuedBuyTarget and DF.queuedBuyTarget.name and matched[DF.lowerKey(DF.queuedBuyTarget.name)] then
    DF.queuedBuyTarget = nil
    if DF.UI and DF.UI.SetAHBuyEnabled then DF.UI.SetAHBuyEnabled(false) end
  end
  if DF.UI and DF.UI.RefreshAHIfShown then DF.UI.RefreshAHIfShown() end
end

function DF.getTrackedItemsSet()
  local charObj = DF.ensureDB()
  local wanted, ordered = {}, {}
  for _, item in ipairs(DF.CONSUME_CATALOG) do
    if charObj.selected[item.name] then
      wanted[DF.lowerKey(item.name)] = item.name
      ordered[#ordered + 1] = item.name
      if item.reagents then
        for _, reg in ipairs(item.reagents) do
          local rk = DF.lowerKey(reg.item)
          if not wanted[rk] then wanted[rk] = reg.item; ordered[#ordered + 1] = reg.item end
        end
      end
    end
  end
  return wanted, ordered
end

function DF.getAllConsumesAndReagentsQueue()
  local seen, ordered = {}, {}
  for _, item in ipairs(DF.CONSUME_CATALOG) do
    local k = DF.lowerKey(item.name)
    if not seen[k] then seen[k] = true; ordered[#ordered + 1] = item.name end
    if item.reagents then
      for _, reg in ipairs(item.reagents) do
        local rk = DF.lowerKey(reg.item)
        if not seen[rk] then seen[rk] = true; ordered[#ordered + 1] = reg.item end
      end
    end
  end
  return ordered
end

function DF.isAuctionHouseReady()
  if AuctionFrame and AuctionFrame.IsShown and AuctionFrame:IsShown() then return true end
  if AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown() then return true end
  if C_AuctionHouse and C_AuctionHouse.GetNumCommoditySearchResults then return true end
  if QueryAuctionItems or GetNumAuctionItems then return true end
  return false
end

function DF.beginAHQueue(queueList, labelPrefix)
  if not DF.isAuctionHouseReady() then
    DEFAULT_CHAT_FRAME:AddMessage("|cFFF59E0B[Diamonds Forever]|r Open the Auction House window first to scan items.")
    return
  end
  if not queueList or #queueList == 0 then return end
  DF.trackedScanQueue = {}
  for _, name in ipairs(queueList) do DF.trackedScanQueue[#DF.trackedScanQueue + 1] = name end
  DF.isScanningTrackedAH = true
  DF.scanCooldown = 0
  DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFF10B981[Diamonds Forever]|r %s (%d items)...", labelPrefix or "Scanning AH", #DF.trackedScanQueue))
end

function DF.startTrackedAHScan()
  local _, ordered = DF.getTrackedItemsSet()
  if #ordered > 0 then DF.beginAHQueue(ordered, "Scanning tracked AH") end
end

function DF.startAllConsumesAndReagentsAHScan()
  DF.beginAHQueue(DF.getAllConsumesAndReagentsQueue(), "Scanning all consumes & reagents")
end

function DF.prefillAHQuantity(qty)
  local qNum = math.max(1, tonumber(qty) or 1)
  local qStr = tostring(qNum)
  local cbf = AuctionHouseFrame and AuctionHouseFrame.CommoditiesBuyFrame
  local buyDisp = cbf and cbf.BuyDisplay
  local qtyInput = buyDisp and buyDisp.QuantityInput
  local inputBox = qtyInput and qtyInput.InputBox

  if AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown() then
    if not (cbf and cbf.IsShown and cbf:IsShown()) then return false end
  end

  local didSet = false
  if cbf and cbf.SetQuantitySelected then
    if pcall(function() cbf:SetQuantitySelected(qNum) end) then didSet = true end
  end
  if buyDisp and buyDisp.SetQuantitySelected then
    if pcall(function() buyDisp:SetQuantitySelected(qNum) end) then didSet = true end
  end
  if qtyInput and qtyInput.SetQuantity then
    if pcall(function() qtyInput:SetQuantity(qNum) end) then didSet = true end
  elseif inputBox and inputBox.SetText then
    if pcall(function() inputBox:SetText(qStr) end) then didSet = true end
  elseif AuctionFrameBrowseCountBox and AuctionFrameBrowseCountBox.SetText then
    if pcall(function() AuctionFrameBrowseCountBox:SetText(qStr) end) then didSet = true end
  end

  if qtyInput and qtyInput.OnQuantityChanged then pcall(function() qtyInput:OnQuantityChanged() end) end
  if buyDisp and buyDisp.UpdateTotalPrice then pcall(function() buyDisp:UpdateTotalPrice() end) end
  if cbf and cbf.UpdateTotalPrice then pcall(function() cbf:UpdateTotalPrice() end) end
  if cbf and cbf.UpdateDynamicButton then pcall(function() cbf:UpdateDynamicButton() end) end
  return didSet
end

function DF.captureLiveCommodityPrice(itemIDHint, unitPriceCopperHint)
  local cbf = AuctionHouseFrame and AuctionHouseFrame.CommoditiesBuyFrame
  local buyDisp = cbf and cbf.BuyDisplay

  local itemID = tonumber(itemIDHint)
  if not itemID and buyDisp then itemID = tonumber(buyDisp.itemID) end
  if not itemID and DF.queuedBuyTarget and DF.queuedBuyTarget.name then
    itemID = DF.ITEM_NAME_TO_ID[DF.lowerKey(DF.queuedBuyTarget.name)]
  end

  local unitCopper = tonumber(unitPriceCopperHint)
  if (not unitCopper or unitCopper <= 0) and itemID and C_AuctionHouse and C_AuctionHouse.GetCommoditySearchResultInfo then
    local okR, resInfo = pcall(C_AuctionHouse.GetCommoditySearchResultInfo, itemID, 1)
    if okR and type(resInfo) == "table" and tonumber(resInfo.unitPrice) and tonumber(resInfo.unitPrice) > 0 then
      unitCopper = tonumber(resInfo.unitPrice)
    end
  end
  if (not unitCopper or unitCopper <= 0) and buyDisp then
    if tonumber(buyDisp.unitPrice) and tonumber(buyDisp.unitPrice) > 0 then
      unitCopper = tonumber(buyDisp.unitPrice)
    elseif buyDisp.UnitPrice and buyDisp.UnitPrice.MoneyDisplayFrame and buyDisp.UnitPrice.MoneyDisplayFrame.GetAmount then
      local okA, amt = pcall(function() return buyDisp.UnitPrice.MoneyDisplayFrame:GetAmount() end)
      if okA and tonumber(amt) and tonumber(amt) > 0 then unitCopper = tonumber(amt) end
    end
  end

  if not unitCopper or unitCopper <= 0 then return false end
  local unitGold = unitCopper / 10000

  local matchedNames = {}
  if itemID then
    for _, item in ipairs(DF.CONSUME_CATALOG) do
      if DF.ITEM_NAME_TO_ID[DF.lowerKey(item.name)] == itemID then matchedNames[item.name] = true end
      if item.reagents then
        for _, reg in ipairs(item.reagents) do
          if DF.ITEM_NAME_TO_ID[DF.lowerKey(reg.item)] == itemID then matchedNames[reg.item] = true end
        end
      end
    end
    local okInfo, liveName = pcall(function() return GetItemInfo and GetItemInfo(itemID) end)
    if okInfo and type(liveName) == "string" and liveName ~= "" then matchedNames[liveName] = true end
  end
  if DF.queuedBuyTarget and DF.queuedBuyTarget.name then
    if not itemID or DF.ITEM_NAME_TO_ID[DF.lowerKey(DF.queuedBuyTarget.name)] == itemID then
      matchedNames[DF.queuedBuyTarget.name] = true
    end
  end

  local anySaved = false
  for mName in pairs(matchedNames) do
    ConsumesPersonalDB.prices[mName] = unitGold
    anySaved = true
  end

  if anySaved then
    if DF.queuedBuyTarget and DF.queuedBuyTarget.name and matchedNames[DF.queuedBuyTarget.name] and DF.UI and DF.UI.SetAHStatus then
      DF.UI.SetAHStatus(string.format("|cFF10B981%s|r  •  Need: |cFFF59E0B%d|r  •  Live: |cFF60A5FA%.2fg|r (Click Buy in AH)", DF.queuedBuyTarget.name, DF.queuedBuyTarget.qty or 1, unitGold))
    end
    if DF.UI and DF.UI.RefreshVisible then DF.UI.RefreshVisible() end
  end
  return anySaved
end

function DF.openCommodityItemKey(itemKey, itemID)
  if not (C_AuctionHouse and AuctionHouseFrame and itemKey) then return false end
  local opened = false
  if AuctionHouseFrame.SelectBrowseResult then
    pcall(function() AuctionHouseFrame:SelectBrowseResult({ itemKey = itemKey }) end)
    if AuctionHouseFrame.GetDisplayMode and AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.CommoditiesBuy then
      local okM, mode = pcall(function() return AuctionHouseFrame:GetDisplayMode() end)
      if okM and mode == AuctionHouseFrameDisplayMode.CommoditiesBuy then opened = true end
    end
  end
  if not opened then
    if AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.CommoditiesBuy and AuctionHouseFrame.SetDisplayMode then
      pcall(function() AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.CommoditiesBuy) end)
    end
    local cbf = AuctionHouseFrame.CommoditiesBuyFrame
    if cbf and itemID then
      if cbf.SetItemIDAndPrice then pcall(function() cbf:SetItemIDAndPrice(itemID, nil) end)
      elseif cbf.BuyDisplay and cbf.BuyDisplay.SetItemIDAndPrice then pcall(function() cbf.BuyDisplay:SetItemIDAndPrice(itemID, nil) end) end
    end
    if C_AuctionHouse.SendSearchQuery then pcall(C_AuctionHouse.SendSearchQuery, itemKey, {}, false) end
  end
  return true
end

function DF.tryAutoSelectBrowseResult(allowSingleFallback)
  if not DF.queuedBuyTarget or not DF.queuedBuyTarget.name or DF.queuedBuyTarget._browseAutoSelected then return false end
  if not (C_AuctionHouse and C_AuctionHouse.GetBrowseResults and AuctionHouseFrame) then return false end

  local wantLow = DF.lowerKey(DF.queuedBuyTarget.name)
  local okRes, results = pcall(C_AuctionHouse.GetBrowseResults)
  if not (okRes and type(results) == "table" and #results > 0) then return false end

  local matchedRes = nil
  for _, res in ipairs(results) do
    if res and res.itemKey then
      local foundName = nil
      if C_AuctionHouse.GetItemKeyInfo then
        local okK, kInfo = pcall(C_AuctionHouse.GetItemKeyInfo, res.itemKey)
        if okK and kInfo and kInfo.itemName and kInfo.itemName ~= "" then foundName = kInfo.itemName end
      end
      if not foundName and res.itemKey.itemID then
        local okN, nVal = pcall(function()
          if C_Item and C_Item.GetItemNameByID then return C_Item.GetItemNameByID(res.itemKey.itemID) end
          if GetItemInfo then return GetItemInfo(res.itemKey.itemID) end
          return nil
        end)
        if okN and type(nVal) == "string" and nVal ~= "" then foundName = nVal end
      end
      if foundName and DF.lowerKey(foundName) == wantLow then matchedRes = res; break end
    end
  end

  if not matchedRes and allowSingleFallback and #results == 1 and results[1] and results[1].itemKey then
    matchedRes = results[1]
  end

  if matchedRes and matchedRes.itemKey then
    DF.queuedBuyTarget._browseAutoSelected = true
    local realID = matchedRes.itemKey.itemID
    DF.queuedBuyTarget.itemID = realID
    if realID then
      ConsumesPersonalDB.verifiedItemIDs = ConsumesPersonalDB.verifiedItemIDs or {}
      ConsumesPersonalDB.verifiedItemIDs[wantLow] = realID
      DF.ITEM_NAME_TO_ID[wantLow] = realID
    end
    if tonumber(matchedRes.minPrice) and tonumber(matchedRes.minPrice) > 0 then
      DF.captureLiveCommodityPrice(realID, tonumber(matchedRes.minPrice))
    end
    DF.openCommodityItemKey(matchedRes.itemKey, realID)
    return true
  end
  return false
end

function DF.setAHSearchTextAndRun(itemName, qtyToPrefill)
  if not itemName or itemName == "" then return end
  itemName = DF.resolveAHBuyName(itemName)
  local targetLow = DF.lowerKey(itemName)

  local verifiedID = ConsumesPersonalDB and ConsumesPersonalDB.verifiedItemIDs and ConsumesPersonalDB.verifiedItemIDs[targetLow]
  local itemID = verifiedID or DF.ITEM_NAME_TO_ID[targetLow]

  if itemID and not verifiedID then
    local okN, resolvedName = pcall(function()
      if C_Item and C_Item.GetItemNameByID then return C_Item.GetItemNameByID(itemID) end
      if GetItemInfo then return GetItemInfo(itemID) end
      return nil
    end)
    if not (okN and type(resolvedName) == "string" and resolvedName ~= "" and DF.lowerKey(resolvedName) == targetLow) then
      itemID = nil
    end
  end

  if DF.queuedBuyTarget and DF.lowerKey(DF.queuedBuyTarget.name) == targetLow then
    DF.queuedBuyTarget.itemID = itemID
  end

  if AuctionHouseFrame and AuctionHouseFrame.SearchBar and AuctionHouseFrame.SearchBar.SearchBox then
    pcall(function()
      AuctionHouseFrame.SearchBar.SearchBox:SetText(itemName)
      AuctionHouseFrame.SearchBar.SearchBox:ClearFocus()
    end)
  end

  local didModernQuery = false
  if C_AuctionHouse and AuctionHouseFrame then
    if itemID and C_AuctionHouse.MakeItemKey then
      local okK, itemKey = pcall(C_AuctionHouse.MakeItemKey, itemID)
      if okK and itemKey then
        local usedSelect = false
        if AuctionHouseFrame.SelectBrowseResult and C_AuctionHouse.GetItemKeyInfo then
          local okI, info = pcall(C_AuctionHouse.GetItemKeyInfo, itemKey)
          if okI and info then
            if pcall(function() AuctionHouseFrame:SelectBrowseResult({ itemKey = itemKey }) end) then
              usedSelect = true; didModernQuery = true
            end
          end
        end
        if not usedSelect then
          if AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.CommoditiesBuy and AuctionHouseFrame.SetDisplayMode then
            pcall(function() AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.CommoditiesBuy) end)
          end
          local cbf = AuctionHouseFrame.CommoditiesBuyFrame
          if cbf then
            if cbf.SetItemIDAndPrice then pcall(function() cbf:SetItemIDAndPrice(itemID, nil) end)
            elseif cbf.BuyDisplay and cbf.BuyDisplay.SetItemIDAndPrice then pcall(function() cbf.BuyDisplay:SetItemIDAndPrice(itemID, nil) end) end
          end
          if C_AuctionHouse.SendSearchQuery then
            if pcall(C_AuctionHouse.SendSearchQuery, itemKey, {}, false) then didModernQuery = true end
          end
        end
      end
    end

    if not didModernQuery and C_AuctionHouse.SendBrowseQuery then
      if AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy and AuctionHouseFrame.SetDisplayMode then
        pcall(function() AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy) end)
      end
      if pcall(C_AuctionHouse.SendBrowseQuery, { searchString = itemName, sorts = {}, filters = {} }) then
        didModernQuery = true
        if C_Timer and C_Timer.After then
          C_Timer.After(0.25, function() DF.tryAutoSelectBrowseResult(true) end)
          C_Timer.After(0.55, function() DF.tryAutoSelectBrowseResult(true) end)
        end
      end
    end
  end

  if not didModernQuery and AuctionHouseFrame and AuctionHouseFrame.SearchBar and AuctionHouseFrame.SearchBar.SearchButton and AuctionHouseFrame.SearchBar.SearchButton.Click then
    pcall(function() AuctionHouseFrame.SearchBar.SearchButton:Click() end)
  end

  if BrowseName and BrowseName.SetText then
    pcall(function() BrowseName:SetText(itemName); if BrowseName.ClearFocus then BrowseName:ClearFocus() end end)
  end
  if not didModernQuery and QueryAuctionItems then pcall(QueryAuctionItems, itemName, nil, nil, 0, nil, nil, nil, nil, nil) end
  if not didModernQuery and BrowseSearchButton and BrowseSearchButton.Click then pcall(function() BrowseSearchButton:Click() end) end

  if C_Timer and C_Timer.After then
    C_Timer.After(0.35, function()
      if qtyToPrefill and DF.queuedBuyTarget and DF.lowerKey(DF.queuedBuyTarget.name) == targetLow and not DF.queuedBuyTarget._prefilled then
        if DF.prefillAHQuantity(qtyToPrefill) then DF.queuedBuyTarget._prefilled = true end
      end
      DF.captureLiveCommodityPrice(DF.queuedBuyTarget and DF.queuedBuyTarget.itemID or itemID, nil)
    end)
  end
end

function DF.populateAHForItem(itemName, deficitQty)
  itemName = DF.resolveAHBuyName(itemName)
  local qty = math.max(1, tonumber(deficitQty) or 1)
  DF.queuedBuyTarget = { name = itemName, qty = qty, itemID = nil, _prefilled = false, _browseAutoSelected = false }
  local priceVal = tonumber(ConsumesPersonalDB.prices[itemName]) or tonumber(DF.DEFAULT_PRICES[itemName]) or 0
  if DF.UI and DF.UI.SetAHStatus then
    DF.UI.SetAHStatus(string.format("|cFF10B981%s|r  •  Need: |cFFF59E0B%d|r  •  ~|cFF60A5FA%.2fg|r (Click Buy in AH)", itemName, qty, priceVal))
  end
  DF.setAHSearchTextAndRun(itemName, qty)
  if DF.UI and DF.UI.SetAHBuyEnabled then DF.UI.SetAHBuyEnabled(true) end
end

-- Crafting Engine
function DF.getActiveTradeSkillName()
  if C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo then
    local ok, info = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
    if ok and info and info.professionName and info.professionName ~= "" then return info.professionName end
  end
  if GetTradeSkillLine then
    local lineName = GetTradeSkillLine()
    if lineName and lineName ~= "" and lineName ~= "UNKNOWN" then return lineName end
  end
  return nil
end

function DF.setCraftWindowQuantity(qty)
  local qNum = math.max(1, tonumber(qty) or 1)
  local qStr = tostring(qNum)
  local cp = ProfessionsFrame and ProfessionsFrame.CraftingPage
  local spinner = cp and cp.CreateMultipleInputBox
  if spinner then
    if spinner.SetValue then pcall(function() spinner:SetValue(qNum) end) end
    if spinner.SetText then pcall(function() spinner:SetText(qStr) end) end
    if spinner.InputBox and spinner.InputBox.SetText then pcall(function() spinner.InputBox:SetText(qStr) end) end
  end
  if TradeSkillInputBox and TradeSkillInputBox.SetNumber then pcall(function() TradeSkillInputBox:SetNumber(qNum) end)
  elseif TradeSkillInputBox and TradeSkillInputBox.SetText then pcall(function() TradeSkillInputBox:SetText(qStr) end) end
end

function DF.computeCraftableCount(rID, rInfo)
  local numAvail = tonumber(rInfo and rInfo.numAvailable) or 0
  if numAvail > 0 then return numAvail end
  if C_TradeSkillUI and C_TradeSkillUI.GetCraftableCount then
    local okC, cVal = pcall(C_TradeSkillUI.GetCraftableCount, rID)
    if okC and tonumber(cVal) and tonumber(cVal) > 0 then return tonumber(cVal) end
  end
  if C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic then
    local okSch, sch = pcall(C_TradeSkillUI.GetRecipeSchematic, rID, false)
    if okSch and sch and type(sch.reagentSlotSchematics) == "table" and #sch.reagentSlotSchematics > 0 then
      local minCraftable = nil
      for _, slotSch in ipairs(sch.reagentSlotSchematics) do
        local isRequired = (slotSch.required ~= false)
        local qtyReq = tonumber(slotSch.quantityRequired) or 1
        if isRequired and qtyReq > 0 and slotSch.reagents and #slotSch.reagents > 0 then
          local slotHave = 0
          for _, rOpt in ipairs(slotSch.reagents) do
            if rOpt.itemID then
              local cCnt = 0
              if C_Item and C_Item.GetItemCount then
                local ok1, n1 = pcall(C_Item.GetItemCount, rOpt.itemID, true, false, true)
                if ok1 and tonumber(n1) then cCnt = math.max(cCnt, tonumber(n1)) end
                local ok2, n2 = pcall(C_Item.GetItemCount, rOpt.itemID, true)
                if ok2 and tonumber(n2) then cCnt = math.max(cCnt, tonumber(n2)) end
              elseif GetItemCount then
                local ok3, n3 = pcall(GetItemCount, rOpt.itemID, true)
                if ok3 and tonumber(n3) then cCnt = math.max(cCnt, tonumber(n3)) end
              end
              slotHave = slotHave + cCnt
            end
          end
          local canMakeForSlot = math.floor(slotHave / qtyReq)
          if minCraftable == nil or canMakeForSlot < minCraftable then minCraftable = canMakeForSlot end
        end
      end
      if minCraftable ~= nil then return minCraftable end
    end
  end
  return 0
end

function DF.craftSingleConsume(itemName, countToCraft)
  local qty = math.max(1, tonumber(countToCraft) or 1)
  local targetLow = DF.lowerKey(itemName)

  if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetRecipeInfo then
    local okIds, recipeIDs = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if okIds and type(recipeIDs) == "table" then
      for _, rID in ipairs(recipeIDs) do
        local okR, rInfo = pcall(C_TradeSkillUI.GetRecipeInfo, rID)
        if okR and rInfo and rInfo.name and DF.lowerKey(rInfo.name) == targetLow then
          local numAvail = DF.computeCraftableCount(rID, rInfo)
          local makeCount = (numAvail > 0) and math.min(qty, numAvail) or qty
          if ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SelectRecipe then
            pcall(function() ProfessionsFrame.CraftingPage:SelectRecipe(rInfo) end)
          end
          DF.setCraftWindowQuantity(makeCount)
          if C_Timer and C_Timer.After then
            C_Timer.After(0.05, function() DF.setCraftWindowQuantity(makeCount) end)
          end
          if numAvail > 0 then
            if C_TradeSkillUI.CraftRecipe then pcall(C_TradeSkillUI.CraftRecipe, rID, makeCount) end
            if DF.UI and DF.UI.SetCraftStatus then
              DF.UI.SetCraftStatus(string.format("|cFF10B981Crafting %s (x%d / %d avail)...|r", rInfo.name, makeCount, numAvail))
            end
            return true
          else
            if DF.UI and DF.UI.SetCraftStatus then
              DF.UI.SetCraftStatus(string.format("|cFFF59E0BSelected %s (need %d) — missing mats in bags.|r", rInfo.name, qty))
            end
            return true
          end
        end
      end
    end
  end

  if GetNumTradeSkills and GetTradeSkillInfo and DoTradeSkill then
    for i = 1, (GetNumTradeSkills() or 0) do
      local sName, sType, numAvailable = GetTradeSkillInfo(i)
      if sName and sType ~= "header" and DF.lowerKey(sName) == targetLow then
        if SelectTradeSkill then pcall(SelectTradeSkill, i) end
        local avail = tonumber(numAvailable) or 0
        local makeCount = (avail > 0) and math.min(qty, avail) or qty
        DF.setCraftWindowQuantity(makeCount)
        if avail > 0 then
          pcall(DoTradeSkill, i, makeCount)
          if DF.UI and DF.UI.SetCraftStatus then DF.UI.SetCraftStatus(string.format("|cFF10B981Crafting %dx %s...|r", makeCount, sName)) end
          return true
        else
          if DF.UI and DF.UI.SetCraftStatus then DF.UI.SetCraftStatus(string.format("|cFFF59E0BSelected %s — missing mats in bags.|r", sName)) end
          return true
        end
      end
    end
  end

  if DF.UI and DF.UI.SetCraftStatus then
    DF.UI.SetCraftStatus(string.format("|cFFF59E0BOpen the matching profession window to craft %s.|r", itemName))
  end
  return false
end

-- AH Scan Timer
local scanTimerFrame = CreateFrame("Frame")
scanTimerFrame:SetScript("OnUpdate", function(self, elapsed)
  if not DF.isScanningTrackedAH then return end
  DF.scanCooldown = DF.scanCooldown - elapsed
  if DF.scanCooldown > 0 then return end
  if #DF.trackedScanQueue == 0 then
    DF.isScanningTrackedAH = false
    if DF.UI and DF.UI.SetAHStatus then
      DF.UI.SetAHStatus("|cFF10B981Prices synced!|r Click any item below to open & prefill.")
    end
    if DF.UI and DF.UI.RefreshVisible then DF.UI.RefreshVisible() end
    return
  end
  local nextItem = table.remove(DF.trackedScanQueue, 1)
  if DF.UI and DF.UI.SetAHStatus then
    DF.UI.SetAHStatus(string.format("Scanning AH: |cFF60A5FA%s|r (%d left)", nextItem, #DF.trackedScanQueue))
  end
  DF.setAHSearchTextAndRun(nextItem, nil)
  DF.scanCooldown = 0.08
end)

-- Debounced Scan & UI Refresh
local pendingScanTimer = nil
local pendingShowCraft = false
local function scheduleScanAndRefresh(showCraft)
  if showCraft then pendingShowCraft = true end
  if pendingScanTimer then return end
  local function run()
    pendingScanTimer = nil
    local doCraft = pendingShowCraft
    pendingShowCraft = false
    pcall(DF.ensureDB)
    pcall(DF.scanCharacterData)
    if doCraft and DF.UI and DF.UI.ShowCraft then DF.UI.ShowCraft() end
    if DF.UI and DF.UI.RefreshVisible then DF.UI.RefreshVisible() end
  end
  if C_Timer and C_Timer.After then
    pendingScanTimer = true
    C_Timer.After(0.15, run)
  else
    run()
  end
end

-- Event Loader (removed unthrottled BAG_UPDATE; using BAG_UPDATE_DELAYED + debounce)
local loader = CreateFrame("Frame")
for _, ev in ipairs({
  "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED",
  "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED",
  "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
  "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED", "TRADE_SKILL_CLOSE",
  "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_ITEM_LIST_UPDATE",
  "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_PRICE_UPDATED",
  "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
  "ITEM_KEY_ITEM_INFO_RECEIVED", "COMMODITY_PURCHASE_SUCCEEDED",
  "COMMODITY_PURCHASE_FAILED", "MAIL_CLOSED", "CHAT_MSG_SYSTEM"
}) do
  pcall(loader.RegisterEvent, loader, ev)
end

if hooksecurefunc and C_AuctionHouse then
  if C_AuctionHouse.StartCommoditiesPurchase then
    pcall(hooksecurefunc, C_AuctionHouse, "StartCommoditiesPurchase", function(itemID, quantity)
      DF.pendingCommodityPurchase = { itemID = tonumber(itemID), qty = tonumber(quantity) or 1 }
    end)
  end
  if C_AuctionHouse.ConfirmCommoditiesPurchase then
    pcall(hooksecurefunc, C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, quantity)
      DF.pendingCommodityPurchase = { itemID = tonumber(itemID), qty = tonumber(quantity) or 1 }
    end)
  end
end

loader:SetScript("OnEvent", function(self, event, arg1)
  if (event == "ADDON_LOADED" and arg1 == ADDON_NAME) or event == "PLAYER_ENTERING_WORLD" or event == "SKILL_LINES_CHANGED" then
    scheduleScanAndRefresh(false)
  elseif event == "AUCTION_HOUSE_SHOW" then
    pcall(DF.ensureDB)
    if DF.UI and DF.UI.ShowAH then DF.UI.ShowAH() end
  elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
    local resItemID = tonumber(arg1)
    DF.captureLiveCommodityPrice(resItemID, nil)
    if DF.queuedBuyTarget and DF.queuedBuyTarget.qty and not DF.queuedBuyTarget._prefilled then
      local isTargetMatch = (not DF.queuedBuyTarget.itemID) or (resItemID and resItemID == DF.queuedBuyTarget.itemID)
      if isTargetMatch then
        local targetQty = DF.queuedBuyTarget.qty
        if DF.prefillAHQuantity(targetQty) then DF.queuedBuyTarget._prefilled = true end
        if C_Timer and C_Timer.After then
          C_Timer.After(0.08, function()
            if DF.queuedBuyTarget and DF.queuedBuyTarget.qty == targetQty then
              if DF.prefillAHQuantity(targetQty) then DF.queuedBuyTarget._prefilled = true end
            end
          end)
        end
      end
    end
  elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
    DF.tryAutoSelectBrowseResult()
  elseif event == "COMMODITY_PRICE_UPDATED" then
    DF.captureLiveCommodityPrice(nil, arg1)
  elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
    local pID = DF.pendingCommodityPurchase and DF.pendingCommodityPurchase.itemID or (DF.queuedBuyTarget and DF.queuedBuyTarget.itemID)
    local pQty = DF.pendingCommodityPurchase and DF.pendingCommodityPurchase.qty or (DF.queuedBuyTarget and DF.queuedBuyTarget.qty) or 1
    DF.pendingCommodityPurchase = nil
    DF.recordSessionPurchase(pID, pQty)
  elseif event == "COMMODITY_PURCHASE_FAILED" then
    DF.pendingCommodityPurchase = nil
  elseif event == "CHAT_MSG_SYSTEM" and type(arg1) == "string" then
    local msg = DF.stripWowCodes(arg1)
    local wonName, wonQty = msg:match("^You won an auction for%s+(.-)%s*%(x(%d+)%)%.?$")
    if not wonName then
      wonName = msg:match("^You won an auction for%s+(.+)%.?$")
      wonQty = 1
    end
    if wonName and wonName ~= "" then
      DF.recordSessionPurchase(nil, tonumber(wonQty) or 1, DF.trim(wonName))
    end
  elseif event == "MAIL_CLOSED" then
    DF.sessionPurchasedQty = {}
    scheduleScanAndRefresh(false)
  elseif event == "AUCTION_HOUSE_CLOSED" then
    DF.isScanningTrackedAH = false
    if DF.UI and DF.UI.HideAH then DF.UI.HideAH() end
  elseif event == "AUCTION_ITEM_LIST_UPDATE" then
    if GetNumAuctionItems and GetAuctionItemInfo then
      local wanted = DF.getTrackedItemsSet()
      local numBatch = GetNumAuctionItems("list") or 0
      local updated = 0
      for i = 1, numBatch do
        local name, _, count, _, _, _, _, minBid, _, buyoutPrice = GetAuctionItemInfo("list", i)
        local stackCount = math.max(1, tonumber(count) or 1)
        local unitGold = (buyoutPrice and tonumber(buyoutPrice) > 0) and ((tonumber(buyoutPrice) / stackCount) / 10000)
          or ((minBid and tonumber(minBid) > 0) and ((tonumber(minBid) / stackCount) / 10000) or nil)
        if name and unitGold and wanted[DF.lowerKey(name)] then
          local lk = DF.lowerKey(name)
          local canonical = wanted[lk]
          local curCached = DF.sessionAHListings[lk]
          if not curCached or unitGold < curCached.unitGold then
            DF.sessionAHListings[lk] = { itemName = canonical, unitGold = unitGold, count = stackCount }
          end
          if not ConsumesPersonalDB.prices[canonical] or unitGold < ConsumesPersonalDB.prices[canonical] then
            ConsumesPersonalDB.prices[canonical] = unitGold; updated = updated + 1
          end
        end
      end
      if updated > 0 and DF.UI and DF.UI.RefreshVisible then DF.UI.RefreshVisible() end
    end
  elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" or event == "TRADE_SKILL_LIST_UPDATE" or event == "NEW_RECIPE_LEARNED" then
    scheduleScanAndRefresh(true)
  elseif event == "TRADE_SKILL_CLOSE" then
    if DF.UI and DF.UI.HideCraft then DF.UI.HideCraft() end
  elseif event == "BAG_UPDATE_DELAYED" or event == "BANKFRAME_OPENED" then
    scheduleScanAndRefresh(false)
  end
end)
