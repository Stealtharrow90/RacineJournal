-- Fenêtre principale de Racine : Carnet de route : en-tête (portrait, niveau, barre
-- d'XP) et huit onglets (liste ONGLETS ci-dessous).
local _, ns = ...
local L = ns.L

local LARGEUR, HAUTEUR = 650, 480
local LARGEUR_TEXTE = LARGEUR - 60

local ICONES = {
  talents = "Interface\\Icons\\Ability_Marksmanship",
  sacs = "Interface\\Icons\\INV_Misc_Bag_08",
  reparer = "Interface\\Icons\\Trade_BlackSmithing",
  courrier = "Interface\\Icons\\INV_Letter_15",
  encheres = "Interface\\Icons\\INV_Misc_Coin_01",
  progression = "Interface\\Icons\\INV_Misc_PocketWatch_01",
}
local function icone(chemin) return "|T" .. chemin .. ":16:16:0:0|t " end
local function titreSection(texte) return "|cff80c0ff" .. texte .. "|r" end

-- État du personnage ---------------------------------------------------------

local function pointsTalentLibres()
  if C_ClassTalents and C_Traits and C_ClassTalents.GetActiveConfigID and C_Traits.GetTreeCurrencyInfo then
    local ok, total = pcall(function()
      local config = C_ClassTalents.GetActiveConfigID()
      local infos = config and C_Traits.GetConfigInfo(config)
      local somme = 0
      for _, arbre in ipairs(infos and infos.treeIDs or {}) do
        for _, monnaie in ipairs(C_Traits.GetTreeCurrencyInfo(config, arbre, false) or {}) do
          somme = somme + (monnaie.quantity or 0)
        end
      end
      return somme
    end)
    if ok then return total end
  end
  if UnitCharacterPoints then return UnitCharacterPoints("player") end
end

-- Places des sacs ordinaires (sac à dos et sacs 1 à 4). Les sacs de métier (herbes,
-- minerai…) ne prennent que certains objets : leurs places libres fausseraient
-- l'alerte « sacs presque pleins ». Le jeu donne leur type (0 = sac ordinaire).
function ns.placesSacs()
  local libres, total = 0, 0
  for sac = 0, 4 do
    local l, typeSac, t
    if C_Container and C_Container.GetContainerNumFreeSlots then
      l, typeSac = C_Container.GetContainerNumFreeSlots(sac)
      t = C_Container.GetContainerNumSlots(sac)
    elseif GetContainerNumFreeSlots then
      l, typeSac = GetContainerNumFreeSlots(sac)
      t = GetContainerNumSlots(sac)
    end
    if typeSac == nil or typeSac == 0 then
      libres, total = libres + (l or 0), total + (t or 0)
    end
  end
  return libres, total
end

function ns.piecesAbimees()
  local liste = {}
  if not GetInventoryItemDurability then return liste end
  for _, emplacement in ipairs(ns.EMPLACEMENTS) do
    local actuel, max = GetInventoryItemDurability(emplacement)
    if actuel and max and max > 0 and actuel / max < 0.25 then
      table.insert(liste, ns.libelleEmplacement(emplacement) .. " " .. math.floor(actuel / max * 100) .. " %")
    end
  end
  return liste
end

local function zone()
  local z = GetZoneText and GetZoneText() or ""
  return (z:gsub("%s*%b()$", "")) -- WoW Forever ajoute le nom anglais entre parenthèses
end

-- Conseils tirés du plan facultatif (RacinePlan) pour le niveau actuel.
local function conseilsDuPlan(niveau, points)
  local p = ns.planPersonnel()
  if type(p) ~= "table" then
    if not ns.talents.plan() then return {} end
    p = {} -- plan importé seul, sans plan personnel
  end
  local c = {}
  -- Un plan de talents importé (onglet Talents) remplace la partie talents de RacinePlan.
  if ns.talents.plan() then
    for _, conseil in ipairs(ns.talents.conseils(niveau, points) or {}) do table.insert(c, conseil) end
  -- Talents à placer maintenant : les derniers niveaux gagnés sans point dépensé.
  elseif p.talents and points and points > 0 then
    local aPlacer = {}
    for n = niveau - points + 1, niveau do
      if p.talents[n] then table.insert(aPlacer, p.talents[n]) end
    end
    if #aPlacer > 0 then table.insert(c, string.format(L.PLAN_PLACE, table.concat(aPlacer, ", "))) end
  end
  if ns.talents.plan() then -- luacheck: ignore 542 (talents du plan importé : déjà traités ci-dessus)
  elseif niveau >= (p.fin or 60) then
    table.insert(c, string.format(L.PLAN_DONE, niveau))
  elseif p.talents and p.talents[niveau + 1] then
    table.insert(c, string.format(L.PLAN_NEXT, niveau + 1, p.talents[niveau + 1]))
  end
  -- Maître de classe : le palier du niveau actuel, puis le prochain.
  if p.maitre then
    if p.maitre[niveau] then
      table.insert(c, string.format(L.PLAN_TRAINER_NOW, niveau, p.maitre[niveau]))
    end
    for n = niveau + 1, p.fin or 60 do
      if p.maitre[n] then
        table.insert(c, string.format(L.PLAN_TRAINER_NEXT, n, p.maitre[n]))
        break
      end
    end
  end
  -- Familier : le conseil de la tranche du niveau actuel.
  for _, f in ipairs(p.familier or {}) do
    if niveau >= f.de and niveau <= f.a then table.insert(c, string.format(L.PLAN_PET, f.texte)) end
  end
  return c
end

-- Onglet Accueil -------------------------------------------------------------

function ns.texteAccueil()
  local l = {}
  -- Nouveautés non lues (ventes, niveau…) : en tête, jusqu'à la fermeture de la fenêtre.
  local nouveautes = ns.notifs.lignes()
  if #nouveautes > 0 then
    table.insert(l, "|cffffd100" .. L.NEW .. "|r")
    for _, ligne in ipairs(nouveautes) do table.insert(l, ligne) end
    table.insert(l, " ")
  end
  table.insert(l, titreSection(L.NOW))
  local points = pointsTalentLibres()
  if points and points > 0 then
    table.insert(l, icone(ICONES.talents) .. "|cffffd100" .. string.format(L.TALENT_POINTS, points) .. "|r")
  end
  local libres, total = ns.placesSacs()
  if total > 0 then
    local texte = string.format(L.BAGS, libres, total)
    if libres < 5 then texte = "|cffff4040" .. texte .. "|r" end
    table.insert(l, icone(ICONES.sacs) .. texte)
  end
  local abimees = ns.piecesAbimees()
  if #abimees > 0 then
    table.insert(l, icone(ICONES.reparer) .. "|cffff4040" .. string.format(L.REPAIR, table.concat(abimees, ", ")) .. "|r")
  end
  if HasNewMail and HasNewMail() then
    table.insert(l, icone(ICONES.courrier) .. "|cffffd100" .. L.MAIL .. "|r")
  end
  local progression = ns.db.progression and ns.progression.resumeAccueil()
  if progression then table.insert(l, icone(ICONES.progression) .. progression) end
  local pensebetes = ns.notes.resumeAccueil()
  if pensebetes then table.insert(l, pensebetes) end
  local encheres = ns.encheres.resume()
  if encheres then table.insert(l, icone(ICONES.encheres) .. encheres) end

  -- Bilan de la dernière journée de jeu (la session en cours n'y entre pas).
  local b = ns.bilan(ns.db.log)
  if b then
    local titre, lignes = ns.texteBilan(b, date("%Y-%m-%d"), date("%Y-%m-%d", time() - 86400))
    table.insert(l, " ")
    table.insert(l, titreSection(titre))
    for _, ligne in ipairs(lignes) do table.insert(l, "• " .. ligne) end
  end

  local conseils = conseilsDuPlan(UnitLevel("player"), points)
  if #conseils > 0 then
    local titre = L.PLAN_TITLE
    local planPerso = ns.planPersonnel()
    if planPerso and planPerso.date then
      titre = titre .. " (" .. ns.dateAffichee(planPerso.date) .. ")"
    end
    table.insert(l, " ")
    table.insert(l, titreSection(titre))
    for _, conseil in ipairs(conseils) do table.insert(l, "• " .. conseil) end
  end
  return table.concat(l, "\n")
end

-- Onglet Journal -------------------------------------------------------------

local MAX_AFFICHEES = 300
local FILTRES = {
  { cle = "tout", texte = L.FILTER_ALL },
  { cle = "sessions", texte = L.FILTER_SESSIONS, codes = { S = true, F = true, N = true } },
  { cle = "equipement", texte = L.FILTER_GEAR, codes = { E = true } },
  { cle = "talents", texte = L.FILTER_TALENTS, codes = { T = true, A = true } },
  { cle = "metiers", texte = L.FILTER_PROFS, codes = { M = true } },
  { cle = "souvenirs", texte = L.FILTER_MEMORIES, codes = { Z = true, D = true, P = true, I = true } },
}
local COULEURS = { S = "80c0ff", F = "80c0ff", N = "ffd100", E = "40ff40", T = "ff80ff", A = "c0a0ff", M = "ffb060",
                  Z = "60d0a0", D = "ff6060", P = "ffd100", I = "80c0ff" }
local filtreActif = "tout"

-- Monnaie du journal (nouveau et ancien format) → « 1 po 19 pa 5 pc ».
local function monnaieLisible(texte)
  local function conv(m) return ns.orAffiche(ns.lireOr(m), m:sub(1, 1) == "+") end
  texte = texte:gsub("[+-]?%d+po%d+pa%d+pc", conv)
  return (texte:gsub("[+-]?%d+,%d+po", conv))
end

-- Lignes S et F rendues lisibles ; les autres codes sont déjà du texte.
local function texteLisible(code, texte)
  local souvenir = ns.souvenirs.texteLigne(code, texte)
  if souvenir then return souvenir end
  if code == "S" then
    local niv, xp, ilvl, reste = texte:match("^niv(%d+) xp(%d+)%% ilvl(%S+) (.*)$")
    if niv then
      local monnaie, lieu = reste:match("^(%S+) (.*)$")
      -- « ? » : le jeu n'a pas donné de niveau d'objet (personnage de bas niveau) ;
      -- on n'affiche alors pas ce morceau plutôt qu'un « niveau d'objet ? ».
      if ilvl == "?" then
        return string.format(L.J_START_NO_ILVL, tonumber(niv), tonumber(xp), monnaieLisible(monnaie or ""), lieu or "")
      end
      return string.format(L.J_START, tonumber(niv), tonumber(xp), ilvl,
        monnaieLisible(monnaie or ""), lieu or "")
    end
  elseif code == "F" then
    local duree, q, m, monnaie = texte:match("^(%S+) q(%d+) m(%d+) (%S+)")
    if duree then
      return string.format(L.J_END, duree, tonumber(q), tonumber(m), monnaieLisible(monnaie))
    end
  end
  return monnaieLisible(texte)
end

function ns.texteJournal(filtre)
  local codes
  for _, f in ipairs(FILTRES) do if f.cle == filtre then codes = f.codes end end
  local l, log = {}, ns.db.log
  for i = #log, 1, -1 do
    local jour, heure, code, texte = tostring(log[i]):match("^(%d%d%d%d%-%d%d%-%d%d) (%d%d:%d%d) (%u) (.*)$")
    if code and (not codes or codes[code]) then
      table.insert(l, string.format("|cff999999%s %s|r  |cff%s%s|r  %s", ns.dateAffichee(jour), heure,
        COULEURS[code] or "ffffff", L["CODE_" .. code], texteLisible(code, texte)))
      if #l >= MAX_AFFICHEES then
        table.insert(l, "|cff999999" .. string.format(L.JOURNAL_LIMIT, MAX_AFFICHEES) .. "|r")
        break
      end
    end
  end
  if #l == 0 then return L.JOURNAL_EMPTY end
  return table.concat(l, "\n")
end

-- Fenêtre ----------------------------------------------------------------------

local fenetre
local ongletActif = 1
-- Ordre de gauche à droite : le personnage aujourd'hui (accueil, progression, talents,
-- journal), puis l'argent (or, enchères), puis tout le compte (personnages).
-- Ailleurs, un onglet se désigne par sa clé : changer l'ordre ici ne casse rien.
local ONGLETS = {
  { cle = "accueil", texte = L.TAB_HOME, contenu = function() return ns.texteAccueil() end },
  { cle = "progression", texte = L.TAB_PROGRESS, contenu = function() return ns.progression.texte() end },
  { cle = "talents", texte = L.TAB_TALENTS, contenu = function() return ns.talents.texte() end, boutonsTalents = true },
  { cle = "journal", texte = L.TAB_JOURNAL, contenu = function() return ns.texteJournal(filtreActif) end, filtres = true },
  { cle = "notes", texte = L.TAB_NOTES, notes = true },
  { cle = "or", texte = L.TAB_GOLD, graphique = true },
  { cle = "encheres", texte = L.TAB_AH, contenu = function() return ns.encheres.texte() end },
  { cle = "personnages", texte = L.TAB_CHARACTERS, contenu = function() return ns.personnages.texte() end },
}

-- Numéro d'un onglet d'après sa clé (un numéro est accepté tel quel).
local function indiceOnglet(cle)
  if type(cle) == "number" then return cle end
  for i, o in ipairs(ONGLETS) do if o.cle == cle then return i end end
  return 1
end

local function montrer(objet, visible)
  if visible then objet:Show() else objet:Hide() end
end

local function afficherOnglet(i)
  i = indiceOnglet(i)
  ongletActif = i
  if ONGLETS[i].cle == "accueil" then fenetre.accueilVu = true end
  if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, fenetre, i) end
  ns.styliserOnglets(fenetre.Tabs, i) -- onglets plats en Sombre épuré
  local avecFiltres = ONGLETS[i].filtres
  for n, b in ipairs(fenetre.filtres) do
    montrer(b, avecFiltres)
    if b.SetEnabled then b:SetEnabled(FILTRES[n].cle ~= filtreActif) end -- le filtre actif est grisé
  end
  montrer(fenetre.boutonCarte, avecFiltres)
  local avecBoutons = ONGLETS[i].boutonsTalents
  for _, b in ipairs(fenetre.boutonsTalents) do montrer(b, avecBoutons) end
  if avecBoutons and fenetre.boutonsTalents[4].SetEnabled then
    fenetre.boutonsTalents[4]:SetEnabled(ns.talents.plan() ~= nil) -- Supprimer : seulement s'il y a un plan
  end
  -- Onglets à vue particulière (Or : graphique ; Notes : liste) à la place du texte.
  if fenetre.graphique then fenetre.graphique:Hide() end
  if fenetre.vueNotes then fenetre.vueNotes:Hide() end
  if ONGLETS[i].graphique then
    fenetre.defil:Hide()
    ns.argent.afficher()
    return
  end
  if ONGLETS[i].notes then
    fenetre.defil:Hide()
    ns.notes.afficher()
    return
  end
  fenetre.defil:Show()
  fenetre.defil:ClearAllPoints()
  fenetre.defil:SetPoint("TOPLEFT", 16 + (ns.theme().marge or 0), (avecFiltres or avecBoutons) and -132 or -106)
  fenetre.defil:SetPoint("BOTTOMRIGHT", -34, 12)
  fenetre.texte:SetText(ns.recolorer(ONGLETS[i].contenu())) -- couleurs adaptées au style
  fenetre.enfant:SetHeight((fenetre.texte:GetStringHeight() or 0) + 10)
  if fenetre.defil.SetVerticalScroll then fenetre.defil:SetVerticalScroll(0) end
