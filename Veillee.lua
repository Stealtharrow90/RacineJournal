-- La veillée : assis près d'un feu de camp, hors combat, le joueur se voit proposer
-- de relire le chapitre du jour. Une petite fenêtre, une fois par feu, jamais en continu.
-- Le jeu pose deux effets, reconnus à leur numéro (le même dans toutes les langues) :
-- « Feu de camp proche » tant qu'on est près d'un feu, et « Feu de camp accueillant »
-- quand on s'y assoit. Il faut les deux : passer ou rester debout ne suffit pas.
local _, ns = ...
local L = ns.L

local V = {}
ns.veillee = V

V.EFFET_PROCHE = 1283391 -- « Feu de camp proche » (relevés en jeu le 2026-12-24)
V.EFFET_ASSIS = 1229739  -- « Feu de camp accueillant »
local PAS = 5           -- secondes entre deux vérifications
local CALME = 2         -- vérifications de suite sans bouger avant de proposer
local ENTRE_DEUX = 1800 -- une proposition toutes les 30 minutes au plus
local VISIBLE = 20      -- secondes avant de disparaître
local DUREE_MIN = 10    -- minutes de jeu avant d'avoir une journée à raconter

local fenetre
local pres, calme, veille, derniere = false, 0, false, nil

local function aEffet(numero)
  if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return false end
  local ok, effet = pcall(C_UnitAuras.GetPlayerAuraBySpellID, numero)
  return ok and effet ~= nil
end

-- Assis près d'un feu ?
function V.auFeu()
  return aEffet(V.EFFET_PROCHE) and aEffet(V.EFFET_ASSIS)
end

-- La journée contient-elle de quoi faire un chapitre ? (fonction pure)
function V.aRaconter(j)
  if j.minutes < DUREE_MIN then return false end
  return j.q > 0 or j.niveaux > 0 or #j.zones > 0 or #j.morts > 0 or #j.premieres > 0 or #j.images > 0
end

local function journeeRacontable()
  local jour = ns.souvenirs.dernierJour(ns.db.log)
  return jour ~= nil and V.aRaconter(ns.souvenirs.journee(ns.db.log, jour, ns.db.session, time()))
end

local function creer()
  local f = ns.creerCadre("RacineJournalVeillee")
  local marge = ns.theme().marge or 0
  f:SetSize(340 + 2 * marge, 100 + 2 * marge)
  f:SetPoint("TOP", 0, -230)
  f:SetFrameStrata("HIGH")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f.titre:SetText(L.CAMP_TITLE)
  f.texte = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.texte:SetPoint("TOP", 0, -38 - marge)
  f.texte:SetWidth(300)
  ns.teinterTexte(f.texte)
  local lire = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  lire:SetSize(170, 22)
  lire:SetPoint("BOTTOM", 0, 14 + marge)
  lire:SetText(L.CAMP_READ)
  lire:SetScript("OnClick", function()
    f:Hide()
    ns.carte.ouvrirChronique()
  end)
  f:SetScript("OnHide", function() f.jeton = nil end)
  f:Hide()
  return f
end

function V.fermer() if fenetre then fenetre:Hide() end end

local function armer()
  local jeton = {}
  fenetre.jeton = jeton
  C_Timer.After(VISIBLE, function()
    if fenetre.jeton ~= jeton then return end
    if fenetre:IsMouseOver() then armer() return end
    fenetre:Hide()
  end)
end

function V.proposer()
  fenetre = fenetre or creer()
  fenetre.texte:SetText(L.CAMP_TEXT[math.random(#L.CAMP_TEXT)])
  fenetre:Show()
  armer()
end

-- Vérification régulière tant qu'on est assis au feu. Elle s'arrête quand on s'en va,
-- ou dès que la proposition est faite.
local function verifier()
  veille = false
  if not pres then return end
  local immobile = not GetUnitSpeed or GetUnitSpeed("player") == 0
  local libre = not (InCombatLockdown and InCombatLockdown())
    and not ns.carte.visible() and not ns.album.visible()
  calme = (immobile and libre) and calme + 1 or 0
  if calme >= CALME and ns.db and ns.db.session and journeeRacontable() then
    derniere = time()
    V.proposer()
    return
  end
  veille = true
  C_Timer.After(PAS, function() verifier() end)
end

-- L'effet du feu vient-il d'apparaître ou de disparaître ?
function V.surEffets()
  local maintenant = V.auFeu()
  if maintenant == pres then return end
  pres, calme = maintenant, 0
  if not pres then V.fermer() return end
  if veille or not (ns.options and ns.options.veillee) then return end
  if derniere and time() - derniere < ENTRE_DEUX then return end
  if not (C_Timer and C_Timer.After) then return end
  veille = true
  C_Timer.After(PAS, function() verifier() end)
end

if CreateFrame then
  local cadre = CreateFrame("Frame")
  if cadre.RegisterUnitEvent then
    pcall(cadre.RegisterUnitEvent, cadre, "UNIT_AURA", "player")
  end
  cadre:RegisterEvent("PLAYER_ENTERING_WORLD") -- déjà près d'un feu à la connexion ou après un /reload
  cadre:SetScript("OnEvent", function() V.surEffets() end)
end
