-- Nouveautés : quelques événements choisis (vente, expiration, niveau, sacs pleins,
-- équipement à réparer) sont mis en avant de trois façons :
--   1. une petite fenêtre surgissante en haut de l'écran (cliquable, disparaît seule) ;
--   2. un halo qui pulse et un compteur sur le bouton de la mini-carte ;
--   3. une section « Nouveau » en tête de l'accueil.
-- Elles restent « non lues » jusqu'à la fermeture de la fenêtre de l'addon,
-- et survivent à la déconnexion (une vente de la veille reste visible au retour).
-- Règle : jamais pour ce qui arrive en continu (or ramassé, XP, butin).
local _, ns = ...
local L = ns.L

local N = {}
ns.notifs = N

local MAX_NOUVEAUTES = 20
N.ICONES = {
  vente = "Interface\\Icons\\INV_Misc_Coin_01",
  expire = "Interface\\Icons\\INV_Misc_Coin_03",
  niveau = "Interface\\Icons\\Ability_Marksmanship",
  sacs = "Interface\\Icons\\INV_Misc_Bag_08",
  reparer = "Interface\\Icons\\Trade_BlackSmithing",
}

local function liste()
  ns.db.nouveautes = ns.db.nouveautes or {}
  return ns.db.nouveautes
end

function N.nonLues() return liste() end

-- Fenêtre surgissante --------------------------------------------------------

local surgissante
local function creerSurgissante()
  local f = CreateFrame("Button", "RacineJournalSurgissante", UIParent, "BackdropTemplate")
  f:SetSize(340, 52)
  f:SetPoint("TOP", 0, -140)
  f:SetFrameStrata("HIGH")
  local theme, cleTheme = ns.theme()
  if f.SetBackdrop then
    if cleTheme == "classique" then
      -- Style du jeu : bulle d'aide sombre à bordure dorée.
      f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
      f:SetBackdropColor(0.05, 0.05, 0.08, 0.92)
      f:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    else
      -- Style de l'addon (fond, image de page, bordure fine) : suit le style choisi.
      ns.habiller(f, true)
    end
  end
  f.icone = f:CreateTexture(nil, "ARTWORK")
  f.icone:SetSize(32, 32)
  f.icone:SetPoint("LEFT", 10, 0)
  f.titre = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.titre:SetPoint("TOPLEFT", f.icone, "TOPRIGHT", 10, 0)
  f.titre:SetText(L.ADDON_NAME)
  f.titre:SetTextColor(theme.titre[1], theme.titre[2], theme.titre[3])
  f.texte = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  ns.teinterTexte(f.texte)
  f.texte:SetPoint("TOPLEFT", f.titre, "BOTTOMLEFT", 0, -3)
  f.texte:SetWidth(270)
  f.texte:SetJustifyH("LEFT")
  -- Disparition : visible 6 s, puis fondu d'une seconde.
  f.fondu = f:CreateAnimationGroup()
  local alpha = f.fondu:CreateAnimation("Alpha")
  alpha:SetFromAlpha(1)
  alpha:SetToAlpha(0)
  alpha:SetDuration(1)
  alpha:SetStartDelay(6)
  f.fondu:SetScript("OnFinished", function() f:Hide() end)
  f:RegisterForClicks("AnyUp")
  f:SetScript("OnClick", function(self)
    self:Hide()
    ns.afficherAccueil("accueil")
  end)
  f:Hide()
  return f
end

