-- Auto-contrôle : après une mise à jour du jeu, Blizzard peut supprimer ou renommer une
-- fonction dont l'addon a besoin. Au chargement, on vérifie que chaque fonctionnalité
-- trouve encore au moins une des façons de faire qu'elle sait utiliser ; sinon on le dit
-- une fois dans le chat (et dans le rapport de bug) au lieu de laisser une fenêtre vide.
--
-- BESOINS est aussi lu par outils/surveiller-patch.ps1 (la tâche planifiée qui surveille
-- les patchs) : garder une chaîne par alternative, entre guillemets doubles.
local _, ns = ...
local L = ns.L

local V = {}
ns.verif = V

-- Pour chaque fonctionnalité : une liste d'alternatives. Une alternative est un ensemble
-- de fonctions toutes nécessaires, séparées par « + ». Il suffit qu'une alternative soit
-- complète pour que la fonctionnalité marche.
V.BESOINS = {
  { cle = "VERIF_BASE", alternatives = {
    "CreateFrame+C_Timer.After+UnitName+UnitLevel+UnitClass+UnitXP+UnitXPMax+GetMoney+GetRealmName+PanelTemplates_SetNumTabs+PanelTemplates_SetTab+StaticPopup_Show",
  } },
  { cle = "VERIF_TALENTS", alternatives = {
    "C_ClassTalents.GetActiveConfigID+C_Traits.GetConfigInfo+C_Traits.GetTreeNodes+C_Traits.GetNodeInfo+C_Traits.GetEntryInfo+C_Traits.GetDefinitionInfo",
    "GetNumTalentTabs+GetNumTalents+GetTalentInfo",
  } },
  { cle = "VERIF_PLANNER", alternatives = {
    "C_ClassTalents.GetActiveConfigID+C_Traits.GetConfigInfo+C_Traits.GetTreeNodes+C_Traits.GetNodeInfo+C_Traits.GetEntryInfo+C_Traits.GetDefinitionInfo+C_Traits.GetTreeCurrencyInfo",
  } },
  { cle = "VERIF_SPELLS", alternatives = { "C_Spell.GetSpellName", "GetSpellInfo" } },
  { cle = "VERIF_BAGS", alternatives = {
    "C_Container.GetContainerNumFreeSlots+C_Container.GetContainerNumSlots",
    "GetContainerNumFreeSlots+GetContainerNumSlots",
  } },
  { cle = "VERIF_GEAR", alternatives = {
    "GetInventoryItemLink+C_Item.GetDetailedItemLevelInfo",
    "GetInventoryItemLink+GetDetailedItemLevelInfo",
  } },
  { cle = "VERIF_MEMORIES", alternatives = { "IsInInstance+GetInstanceInfo+UnitOnTaxi+IsMounted+GetInventoryItemQuality" } },
  { cle = "VERIF_AUCTIONS", alternatives = {
    "C_AuctionHouse.GetOwnedAuctions",
    "GetNumAuctionItems+GetAuctionItemInfo",
  } },
  { cle = "VERIF_PROFESSIONS", alternatives = {
    "GetNumSkillLines+GetSkillLineInfo",
    "GetProfessions+GetProfessionInfo",
  } },
  { cle = "VERIF_NOTES", alternatives = { "ChatFrameUtil.InsertLink", "ChatEdit_InsertLink" } },
  { cle = "VERIF_OPTIONS", alternatives = {
    "Settings.RegisterCanvasLayoutCategory+Settings.RegisterAddOnCategory",
    "InterfaceOptions_AddCategory",
  } },
}

-- « C_Traits.GetNodeInfo » → la fonction si elle existe, sinon nil.
local function trouver(chemin)
  local valeur = _G
  for morceau in chemin:gmatch("[^%.]+") do
    if type(valeur) ~= "table" then return nil end
    valeur = valeur[morceau]
  end
  return type(valeur) == "function" and valeur or nil
end

local function alternativeComplete(alternative)
  for nom in alternative:gmatch("[^+]+") do
    if not trouver(nom) then return false end
  end
  return true
end

-- Libellés (traduits) des fonctionnalités dont aucune alternative n'est complète.
function V.manquantes()
  local liste = {}
  for _, besoin in ipairs(V.BESOINS) do
    local ok = false
    for _, alternative in ipairs(besoin.alternatives) do
      if alternativeComplete(alternative) then ok = true break end
    end
    if not ok then table.insert(liste, L[besoin.cle] or besoin.cle) end
  end
  return liste
end

-- Message pour /rj verif : tout va bien, ou la liste du problème.
function V.texte()
  local liste = V.manquantes()
  if #liste == 0 then return string.format(L.VERIF_OK, #V.BESOINS) end
  return string.format(L.VERIF_MISSING, table.concat(liste, ", "))
end

-- Au chargement : on ne prévient qu'une fois par version du jeu, pour ne pas répéter
-- le même avertissement à chaque connexion.
function V.auChargement()
  local liste = V.manquantes()
  if #liste == 0 or not RacineJournalOptions then return end
  local build = GetBuildInfo and select(2, GetBuildInfo()) or "?"
  local empreinte = tostring(build) .. ":" .. table.concat(liste, ",")
  if RacineJournalOptions.verifVue == empreinte then return end
  RacineJournalOptions.verifVue = empreinte
  print(string.format(L.VERIF_MISSING, table.concat(liste, ", ")))
end
