-- Carte du jour : la journée du héros sur une page à capturer (Impr. écran) ou à
-- copier pour Discord. Ouverture : /rj carte, ou le bouton de l'onglet Journal.
local _, ns = ...
local L = ns.L

local C = {}
ns.carte = C

local LARGEUR = 440
local carte, copie

-- Données de la carte : journée de la dernière session, avec la session en cours.
local function donnees()
  local db = ns.db
  local jour = ns.souvenirs.dernierJour(db.log) or date("%Y-%m-%d")
  local j = ns.souvenirs.journee(db.log, jour, db.session, time())
  local xpMax = UnitXPMax("player") or 0
  local infos = {
    niv1 = UnitLevel("player"),
    xp1 = xpMax > 0 and math.floor(UnitXP("player") / xpMax * 100) or 0,
    jourAffiche = ns.dateAffichee(jour),
  }
  local feminin = UnitSex and UnitSex("player") == 3
  infos.nomTitre = ns.souvenirs.nomTitre(UnitName("player") or "?", j, feminin)
  local race = UnitRace and UnitRace("player") or ""
  local classe = UnitClass and UnitClass("player") or ""
  infos.sousTitre = string.format(L.CARD_SUBTITLE, infos.niv1 or 0, race, classe)
  return j, infos
end

local function texte(parent, modele, couleur)
  local fs = parent:CreateFontString(nil, "OVERLAY", modele)
  fs:SetJustifyH("CENTER")
  if couleur then fs:SetTextColor(couleur[1], couleur[2], couleur[3]) end
  return fs
end

local function creerCopie()
  local f = ns.creerCadre("RacineJournalCarteCopie")
  f:SetSize(LARGEUR + 40, 260)
  f:SetPoint("CENTER", 0, -40)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:EnableMouse(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "RacineJournalCarteCopie") end
  f.titre:SetText(L.CARD_COPY_TITLE)
  local marge = ns.theme().marge or 0
  local aide = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  aide:SetPoint("TOPLEFT", 20 + marge, -36 - marge / 2)
  aide:SetPoint("RIGHT", -20 - marge, 0)
  aide:SetJustifyH("LEFT")
  aide:SetText(ns.recolorer(L.CARD_COPY_HELP))
  ns.teinterTexte(aide)
  local defil = CreateFrame("ScrollFrame", "RacineJournalCarteCopieDefil", f, "UIPanelScrollFrameTemplate")
  defil:SetPoint("TOPLEFT", 22 + marge, -70 - marge / 2)
  defil:SetPoint("BOTTOMRIGHT", -42 - marge, 20 + marge / 2)
  f.saisie = CreateFrame("EditBox", nil, defil)
  f.saisie:SetMultiLine(true)
  f.saisie:SetAutoFocus(false)
  f.saisie:SetFontObject(ChatFontNormal or "GameFontHighlight")
  f.saisie:SetWidth(LARGEUR - 40 - 2 * marge)
  ns.teinterTexte(f.saisie)
  f.saisie:SetScript("OnEscapePressed", function() f:Hide() end)
  f.saisie:SetScript("OnTextChanged", function(self, parUtilisateur)
    if parUtilisateur then self:SetText(f.contenu or ""); self:HighlightText() end
  end)
  defil:SetScrollChild(f.saisie)
  f:Hide()
  return f
end

local function creer()
  local t = ns.theme()
  local f = ns.creerCadre("RacineJournalCarte")
  f:SetWidth(LARGEUR)
  f:SetPoint("CENTER", 0, 60)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if UISpecialFrames then table.insert(UISpecialFrames, "RacineJournalCarte") end
  local marge = ns.theme().marge or 0

  f.heros = texte(f, "GameFontNormalHuge", t.titre)
  f.heros:SetPoint("TOP", 0, -40 - marge / 2)
  f.sousTitre = texte(f, "GameFontHighlight")
  f.sousTitre:SetPoint("TOP", f.heros, "BOTTOM", 0, -6)
  ns.teinterTexte(f.sousTitre)

  local trait = f:CreateTexture(nil, "ARTWORK")
  trait:SetHeight(1)
  trait:SetPoint("TOPLEFT", f.sousTitre, "BOTTOMLEFT", -60, -10)
  trait:SetPoint("TOPRIGHT", f.sousTitre, "BOTTOMRIGHT", 60, -10)
  trait:SetColorTexture(t.trait[1], t.trait[2], t.trait[3], t.trait[4])

  f.corps = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  ns.policeContenu(f.corps)
  ns.teinterTexte(f.corps)
  f.corps:SetPoint("TOP", f.sousTitre, "BOTTOM", 0, -22)
  f.corps:SetWidth(LARGEUR - 60 - 2 * marge)
  f.corps:SetJustifyH("LEFT")
  f.corps:SetSpacing(3)

  -- Signature : visible sur chaque capture partagée.
  f.pied = texte(f, "GameFontDisableSmall")
  f.pied:SetPoint("BOTTOM", 0, 44 + marge / 2)
  f.pied:SetText(L.CARD_FOOTER)

  local function bouton(libelle, ancre, x, action)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(150, 22)
    b:SetPoint(ancre, x, 14 + marge / 2)
    b:SetText(libelle)
    b:SetScript("OnClick", action)
    return b
  end
  bouton(L.CARD_COPY, "BOTTOMLEFT", 16 + marge, function() C.copier() end)
  bouton(L.CLOSE, "BOTTOMRIGHT", -16 - marge, function() f:Hide() end)
  f:Hide()
  return f
end

function C.ouvrir()
  if not ns.db then return end
  carte = carte or creer()
  local j, infos = donnees()
  carte.titre:SetText(string.format(L.CARD_DATE, infos.jourAffiche))
  carte.heros:SetText(infos.nomTitre)
  carte.sousTitre:SetText(infos.sousTitre)
  local lignes = ns.souvenirs.lignesCarte(j, infos)
  carte.corps:SetText(table.concat(lignes, "\n"))
  local marge = ns.theme().marge or 0
  -- Hauteur du texte : celle que donne le jeu, ou au moins 18 points par ligne (juste
  -- après SetText, le jeu peut encore renvoyer une hauteur trop petite).
  local hauteur = math.max(carte.corps:GetStringHeight() or 0, #lignes * 18)
  -- En-tête (titre, nom, sous-titre, trait) ~ 125 ; pied et boutons ~ 80.
  carte:SetHeight(180 + marge + hauteur)
  carte:Show()
end

function C.basculer()
  if carte and carte:IsShown() then carte:Hide() else C.ouvrir() end
end

function C.copier()
  copie = copie or creerCopie()
  local j, infos = donnees()
  copie.contenu = ns.souvenirs.texteDiscord(j, infos)
  copie.saisie:SetText(copie.contenu)
  copie:Show()
  copie.saisie:SetFocus()
  copie.saisie:HighlightText() -- tout est sélectionné : il ne reste qu'à faire Ctrl+C
end
