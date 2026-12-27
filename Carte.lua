-- Carte du jour : la journée du héros sur une page à capturer (Impr. écran) ou à
-- copier pour Discord. Ouverture : /rj carte, ou le bouton de l'onglet Journal.
local _, ns = ...
local L = ns.L

local C = {}
ns.carte = C

local LARGEUR = 440
local carte, copie
-- Journée affichée (nil = la plus récente) et mode : résumé ou chronique.
local jourChoisi, enChronique = nil, false
-- Mode démonstration (/rj carte demo) : une journée d'exemple, pour les captures.
-- Rien n'est écrit dans le journal du joueur.
local demo, demoAnglais = false, false

-- Journal d'exemple daté d'hier et d'aujourd'hui (zones de Kalimdor, niveau ~21).
function C.journalDemo()
  local hier, auj = date("%Y-%m-%d", time() - 86400), date("%Y-%m-%d")
  local function l(jour, heure, texte) return jour .. " " .. heure .. " " .. texte end
  -- Noms de lieux et de monstres dans la langue affichée.
  local n = demoAnglais
    and { orneval = "Ashenvale", serres = "Stonetalon Mountains", tarides = "The Barrens",
          brassenoire = "Blackfathom Deeps", totemique = "Foulweald Totemic",
          legende = "The view was worth the climb",
          bottes = "Feet: Worn Boots > Traveler's Boots (25)", ceinture = "Waist: Linen Belt > Scaled Belt (27)" }
    or { orneval = "Orneval", serres = "Serres-Rocheuses", tarides = "Les Tarides",
         brassenoire = "Profondeurs de Brassenoire", totemique = "Totémique Vile-sylve",
         legende = "La vue valait bien la montée",
         bottes = "Pieds: Bottes usées > Bottes de voyageur (25)", ceinture = "Taille: Ceinture de lin > Ceinture en écailles (27)" }
  return {
    l(hier, "20:10", "S niv21 xp40% ilvl29 3po80pa0pc " .. n.orneval),
    l(hier, "21:05", "F 0h55 q5 m0 +0po30pa0pc ilvl29"),
    l(auj, "19:40", "S niv21 xp82% ilvl30 4po10pa0pc " .. n.orneval),
    l(auj, "19:58", "Z " .. n.serres),
    l(auj, "20:15", "P vol"),
    l(auj, "20:25", "I " .. n.serres .. " · " .. n.legende),
    l(auj, "20:40", "D niv21 " .. n.serres .. " · " .. n.totemique),
    l(auj, "21:02", "N niv22"),
    l(auj, "21:20", "E " .. n.bottes),
    l(auj, "21:35", "Z " .. n.tarides),
    l(auj, "21:50", "P donjon " .. n.brassenoire),
    l(auj, "22:20", "D niv22 " .. n.brassenoire),
    l(auj, "22:30", "E " .. n.ceinture),
    l(auj, "22:41", "N niv23"),
    l(auj, "22:45", "F 3h05 q14 m2 +2po15pa40pc ilvl32"),
  }
end

local function journal() return demo and C.journalDemo() or ns.db.log end