end

local function majEnTete()
  local f = fenetre
  if SetPortraitTexture then SetPortraitTexture(f.portrait, "player") end
  local nomClasse, classe = "", nil
  if UnitClass then nomClasse, classe = UnitClass("player") end
  local couleur = classe and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classe]
  f.nom:SetText(UnitName("player") or "")
  if couleur then f.nom:SetTextColor(ns.assombrirCouleur(couleur.r, couleur.g, couleur.b)) end -- foncée sur le parchemin
  f.infos:SetText(string.format(L.HEADER_INFO, UnitLevel("player"), nomClasse or "", zone()))

  local xpMax = UnitXPMax("player") or 0
  if ns.auNiveauMax() then
    f.barreRepos:SetMinMaxValues(0, 1); f.barreRepos:SetValue(1)
    f.barreXP:SetMinMaxValues(0, 1); f.barreXP:SetValue(1)
    f.texteXP:SetText(L.MAX_LEVEL)
    return
  end
  local xp = UnitXP("player") or 0
  local repos = GetXPExhaustion and GetXPExhaustion() or 0
  f.barreRepos:SetMinMaxValues(0, xpMax)
  f.barreRepos:SetValue(math.min(xp + repos, xpMax))
  f.barreXP:SetMinMaxValues(0, xpMax)
  f.barreXP:SetValue(xp)
  local texte = string.format(L.XP_BAR, math.floor(xp / xpMax * 100))
  if repos > 0 then texte = texte .. string.format(L.XP_RESTED, math.floor(repos / xpMax * 100)) end
  f.texteXP:SetText(texte)
