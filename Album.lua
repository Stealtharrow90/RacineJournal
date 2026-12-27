-- Album légendé : après une capture d'écran, une petite fenêtre propose une légende.
-- La légende entre dans le journal (ligne I : « Zone · légende ») et la chronique la cite.
-- Sans légende, rien n'est noté. La fenêtre ne prend jamais le clavier d'elle-même :
-- il faut cliquer dans le champ pour écrire (sinon le personnage cesserait d'avancer).
local _, ns = ...
local L = ns.L

local A = {}
ns.album = A

local MAX_LETTRES = 80  -- une légende, pas un récit
local VISIBLE = 12      -- secondes avant de disparaître si on ne s'en sert pas
local ATTENTE = 300     -- capture prise en combat : proposée après, si le combat dure moins

local fenetre
local attente           -- capture prise en combat : { quand, zone }

-- Légende propre : une seule ligne, sans code du jeu (|), sans espaces ni point final.
-- Renvoie nil si elle est vide.
function A.nettoyer(texte)
  local t = tostring(texte or ""):gsub("|", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if not t:find("%.%.%.$") then t = t:gsub("%.$", "") end
  if t == "" then return nil end
  return t
end

-- Note la légende dans le journal. Renvoie true si elle a été notée.
function A.garder(zone, texte)
  local legende = A.nettoyer(texte)
  if not legende then return false end
  ns.noter("I", (ns.souvenirs.nettoyerZone(zone) or "?") .. " · " .. legende)
  if ns.rafraichir then ns.rafraichir() end
  return true
end

local function creer()
  local f = ns.creerCadre("RacineJournalAlbum")
  local t = ns.theme()
  local marge = t.marge or 0
  f:SetSize(380 + 2 * marge, 104 + 2 * marge)
  f:SetPoint("TOP", 0, -230) -- sous la fenêtre surgissante des nouveautés
  f:SetFrameStrata("HIGH")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f.titre:SetText(L.ALBUM_TITLE)

  f.saisie = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  f.saisie:SetSize(336, 20)
  f.saisie:SetPoint("TOP", 2, -38 - marge)
  f.saisie:SetAutoFocus(false)
  f.saisie:SetMaxLetters(MAX_LETTRES)
  f.saisie:SetScript("OnEnterPressed", function() A.valider() end)
  f.saisie:SetScript("OnEscapePressed", function() f:Hide() end)
  f.saisie:SetScript("OnEditFocusLost", function() A.armer() end)

  f.aide = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.aide:SetPoint("BOTTOMLEFT", 20 + marge, 19 + marge)
  f.aide:SetText(L.ALBUM_HELP)
  ns.teinterTexte(f.aide)

  local garder = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  garder:SetSize(100, 22)
  garder:SetPoint("BOTTOMRIGHT", -18 - marge, 14 + marge)
  garder:SetText(L.ALBUM_KEEP)
  garder:SetScript("OnClick", function() A.valider() end)

  f:SetScript("OnHide", function()
    f.jeton = nil
    f.saisie:SetText("")
    f.saisie:ClearFocus()
  end)
  f:Hide()
  return f
end

-- La fenêtre disparaît seule, sauf si on écrit, si un texte est commencé ou si la
-- souris est dessus. Le jeton évite qu'un ancien minuteur ferme une fenêtre plus récente.
function A.armer()
  if not fenetre or not fenetre:IsShown() or not (C_Timer and C_Timer.After) then return end
  local jeton = {}
  fenetre.jeton = jeton
  C_Timer.After(VISIBLE, function()
    if fenetre.jeton ~= jeton then return end
    if fenetre.saisie:HasFocus() then return end -- réarmée quand le champ perd le clavier
    if fenetre:IsMouseOver() or (fenetre.saisie:GetText() or "") ~= "" then A.armer() return end
    fenetre:Hide()
  end)
end

function A.valider()
  if A.garder(fenetre.zone, fenetre.saisie:GetText()) then
    print("|cffd4a017" .. L.ADDON_NAME .. "|r " .. L.ALBUM_SAVED)
  end
  fenetre:Hide()
end

-- La fenêtre de légende est-elle à l'écran ? (Veillee.lua attend son tour)
function A.visible() return fenetre ~= nil and fenetre:IsShown() and true or false end

function A.proposer(zone)
  if ns.veillee then ns.veillee.fermer() end -- même place à l'écran
  fenetre = fenetre or creer()
  -- Une légende est en cours d'écriture : on ne la remplace pas.
  if fenetre:IsShown() and (fenetre.saisie:GetText() or "") ~= "" then return end
  fenetre.zone = zone
  fenetre:Show()
  A.armer()
end

local function zoneActuelle()
  local zone = GetZoneText and GetZoneText()
  if (not zone or zone == "") and GetRealZoneText then zone = GetRealZoneText() end
  return zone
end

-- Une capture vient d'être prise.
function A.capture()
  if not (ns.db and ns.options and ns.options.album) then return end
  if ns.carte and ns.carte.visible() then return end -- capture de la carte du jour elle-même
  if InCombatLockdown and InCombatLockdown() then
    attente = { quand = time(), zone = zoneActuelle() }
    return
  end
  A.proposer(zoneActuelle())
end

function A.finCombat()
  local a = attente
  attente = nil
  if a and time() - a.quand <= ATTENTE then A.proposer(a.zone) end
end

if CreateFrame then
  local cadre = CreateFrame("Frame")
  -- pcall : un événement absent d'une version du jeu ne doit pas bloquer l'addon.
  for _, e in ipairs({ "SCREENSHOT_STARTED", "SCREENSHOT_SUCCEEDED", "SCREENSHOT_FAILED", "PLAYER_REGEN_ENABLED" }) do
    pcall(cadre.RegisterEvent, cadre, e)
  end
  cadre:SetScript("OnEvent", function(_, evenement)
    if evenement == "PLAYER_REGEN_ENABLED" then A.finCombat() return end
    -- Captures à la suite : la fenêtre s'efface pendant la prise de vue.
    if fenetre then fenetre:SetAlpha(evenement == "SCREENSHOT_STARTED" and 0 or 1) end
    if evenement == "SCREENSHOT_SUCCEEDED" then A.capture() end
  end)
end