-- Jours joués, et rang du jour affiché dans cette liste.
local function jourAffiche()
  local jours = ns.souvenirs.jours(journal())
  if #jours == 0 then return date("%Y-%m-%d"), jours, 1 end
  for i, jour in ipairs(jours) do
    if jour == jourChoisi then return jour, jours, i end
  end
  return jours[#jours], jours, #jours
end

-- Données de la carte : la journée choisie (la plus récente par défaut), avec la
-- session en cours si c'est aujourd'hui.
local function donnees()
  local db = ns.db
  local jour, jours, rang = jourAffiche()
  local j = ns.souvenirs.journee(journal(), jour, not demo and db.session or nil, time())
  local dernier = rang == #jours
  local infos = { jourAffiche = ns.dateAffichee(jour), premier = rang <= 1, dernier = dernier }
  if dernier and not demo then
    local xpMax = UnitXPMax("player") or 0
    infos.niv1 = UnitLevel("player")
    infos.xp1 = xpMax > 0 and math.floor(UnitXP("player") / xpMax * 100) or 0
  elseif j.niv0 then
    infos.niv1 = j.niv0 + j.niveaux -- niveau à la fin de cette journée-là
  end
  local feminin = UnitSex and UnitSex("player") == 3
  infos.nom, infos.feminin = UnitName("player") or "?", feminin
  infos.nomTitre = ns.souvenirs.nomTitre(infos.nom, j, feminin)
  local race = UnitRace and UnitRace("player") or ""
  local classe = UnitClass and UnitClass("player") or ""
  if demoAnglais then
    -- Noms anglais du jeu (2e valeur) : « NightElf » → « Night Elf », « HUNTER » → « Hunter ».
    race = select(2, UnitRace("player")) or race
    race = race:gsub("(%l)(%u)", "%1 %2")
    classe = (select(2, UnitClass("player")) or classe):lower():gsub("^%l", string.upper)
    infos.jourAffiche = jour
  end
  infos.sousTitre = string.format(L.CARD_SUBTITLE, infos.niv1 or 0, race, classe)
  infos.chronique = ns.chronique.chapitre(j, infos)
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
  if t.texte[1] < 0.5 then
    -- Thème clair (parchemin) : l'ombre noire du gros texte rend le titre boueux ;
    -- sans ombre, et d'un brun un peu plus vif.
    f.heros:SetShadowOffset(0, 0)
    f.heros:SetTextColor(0.6, 0.24, 0.04)
  end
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
  -- Fermer la carte rend sa langue au reste de Racine (après une démo en anglais).
  f:HookScript("OnHide", function() if demoAnglais then demoAnglais = false; ns.forcerAnglais(false) end end)

  -- Trois boutons de même largeur, séparés de 10 px (avant : collés les uns aux autres).
  local largeurBouton = math.floor((LARGEUR - 32 - 2 * marge - 20) / 3)
  local function bouton(libelle, ancre, x, action)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(largeurBouton, 22)
    b:SetPoint(ancre, x, 14 + marge / 2)
    b:SetText(libelle)
    b:SetScript("OnClick", action)
    return b
  end
  f.boutonCopier = bouton(L.CARD_COPY, "BOTTOMLEFT", 16 + marge, function() C.copier() end)
  f.boutonFermer = bouton(L.CLOSE, "BOTTOMRIGHT", -16 - marge, function() f:Hide() end)
  -- Bascule résumé / chronique, au milieu.
  f.mode = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  f.mode:SetSize(largeurBouton, 22)
  f.mode:SetPoint("BOTTOM", 0, 14 + marge / 2)
  f.mode:SetScript("OnClick", function() enChronique = not enChronique; C.afficher() end)
  -- Flèches : journée précédente / suivante.
  local function fleche(texteFleche, ancre, x, pas)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(28, 20)
    b:SetPoint(ancre, x, -40 - marge / 2)
    b:SetText(texteFleche)
    b:SetScript("OnClick", function()
      local _, jours, rang = jourAffiche()
      jourChoisi = jours[rang + pas] or jourChoisi
      C.afficher()
    end)
    return b
  end
  f.avant = fleche("<", "TOPLEFT", 16 + marge, -1)
  f.apres = fleche(">", "TOPRIGHT", -16 - marge, 1)
  f:Hide()
  return f
end

-- Remplit la carte avec la journée choisie, en résumé ou en chronique.
function C.afficher()
  local j, infos = donnees()
  carte.titre:SetText(string.format(L.CARD_DATE, infos.jourAffiche))
  carte.pied:SetText(L.CARD_FOOTER)
  carte.boutonCopier:SetText(L.CARD_COPY)
  carte.boutonFermer:SetText(L.CLOSE)
  carte.heros:SetText(infos.nomTitre)
  carte.sousTitre:SetText(infos.sousTitre)
  carte.avant:SetEnabled(not infos.premier)
  carte.apres:SetEnabled(not infos.dernier)
  carte.mode:SetText(enChronique and L.CARD_SUMMARY or L.CARD_CHRONICLE)
  local lignes, hauteurMin
  if enChronique then
    lignes = infos.chronique
    -- Un paragraphe fait plusieurs lignes à l'écran : environ 55 caractères par ligne.
    hauteurMin = 0
    for _, p in ipairs(lignes) do hauteurMin = hauteurMin + (math.ceil(#p / 72) + 1) * 17 end
    carte.corps:SetText(table.concat(lignes, "\n\n"))
  else
    lignes = ns.souvenirs.lignesCarte(j, infos)
    hauteurMin = #lignes * 18
    carte.corps:SetText(table.concat(lignes, "\n"))
  end
  local marge = ns.theme().marge or 0
  -- Hauteur du texte : celle que donne le jeu, ou l'estimation (juste après SetText,
  -- le jeu peut encore renvoyer une hauteur trop petite).
  local hauteur = math.max(carte.corps:GetStringHeight() or 0, hauteurMin)
  -- En-tête (titre, nom, sous-titre, trait) ~ 125 ; pied et boutons ~ 80.
  carte:SetHeight(180 + marge + hauteur)
end

-- Ouvre la carte sur la journée la plus récente.
function C.ouvrir(enDemo, enAnglais)
  if not ns.db then return end
  carte = carte or creer()
  demo = enDemo and true or false
  demoAnglais = demo and enAnglais and true or false
  ns.forcerAnglais(demoAnglais)
  jourChoisi = nil
  C.afficher()
  carte:Show()
end

-- La carte est-elle à l'écran ? (Album.lua : pas de légende pour une capture de la carte)
function C.visible() return carte ~= nil and carte:IsShown() and true or false end

function C.basculer(enDemo, enAnglais)
  if carte and carte:IsShown() then carte:Hide() else C.ouvrir(enDemo, enAnglais) end
end

-- Ouvre directement le chapitre du jour (Veillee.lua).
function C.ouvrirChronique()
  enChronique = true
  C.ouvrir()
end

function C.copier()
  copie = copie or creerCopie()
  local j, infos = donnees()
  if enChronique then
    copie.contenu = string.format("**%s** · %s\n%s\n\n%s\n\n_%s_", infos.nomTitre, infos.sousTitre,
      string.format(L.CARD_DATE, infos.jourAffiche), table.concat(infos.chronique, "\n\n"), L.CARD_FOOTER)
  else
    copie.contenu = ns.souvenirs.texteDiscord(j, infos)
  end
  copie.saisie:SetText(copie.contenu)
  copie:Show()
  copie.saisie:SetFocus()
  copie.saisie:HighlightText() -- tout est sélectionné : il ne reste qu'à faire Ctrl+C
end