local function montrerSurgissante(texte, icone)
  if not ns.options.notifs then return end
  surgissante = surgissante or creerSurgissante()
  surgissante.fondu:Stop()
  surgissante:SetAlpha(1)
  surgissante.icone:SetTexture(icone)
  surgissante.texte:SetText(ns.recolorer(texte))
  -- Hauteur : celle du jeu, ou une estimation (lignes + retours à la ligne ~45 caractères),
  -- car juste après SetText le jeu peut renvoyer une hauteur trop petite ; plus la marge
  -- du cadre (thème Parchemin).
  local lignes = 0
  for morceau in (tostring(texte) .. "\n"):gmatch("(.-)\n") do lignes = lignes + math.max(1, math.ceil(#morceau / 45)) end
  local hauteur = math.max(surgissante.texte:GetStringHeight() or 14, lignes * 14)
  surgissante:SetHeight(math.max(52, hauteur + 40 + (ns.theme().marge or 0)))
  surgissante:Show()
  surgissante.fondu:Play()
  -- Cliquable pendant ses 6 s d'affichage ; pendant le fondu, elle laisse passer les
  -- clics vers ce qu'il y a dessous. Le jeton évite qu'un ancien minuteur coupe la
  -- souris d'une fenêtre surgissante plus récente.
  surgissante:EnableMouse(true)
  local jeton = {}
  surgissante.jeton = jeton
  if C_Timer and C_Timer.After then
    C_Timer.After(6, function()
      if surgissante.jeton == jeton then surgissante:EnableMouse(false) end
    end)
  end
  if ns.options.son and PlaySound then
    pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081)
  end
end

-- Halo et compteur sur le bouton de la mini-carte ---------------------------

function N.majBouton()
  local b = ns.boutonCarte and ns.boutonCarte()
  if not b then return end
  if type(b.halo) ~= "table" then -- halo pas encore créé sur ce bouton
    -- Halo rond : la surbrillance ronde des boutons de mini-carte, trop pâle seule,
    -- superposée 3 fois en mode additif (les lumières s'ajoutent). Le tout dans un
    -- cadre enfant, au-dessus de la bordure, pour faire pulser les 3 copies ensemble.
    b.halo = CreateFrame("Frame", nil, b)
    b.halo:SetAllPoints()
    b.halo:SetFrameLevel((b:GetFrameLevel() or 0) + 5)
    for _ = 1, 3 do
      local t = b.halo:CreateTexture(nil, "OVERLAY")
      t:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
      t:SetBlendMode("ADD")
      t:SetVertexColor(1, 0.82, 0)
      t:SetSize(36, 36)
      t:SetPoint("CENTER", 0, 1)
    end
    b.pulsation = b.halo:CreateAnimationGroup()
    b.pulsation:SetLooping("BOUNCE")
    local a = b.pulsation:CreateAnimation("Alpha")
    a:SetFromAlpha(0.35)
    a:SetToAlpha(1)
    a:SetDuration(0.7)
    b.badge = CreateFrame("Frame", nil, b) -- compteur fixe, il ne pulse pas avec le halo
    b.badge:SetAllPoints()
    b.badge:SetFrameLevel((b:GetFrameLevel() or 0) + 6)
    b.compteur = b.badge:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.compteur:SetPoint("TOPRIGHT", 4, 4)
    b.compteur:SetTextColor(1, 0.25, 0.25)
    if b.compteur.SetFont then
      local police = b.compteur:GetFont()
      if police then b.compteur:SetFont(police, 13, "OUTLINE") end
    end
  end
  local n = #liste()
  if n > 0 then
    b.halo:Show()
    b.pulsation:Play()
    b.compteur:SetText(n)
    b.compteur:Show()
  else
    b.pulsation:Stop()
    b.halo:Hide()
    b.compteur:Hide()
  end
end

-- Ajout et lecture -----------------------------------------------------------

-- cle : facultative ; une nouveauté non lue de même clé est remplacée (pas de doublon).
function N.ajouter(texte, icone, cle)
  local l = liste()
  if cle then
    for i = #l, 1, -1 do
      if l[i].cle == cle then table.remove(l, i) end
    end
  end
  table.insert(l, { quand = time(), texte = texte, icone = icone, cle = cle })
  while #l > MAX_NOUVEAUTES do table.remove(l, 1) end
  montrerSurgissante(texte, icone)
  N.majBouton()
  if ns.rafraichir then ns.rafraichir() end
end

-- Appelé à la fermeture de la fenêtre : tout ce qui y a été vu est lu.
function N.toutLu()
  if not ns.db or #liste() == 0 then return end
  ns.db.nouveautes = {}
  N.majBouton()
end

-- Lignes de la section « Nouveau » de l'accueil.
function N.lignes()
  local l = {}
  for i = #liste(), 1, -1 do
    local n = liste()[i]
    table.insert(l, string.format("|T%s:16:16:0:0|t |cffffd100%s|r |cff999999(%s)|r",
      n.icone or N.ICONES.vente, n.texte, string.format(L.AGO, ns.duree(time() - n.quand))))
  end
  return l
end

-- Détections -------------------------------------------------------------------
-- Sacs et réparations : une seule alerte en passant le seuil, réarmée une fois réglé.

local alerteSacs, alerteReparer = false, false

function N.verifierSacs()
  if not ns.placesSacs then return end
  local libres, total = ns.placesSacs()
  if total == 0 then return end
  if libres <= 2 and not alerteSacs then
    alerteSacs = true
    N.ajouter(string.format(L.N_BAGS, libres), N.ICONES.sacs, "sacs")
  elseif libres >= 5 then
    alerteSacs = false
  end
end

function N.verifierReparations()
  if not ns.piecesAbimees then return end
  local abimees = ns.piecesAbimees()
  if #abimees > 0 and not alerteReparer then
    alerteReparer = true
    N.ajouter(string.format(L.N_REPAIR, table.concat(abimees, ", ")), N.ICONES.reparer, "reparer")
  elseif #abimees == 0 then
    alerteReparer = false
  end
end

-- Niveau gagné : points de talent à placer et conseil du plan s'il y en a un.
function N.niveau(niveau)
  local texte = string.format(L.N_LEVEL, niveau)
  local plan = ns.planPersonnel()
  local details = {}
  local conseilsTalents = niveau >= 10 and ns.talents.plan() and ns.talents.conseils(niveau, 1)
  if conseilsTalents and conseilsTalents[1] then
    table.insert(details, conseilsTalents[1]) -- plan importé : le point à placer maintenant
  elseif type(plan) == "table" and plan.talents and plan.talents[niveau] then
    table.insert(details, string.format(L.PLAN_PLACE, plan.talents[niveau]))
  elseif niveau >= 10 then
    table.insert(details, L.N_TALENT_POINT)
  end
  if type(plan) == "table" and plan.maitre and plan.maitre[niveau] then
    table.insert(details, string.format(L.PLAN_TRAINER_NOW, niveau, plan.maitre[niveau]))
  end
  if #details > 0 then texte = texte .. "\n" .. table.concat(details, "\n") end
  N.ajouter(texte, N.ICONES.niveau, "niveau")
end

-- À la connexion : l'état déjà connu (sacs pleins, pièces abîmées) est sur l'accueil,
-- inutile d'en faire une nouveauté ; on arme seulement les seuils.
function N.initialiser()
  -- Sacs et réparations décrivent un état : celui d'hier ne veut plus rien dire,
  -- le bloc « Maintenant » de l'accueil montre l'état actuel.
  local l = liste()
  for i = #l, 1, -1 do
    if l[i].cle == "sacs" or l[i].cle == "reparer" then table.remove(l, i) end
  end
  if ns.placesSacs then
    local libres, total = ns.placesSacs()
    alerteSacs = total > 0 and libres <= 2
  end
  if ns.piecesAbimees then alerteReparer = #ns.piecesAbimees() > 0 end
  N.majBouton()
end