end

local function creerFenetre()
  local f = ns.creerCadre("RacineJournalFenetre") -- au style choisi (Themes.lua)
  fenetre = f
  f:SetSize(LARGEUR, HAUTEUR)
  local pos = ns.options.position
  if type(pos) == "table" and pos[1] then
    f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    f:SetPoint("CENTER", 0, 60)
  end
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, pointRelatif, x, y = self:GetPoint()
    ns.options.position = { point, pointRelatif, x, y } -- mémorisée pour la prochaine fois
  end)
  f.titre:SetText(L.ADDON_NAME)
  if UISpecialFrames then table.insert(UISpecialFrames, "RacineJournalFenetre") end -- Échap ferme
  -- Nouveautés lues seulement si l'accueil a été affiché pendant cette ouverture.
  f:SetScript("OnHide", function(self)
    if self.accueilVu then ns.notifs.toutLu() end
    self.accueilVu = false
  end)

  -- En-tête : portrait rond, nom aux couleurs de la classe, infos, barre d'XP.
  f.portrait = f:CreateTexture(nil, "ARTWORK")
  f.portrait:SetSize(56, 56)
  local marge = ns.theme().marge or 0 -- bordure épaisse : contenu écarté du cadre
  f.portrait:SetPoint("TOPLEFT", 14 + marge, -32 - marge / 2)
  if f.portrait.SetMask then pcall(f.portrait.SetMask, f.portrait, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end

  f.nom = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  local ombre = ns.theme().ombre
  if ombre then f.nom:SetShadowColor(ombre[1], ombre[2], ombre[3], ombre[4]) end
  f.nom:SetPoint("TOPLEFT", f.portrait, "TOPRIGHT", 12, -2)
  f.infos = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.teinterTexte(f.infos)
  f.infos:SetPoint("TOPLEFT", f.nom, "BOTTOMLEFT", 0, -4)

  local largeurBarre = LARGEUR - 110
  f.barreRepos = CreateFrame("StatusBar", nil, f)
  f.barreRepos:SetSize(largeurBarre, 14)
  f.barreRepos:SetPoint("TOPLEFT", f.infos, "BOTTOMLEFT", 0, -6)
  f.barreRepos:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  f.barreRepos:SetStatusBarColor(0.0, 0.39, 0.88, 0.5) -- XP reposée : bleu, comme la barre du jeu
  local fond = f.barreRepos:CreateTexture(nil, "BACKGROUND")
  fond:SetAllPoints()
  fond:SetColorTexture(0, 0, 0, 0.6)
  f.barreXP = CreateFrame("StatusBar", nil, f.barreRepos)
  f.barreXP:SetAllPoints()
  f.barreXP:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  f.barreXP:SetStatusBarColor(0.58, 0.0, 0.55) -- XP : violet, comme la barre du jeu
  f.texteXP = f.barreXP:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.texteXP:SetPoint("CENTER")

  local trait = f:CreateTexture(nil, "ARTWORK")
  trait:SetHeight(1)
  trait:SetPoint("TOPLEFT", 12, -98)
  trait:SetPoint("TOPRIGHT", -12, -98)
  local couleurTrait = ns.theme().trait
  trait:SetColorTexture(couleurTrait[1], couleurTrait[2], couleurTrait[3], couleurTrait[4])

  -- Boutons de filtre (onglet Journal).
  f.filtres = {}
  for i, filtre in ipairs(FILTRES) do
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(84, 20)
    b:SetPoint("TOPLEFT", 14 + (i - 1) * 86, -104)
    b:SetText(filtre.texte)
    if b.SetNormalFontObject then pcall(b.SetNormalFontObject, b, "GameFontNormalSmall") end
    b:SetScript("OnClick", function()
      filtreActif = filtre.cle
      afficherOnglet("journal")
    end)
    f.filtres[i] = b
  end

  -- Boutons de l'onglet Talents.
  f.boutonsTalents = {}
  for i, def in ipairs({
    { L.TAL_IMPORT_BUTTON, function() ns.talents.ouvrirImport() end },
    { L.TAL_PLAN_BUTTON, function() ns.talents.ouvrirPlanificateur() end },
    { L.TAL_EXPORT_BUTTON, function() ns.talents.ouvrirExport() end },
    { L.TAL_DELETE_BUTTON, function() ns.talents.demanderSuppression() end },
  }) do
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(105, 20)
    b:SetPoint("TOPLEFT", 14 + (i - 1) * 108, -104)
    b:SetText(def[1])
    if b.SetNormalFontObject then pcall(b.SetNormalFontObject, b, "GameFontNormalSmall") end
    b:SetScript("OnClick", def[2])
    f.boutonsTalents[i] = b
  end

  -- Onglet Journal : la carte du jour, à capturer ou à copier pour Discord.
  f.boutonCarte = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  f.boutonCarte:SetSize(96, 20)
  f.boutonCarte:SetPoint("TOPRIGHT", -14, -104)
  f.boutonCarte:SetText(L.CARD_BUTTON)
  if f.boutonCarte.SetNormalFontObject then pcall(f.boutonCarte.SetNormalFontObject, f.boutonCarte, "GameFontNormalSmall") end
  f.boutonCarte:SetScript("OnClick", function() ns.carte.basculer() end)

  -- Graphique de l'or (onglet Or), à la place de la zone de texte.
  f.graphique = ns.argent.creerGraphique(f)
  f.graphique:SetPoint("TOPLEFT", 16, -106)
  f.graphique:SetPoint("BOTTOMRIGHT", -16, 12)
  -- Liste des notes (onglet Notes), à la place de la zone de texte.
  f.vueNotes = ns.notes.creerVue(f)
  f.vueNotes:SetPoint("TOPLEFT", 16 + (ns.theme().marge or 0), -106)
  f.vueNotes:SetPoint("BOTTOMRIGHT", -16, 12)

  -- Zone de texte défilante (contenu de l'onglet).
  f.defil = CreateFrame("ScrollFrame", "RacineJournalDefilement", f, "UIPanelScrollFrameTemplate")
  f.enfant = CreateFrame("Frame", nil, f.defil)
  f.enfant:SetSize(LARGEUR_TEXTE, 10)
  f.defil:SetScrollChild(f.enfant)
  f.texte = f.enfant:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  ns.policeContenu(f.texte)
  ns.teinterTexte(f.texte)
  f.texte:SetPoint("TOPLEFT", 0, 0)
  f.texte:SetWidth(LARGEUR_TEXTE)
  f.texte:SetJustifyH("LEFT")
  f.texte:SetSpacing(3)

  -- Onglets sous la fenêtre.
  f.Tabs = {}
  for i, onglet in ipairs(ONGLETS) do
    local nom = "RacineJournalFenetreTab" .. i
    local okTab, b = pcall(CreateFrame, "Button", nom, f, "PanelTabButtonTemplate")
    if not okTab or not b then
      b = CreateFrame("Button", nom, f, "UIPanelButtonTemplate")
      b:SetSize(120, 22)
    end
    b:SetID(i)
    b:SetText(onglet.texte)
    if i == 1 then
      b:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 10, 2)
    else
      b:SetPoint("LEFT", f.Tabs[i - 1], "RIGHT", -6, 0)
    end
    if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, b, 0) end
    b:SetScript("OnClick", function() afficherOnglet(i) end)
    f.Tabs[i] = b
  end
  if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, f, #ONGLETS) end
end

-- Ouvre la fenêtre (à la connexion : sur l'Accueil).
function ns.afficherAccueil(onglet)
  if not fenetre then creerFenetre() end
  majEnTete()
  fenetre:Show()
  afficherOnglet(onglet or "accueil")
end

function ns.basculerFenetre()
  if fenetre and fenetre:IsShown() then
    fenetre:Hide()
  else
    ns.afficherAccueil(ongletActif)
  end
end

-- Rafraîchit l'onglet affiché (ex. relevé de l'hôtel de vente arrivé).
function ns.rafraichir()
  if fenetre and fenetre:IsShown() then afficherOnglet(ongletActif) end
end
