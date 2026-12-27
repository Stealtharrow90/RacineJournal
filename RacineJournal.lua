-- Racine : Carnet de route — historique compact du personnage, une ligne par événement.
-- Le jeu écrit RacineJournalDB dans SavedVariables à la déconnexion ou après un /reload.
--
-- Format d'une ligne : "AAAA-MM-JJ HH:MM CODE texte" (format stable : d'autres outils le lisent)
--   S  début de session : niveau, % d'XP, niveau d'objet, or (1po19pa5pc), zone
--   F  fin de session   : durée, quêtes rendues (q), morts (m), or gagné
--   N  nouveau niveau
--   E  équipement : emplacement: ancien > nouveau (niveau d'objet)
--   T  talent : nom rang/max
--   A  sort appris : nom (rang)
--   M  métier : nom et rang (à l'apprentissage, puis tous les 25 points)
--   Z, D, P, I  souvenirs : zone, mort, première fois, image légendée (voir Souvenirs.lua)
--
-- Plan par niveau facultatif : si un autre addon définit la table globale RacinePlan
-- (voir README), la fenêtre d'accueil en affiche ce qui concerne le niveau actuel.

local NOM_ADDON, ns = ...
local L = ns.L

-- Plan personnel (RacinePlan), seulement pour le personnage ou la classe qu'il désigne
-- (champs personnage et classe, facultatifs) : un addon activé l'est pour tout le
-- compte, et le plan d'un chasseur ne doit pas s'afficher sur un paladin.
function ns.planPersonnel()
  local p = RacinePlan
  if type(p) ~= "table" then return nil end
  if p.personnage and p.personnage ~= UnitName("player") then return nil end
  if p.classe and UnitClass and select(2, UnitClass("player")) ~= p.classe then return nil end
  return p
end

local MAX_LIGNES = 1500 -- au-delà, les plus anciennes lignes sont supprimées
local VERSION = 5       -- version du format de sauvegarde (voir MIGRATIONS)
local cadre = CreateFrame("Frame")
local db                -- journal du personnage (RacineJournalDB)
local options           -- réglages communs à tous les personnages (RacineJournalOptions)
local pret = false      -- faux tant que la connexion n'est pas terminée
local derniereMort      -- heure (time()) du dernier PLAYER_DEAD pris en compte

-- Exécute f après quelques secondes (les infos du jeu arrivent en retard à la connexion).
local function apresDelai(secondes, f)
  if C_Timer and C_Timer.After then
    C_Timer.After(secondes, f)
  else
    f()
  end
end

-- Emplacements suivis (4 = chemise et 19 = tabard sont ignorés).
local EMPLACEMENTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
local SUIVI = {}
for _, emplacement in ipairs(EMPLACEMENTS) do SUIVI[emplacement] = true end
local function libelleEmplacement(emplacement) return L["SLOT_" .. emplacement] end
ns.EMPLACEMENTS, ns.libelleEmplacement = EMPLACEMENTS, libelleEmplacement

-- Sauvegarde ---------------------------------------------------------------
-- Règle : on ne supprime jamais le journal d'un joueur. Quand le format change,
-- on monte VERSION et on ajoute ici la fonction qui convertit l'ancien format.

local MIGRATIONS = {
  -- 4 : les talents déjà présents au tout premier passage ne sont plus notés
  -- (sinon le bilan compterait tout l'arbre comme « placé le premier jour »).
  -- Un journal existant a déjà fait ce premier passage.
  [4] = function(d) d.talentsInit = true end,
  -- 5 : jusqu'à la 1.1.1, un vol pouvait être noté comme « première monture ». Sous le
  -- niveau 40, on oublie ce souvenir pour que la vraie première monture soit notée un
  -- jour. La ligne du journal reste : on ne supprime rien chez le joueur.
  [5] = function(d)
    if type(d.premieres) ~= "table" or not d.premieres.monture then return end
    local niveau
    for _, ligne in ipairs(d.log or {}) do
      niveau = tonumber(tostring(ligne):match("^%S+ %S+ S niv(%d+)")) or niveau
    end
    if niveau and niveau < 40 then d.premieres.monture = nil end
  end,
}

local function chargerSauvegarde()
  if type(RacineJournalDB) ~= "table" then RacineJournalDB = { v = VERSION } end
  db = RacineJournalDB
  local v = tonumber(db.v) or 0
  if v > VERSION then
    -- Données d'une version plus récente de l'addon : on les garde telles quelles.
    print(L.NEWER_DATA)
  else
    for numero = v + 1, VERSION do
      if MIGRATIONS[numero] then MIGRATIONS[numero](db) end
    end
    db.v = VERSION
  end
  db.log = db.log or {}
  db.equip = db.equip or {}
  db.talents = db.talents or {}
  db.metiers = db.metiers or {}
  db.diag = nil -- diagnostic des talents du développement, plus utilisé

  if type(RacineJournalOptions) ~= "table" then RacineJournalOptions = {} end
  options = RacineJournalOptions
  if options.accueil == nil then options.accueil = true end
  if options.boutonCarte == nil then options.boutonCarte = true end
  if options.notifs == nil then options.notifs = true end
  if options.son == nil then options.son = true end
  if options.album == nil then options.album = true end
  if options.veillee == nil then options.veillee = true end
  ns.options = options
  ns.rapport.charger() -- erreurs notées pour le rapport de bug
  ns.db = db
end

-- Outils ---------------------------------------------------------------

local function noter(code, texte)
  table.insert(db.log, date("%Y-%m-%d %H:%M") .. " " .. code .. " " .. texte)
  while #db.log > MAX_LIGNES do
    table.remove(db.log, 1)
  end
end

ns.noter = function(code, texte) noter(code, texte) end -- pour Souvenirs.lua

-- Appelle f sans laisser une erreur interrompre la suite : l'erreur est quand même
-- signalée (affichage du jeu, capture pour /rj bug), mais les étapes suivantes ont lieu.
local function sur(f, ...)
  local ok, erreur = pcall(f, ...)
  if not ok and geterrorhandler then geterrorhandler()(erreur) end
end

local function enregistrer(evenement)
  -- pcall : certains événements n'existent pas dans toutes les versions du jeu.
  pcall(cadre.RegisterEvent, cadre, evenement)
end

-- Équipement -------------------------------------------------------------

-- Renvoie nom, niveau ; ou false si l'objet existe mais n'est pas encore chargé.
local function infosObjet(emplacement)
  local lien = GetInventoryItemLink("player", emplacement)
  if not lien then return nil end
  local nom = lien:match("%[(.-)%]")
  if not nom or nom == "" then return false end
  local niveau
  if C_Item and C_Item.GetDetailedItemLevelInfo then
    niveau = C_Item.GetDetailedItemLevelInfo(lien)
  elseif GetDetailedItemLevelInfo then
    niveau = GetDetailedItemLevelInfo(lien)
  end
  return nom, niveau
end

-- Renvoie false si l'objet n'est pas encore chargé (il faudra réessayer).
-- silencieux : le jeu a changé de langue, les mêmes pièces portent un autre nom ; on
-- retient les nouveaux noms sans les noter comme de nouvelles pièces.
local function verifierEmplacement(emplacement, initial, silencieux)
  local libelle = libelleEmplacement(emplacement)
  local nom, niveau = infosObjet(emplacement)
  if nom == false then return false end
  local ancien = db.equip[emplacement]
  if nom == ancien then return true end
  db.equip[emplacement] = nom
  if silencieux then return true end
  local nouveau = nom and (nom .. " (" .. (niveau or "?") .. ")") or "-"
  if initial then
    if nom then noter("E", libelle .. ": " .. nouveau) end
  else
    noter("E", libelle .. ": " .. (ancien or "-") .. " > " .. nouveau)
    if nom and GetInventoryItemQuality then
      ns.souvenirs.objetEquipe(db, noter, GetInventoryItemQuality("player", emplacement), nom)
    end
  end
  return true
end

-- Vérifie tous les emplacements ; réessaie toutes les 2 s ceux pas encore chargés (10 essais).
local function verifierEquipement(initial, silencieux, essai)
  essai = essai or 1
  local toutPret = true
  for _, emplacement in ipairs(EMPLACEMENTS) do
    if verifierEmplacement(emplacement, initial, silencieux) == false then toutPret = false end
  end
  if not toutPret and essai < 10 then
    apresDelai(2, function() verifierEquipement(initial, silencieux, essai + 1) end)
  end
end

local function verifierUnEmplacement(emplacement, essai)
  if not SUIVI[emplacement] then return end
  essai = essai or 1
  if verifierEmplacement(emplacement, false) == false and essai < 10 then
    apresDelai(1, function() verifierUnEmplacement(emplacement, essai + 1) end)
  end
end

-- Talents ------------------------------------------------------------------
-- Au tout premier passage (db.talentsInit absent), on mémorise l'arbre sans rien noter.

local function nomSortSimple(idSort)
  if not idSort then return nil end
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(idSort) end
  if GetSpellInfo then return (GetSpellInfo(idSort)) end
end

local function noterTalent(cle, rang, nom, rangMax)
  db.talents[cle] = rang
  if db.talentsInit then noter("T", nom .. " " .. rang .. "/" .. (rangMax or "?")) end
end

-- Système moderne (C_ClassTalents / C_Traits), utilisé par WoW Forever.
-- Renvoie true si l'arbre a pu être lu.
local function verifierTalentsModernes()
  local config = C_ClassTalents.GetActiveConfigID()
  if not config then return false end
  local infosConfig = C_Traits.GetConfigInfo(config)
  if not infosConfig or not infosConfig.treeIDs then return false end
  for _, arbre in ipairs(infosConfig.treeIDs) do
    for _, noeud in ipairs(C_Traits.GetTreeNodes(arbre) or {}) do
      local infos = C_Traits.GetNodeInfo(config, noeud)
      if infos and infos.maxRanks and infos.maxRanks > 0 then
        -- ranksPurchased = points dépensés (sans les rangs offerts) ; sinon rang actif.
        local rang = infos.ranksPurchased or infos.activeRank or 0
        local cle = "n" .. noeud
        if rang ~= (db.talents[cle] or 0) then
          local entree = infos.activeEntry and infos.activeEntry.entryID
            or (infos.entryIDs and infos.entryIDs[1])
          local nom
          if entree then
            local infosEntree = C_Traits.GetEntryInfo(config, entree)
            local definition = infosEntree and infosEntree.definitionID
              and C_Traits.GetDefinitionInfo(infosEntree.definitionID)
            if definition then
              nom = definition.overrideName or nomSortSimple(definition.spellID)
            end
          end
          noterTalent(cle, rang, nom or ("#" .. noeud), infos.maxRanks)
        end
      end
    end
  end
  return true
end

-- Système classique (onglets de talents). Renvoie true si l'arbre a pu être lu.
local function verifierTalentsClassiques()
  if not (GetNumTalentTabs and GetNumTalents and GetTalentInfo) then return false end
  for onglet = 1, GetNumTalentTabs() do
    for i = 1, GetNumTalents(onglet) do
      local nom, _, _, _, rang, rangMax = GetTalentInfo(onglet, i)
      if type(nom) == "number" then return false end -- API différente : on abandonne
      local cle = onglet .. ":" .. i
      if type(nom) == "string" and rang and rang ~= (db.talents[cle] or 0) then
        noterTalent(cle, rang, nom, rangMax)
      end
    end
  end
  return true
end

local function verifierTalents()
  local lu
  if C_ClassTalents and C_Traits and C_ClassTalents.GetActiveConfigID then
    local ok, resultat = pcall(verifierTalentsModernes) -- une erreur ici ne doit pas casser l'addon
    lu = ok and resultat
  else
    lu = verifierTalentsClassiques()
  end
  if lu then db.talentsInit = true end
end

-- Sorts --------------------------------------------------------------------

local function noterSort(idSort)
  if not idSort then return end
  local nom = nomSortSimple(idSort)
  local rang
  if C_Spell and C_Spell.GetSpellSubtext then
    rang = C_Spell.GetSpellSubtext(idSort)
  elseif GetSpellSubtext then
    rang = GetSpellSubtext(idSort)
  end
  if not nom then return end
  if rang and rang ~= "" then
    noter("A", nom .. " (" .. rang .. ")")
  else
    noter("A", nom)
  end
end

-- Métiers ------------------------------------------------------------------

local function verifierMetiers()
  -- Métiers notés dans une autre langue : repris sous leur nom actuel.
  for autre, nom in pairs(ns.METIERS_TRADUITS) do
    local rang = db.metiers[autre]
    if rang then
      db.metiers[nom] = math.max(rang, db.metiers[nom] or 0)
      db.metiers[autre] = nil
    end
  end
  local trouves = {}
  if GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local nom, entete, _, rang = GetSkillLineInfo(i)
      if not entete and ns.METIERS[nom] and rang then trouves[nom] = rang end
    end
  elseif GetProfessions and GetProfessionInfo then
    for _, index in pairs({ GetProfessions() }) do
      local nom, _, rang = GetProfessionInfo(index)
      if nom and rang then trouves[nom] = rang end
    end
  end
  for nom, rang in pairs(trouves) do
    local ancien = db.metiers[nom]
    if not ancien or math.floor(rang / 25) > math.floor(ancien / 25) then
      noter("M", nom .. " " .. rang)
    end
    db.metiers[nom] = rang
  end
end

-- Sessions -----------------------------------------------------------------

-- Plusieurs façons de lire la zone : la première qui répond gagne.
-- Nom tel que le jeu le donne, avec le nom anglais entre parenthèses s'il y est.
local function zoneBrute()
  local zone = GetZoneText and GetZoneText()
  if (not zone or zone == "") and GetRealZoneText then zone = GetRealZoneText() end
  if (not zone or zone == "") and C_Map and C_Map.GetBestMapForUnit then
    local carte = C_Map.GetBestMapForUnit("player")
    local infos = carte and C_Map.GetMapInfo(carte)
    zone = infos and infos.name
  end
  if not zone or zone == "" then return "?" end
  return zone
end

-- WoW Forever ajoute le nom anglais entre parenthèses : « Sombrivage (Darkshore) ».
local function zoneActuelle()
  return (zoneBrute():gsub("%s*%b()$", ""))
end

-- Niveau d'objet moyen équipé (nil si l'API n'existe pas).
local function niveauObjetMoyen()
  if not GetAverageItemLevel then return nil end
  local _, equipe = GetAverageItemLevel()
  if equipe and equipe > 0 then return math.floor(equipe + 0.5) end
end

local function debutSession()
  local argent = GetMoney()
  local ilvl = niveauObjetMoyen()
  db.session = { debut = time(), or0 = argent, orActuel = argent, ilvl = ilvl, q = 0, m = 0 }
  local xpMax = UnitXPMax("player") or 0
  local pct = xpMax > 0 and math.floor(UnitXP("player") / xpMax * 100) or 0
  noter("S", "niv" .. UnitLevel("player") .. " xp" .. pct .. "% ilvl" .. (ilvl or "?") .. " "
    .. ns.orJournal(argent) .. " " .. zoneActuelle())
end

local function finSession()
  local s = db.session
  if not s then return end
  local minutes = math.floor((time() - s.debut) / 60)
  -- À la déconnexion, GetMoney() peut renvoyer 0 : on garde le dernier montant connu.
  local argent = s.orActuel or s.or0
  noter("F", string.format("%dh%02d q%d m%d %s ilvl%s", math.floor(minutes / 60), minutes % 60,
    s.q, s.m, ns.orJournal(argent - s.or0, true), tostring(s.ilvl or "?")))
  db.dernierF = #db.log
end

-- Souvenirs : premier passage (ce qui a été vécu avant cette version ne compte pas
-- comme une première fois), puis la zone d'arrivée.
local function demarrerSouvenirs()
  local qualites = {}
  if GetInventoryItemQuality then
    for _, emplacement in ipairs(EMPLACEMENTS) do
      local q = GetInventoryItemQuality("player", emplacement)
      if q then table.insert(qualites, q) end
    end
  end
  ns.souvenirs.initialiser(db, UnitLevel("player"), qualites, zoneActuelle())
  ns.souvenirs.demarrerCombat()
  ns.souvenirs.lieu(db, noter, zoneBrute())
end

-- Bouton autour de la mini-carte -------------------------------------------
-- Clic : ouvrir ou fermer la fenêtre ; glisser : le déplacer autour de la carte.

local boutonCarte

-- Place le bouton sur le bord de la mini-carte, avec la même règle que les
-- boutons des autres addons (bibliothèque LibDBIcon) pour être aligné avec eux :
-- centre du bouton 5 unités à l'extérieur du bord ; cercle ou carré selon
-- GetMinimapShape() (ElvUI déclare "SQUARE").
local ECART_BORD = 5
local function placerBoutonCarte()
  local angle = math.rad(db.angleCarte or 225)
  local x, y = math.cos(angle), math.sin(angle)
  local forme = GetMinimapShape and GetMinimapShape() or "ROUND"
  local w = (Minimap:GetWidth() or 140) / 2 + ECART_BORD
  local h = (Minimap:GetHeight() or 140) / 2 + ECART_BORD
  if forme == "SQUARE" then
    -- On part d'un cercle plus grand que le carré, puis on ramène sur ses côtés.
    local diagW = math.sqrt(2 * w * w) - 10
    local diagH = math.sqrt(2 * h * h) - 10
    x = math.max(-w, math.min(x * diagW, w))
    y = math.max(-h, math.min(y * diagH, h))
  else
    x, y = x * w, y * h
  end
  boutonCarte:ClearAllPoints()
  boutonCarte:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function creerBoutonCarte()
  if boutonCarte or not Minimap then return end
  local b = CreateFrame("Button", "RacineJournalBoutonCarte", Minimap)
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:RegisterForClicks("AnyUp")
  b:RegisterForDrag("LeftButton")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local fond = b:CreateTexture(nil, "BACKGROUND")
  fond:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  fond:SetSize(20, 20)
  fond:SetPoint("TOPLEFT", 7, -5)
  local icone = b:CreateTexture(nil, "ARTWORK")
  icone:SetTexture("Interface\\AddOns\\RacineJournal\\racine") -- arbre avec racines (racine.tga)
  icone:SetSize(19, 19)
  icone:SetPoint("TOPLEFT", 6, -5)
  local bord = b:CreateTexture(nil, "OVERLAY")
  bord:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  bord:SetSize(53, 53)
  bord:SetPoint("TOPLEFT")
  b:SetScript("OnClick", function() ns.basculerFenetre() end)
  b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local x, y = GetCursorPosition()
      local echelle = Minimap:GetEffectiveScale()
      local cx, cy = Minimap:GetCenter()
      db.angleCarte = math.deg(math.atan2(y / echelle - cy, x / echelle - cx))
      placerBoutonCarte()
    end)
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(L.ADDON_NAME)
    GameTooltip:AddLine(L.MINIMAP_CLICK, 1, 1, 1)
    GameTooltip:AddLine(L.MINIMAP_DRAG, 1, 1, 1)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  boutonCarte = b
  placerBoutonCarte()
end

-- Bouton standard (LibDataBroker + LibDBIcon) : celui de la plupart des addons. Il se
-- range avec les autres (gestionnaires de boutons, barres de données, ElvUI…) et garde
-- sa position. Sans ces bibliothèques, on retombe sur le bouton maison ci-dessus.
local NOM_ICONE = "RacineJournal"
local icone -- LibDBIcon, si disponible
local boutonStandard = false

local function creerBoutonStandard()
  if boutonStandard then return true end
  local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
  icone = LibStub and LibStub("LibDBIcon-1.0", true)
  if not (LDB and icone) then return false end
  local objet = LDB:NewDataObject(NOM_ICONE, {
    type = "launcher",
    label = L.ADDON_NAME,
    icon = "Interface\\AddOns\\RacineJournal\\racine",
    OnClick = function(_, bouton)
      if bouton == "RightButton" and ns.ouvrirOptions then ns.ouvrirOptions() else ns.basculerFenetre() end
    end,
    OnTooltipShow = function(bulle)
      bulle:AddLine(L.ADDON_NAME)
      bulle:AddLine(L.MINIMAP_CLICK, 1, 1, 1)
      bulle:AddLine(L.MINIMAP_RIGHT, 1, 1, 1)
      bulle:AddLine(L.MINIMAP_DRAG, 1, 1, 1)
    end,
  })
  -- Position commune au compte ; on reprend celle du bouton maison au premier passage.
  options.minimap = options.minimap or { minimapPos = db.angleCarte or 225 }
  icone:Register(NOM_ICONE, objet, options.minimap)
  boutonStandard = true
  return true
end

-- Le bouton affiché (standard ou maison), pour le halo des nouveautés.
function ns.boutonCarte()
  if boutonStandard and icone.GetMinimapButton then return icone:GetMinimapButton(NOM_ICONE) end
  return boutonCarte
end

-- Affiche ou cache le bouton selon l'option (appelé aussi par Options.lua).
function ns.majBoutonCarte()
  if creerBoutonStandard() then
    options.minimap.hide = not options.boutonCarte
    if options.boutonCarte then icone:Show(NOM_ICONE) else icone:Hide(NOM_ICONE) end
    if boutonCarte then boutonCarte:Hide() end
    return
  end
  if options.boutonCarte then
    creerBoutonCarte()
    if boutonCarte then boutonCarte:Show() end
  elseif boutonCarte then
    boutonCarte:Hide()
  end
end

-- Événements ---------------------------------------------------------------

cadre:SetScript("OnEvent", function(self, evenement, ...)
  if evenement == "ADDON_LOADED" then
    if ... ~= NOM_ADDON then return end
    chargerSauvegarde()
    self:UnregisterEvent("ADDON_LOADED")
    apresDelai(10, function() sur(ns.verif.auChargement) end)
    ns.majBoutonCarte()
    if ns.creerOptions then ns.creerOptions() end

  elseif evenement == "PLAYER_ENTERING_WORLD" then
    local connexion, rechargement = ...
    if connexion then
      -- Nouvelle connexion : la session précédente est close (ligne F écrite à la
      -- déconnexion, ou jeu planté). Rien ne doit plus la prolonger ni retirer sa ligne F,
      -- même si un /reload arrive avant que la nouvelle session ait commencé.
      db.session, db.dernierF = nil, nil
    elseif rechargement then
      -- /reload : la session continue ; on retire la ligne F écrite juste avant.
      if db.session and db.dernierF and db.dernierF == #db.log then table.remove(db.log) end
      db.dernierF = nil
    else
      return -- simple changement de zone
    end
    -- /reload dans les toutes premières secondes, avant la ligne S : la session n'a pas
    -- encore commencé, on la démarre comme à une connexion.
    local nouvelleSession = connexion or not db.session
    -- Attendre que le jeu ait chargé zone, objets et talents.
    -- Début de session : attendre que la zone précise soit connue (sinon le jeu
    -- donne le continent, « Kalimdor »), jusqu'à 5 essais espacés de 2 s.
    -- Vérifications après la ligne S, pour que S reste la première ligne de la session.
    -- Chaque étape est protégée (sur) : une erreur dans l'une n'empêche pas les autres.
    local function verifications()
      sur(ns.argent.charger)
      sur(ns.progression.charger)
      -- Jeu passé dans une autre langue depuis la dernière fois ?
      local langue = GetLocale and GetLocale() or nil
      local langueChangee = db.langue ~= nil and db.langue ~= langue
      db.langue = langue
      sur(verifierEquipement, next(db.equip) == nil, langueChangee)
      sur(verifierTalents)
      sur(verifierMetiers)
      sur(demarrerSouvenirs)
      pret = true
      sur(ns.majBoutonCarte) -- tous les addons sont chargés : LibDBIcon peut venir d'un autre
      sur(ns.notifs.initialiser)
      sur(ns.talents.verifierConnexion)
      -- Rappels des notes : à la connexion (pas après un /reload), et la zone d'arrivée.
      -- Niveau : un rappel déjà atteint (niveau gagné hors de l'addon) sonne aussi.
      if connexion then
        sur(ns.notes.declencher, "connexion")
        sur(ns.notes.declencher, "niveau", UnitLevel("player"))
      end
      sur(ns.notes.declencher, "zone", GetZoneText and GetZoneText() or "")
      sur(ns.argent.noter, GetMoney(), connexion) -- un point à chaque connexion
      sur(ns.progression.demarrer)
      sur(ns.personnages.releve)
      -- Fenêtre d'accueil à la connexion (pas après un /reload), 2 s plus tard.
      -- Toute première connexion (pour le compte) : l'assistant de bienvenue à la place.
      if (connexion or rechargement) and not options.bienvenueFaite then -- aussi après un /reload
        apresDelai(2, ns.bienvenue.ouvrir)
      elseif connexion and options.accueil then
        apresDelai(2, ns.afficherAccueil)
      end
    end
    local function demarrer(essai)
      local zone = GetZoneText and GetZoneText() or ""
      if zone == "" and essai < 5 then
        apresDelai(2, function() demarrer(essai + 1) end)
      else
        sur(debutSession)
        verifications()
      end
    end
    apresDelai(3, function()
      if nouvelleSession then demarrer(1) else verifications() end
    end)

  elseif not pret then
    return -- avant la fin de la connexion, on ignore le reste

  elseif evenement == "PLAYER_LOGOUT" then
    -- La ligne F d'abord : c'est la donnée la plus précieuse. Chaque appel est protégé.
    sur(finSession)
    sur(ns.progression.compter) -- temps de jeu jusqu'à la déconnexion
    sur(ns.personnages.releve, true) -- heure de déconnexion seulement (valeurs du jeu fausses ici)

  elseif evenement == "PLAYER_LEVEL_UP" then
    noter("N", tostring((...)))
    ns.progression.niveauGagne(tonumber((...)) or UnitLevel("player"))
    ns.notifs.niveau(tonumber((...)) or UnitLevel("player"))
    ns.notes.declencher("niveau", tonumber((...)) or UnitLevel("player"))

  elseif evenement == "QUEST_TURNED_IN" then
    if db.session then db.session.q = db.session.q + 1 end
    ns.progression.quete()

  elseif evenement == "PLAYER_DEAD" then
    -- Le jeu peut envoyer PLAYER_DEAD deux fois pour une seule mort : on ignore le
    -- second signal s'il arrive moins de 5 s après le premier.
    if derniereMort and time() - derniereMort < 5 then return end
    derniereMort = time()
    if db.session then db.session.m = db.session.m + 1 end
    ns.progression.mort()
    sur(ns.souvenirs.mort, db, noter, UnitLevel("player"), zoneActuelle())

  elseif evenement == "PLAYER_TARGET_CHANGED" or evenement == "PLAYER_REGEN_DISABLED" then
    ns.souvenirs.noterEnnemi() -- pour nommer le tueur en cas de mort

  elseif evenement == "PLAYER_MOUNT_DISPLAY_CHANGED" then
    -- Un vol en griffon ou en hippogriffe compte aussi comme « monté » pour le jeu : on
    -- vérifie 2 s après (le vol est alors reconnu) que ce n'en est pas un.
    apresDelai(2, function()
      if IsMounted and IsMounted() and not (UnitOnTaxi and UnitOnTaxi("player")) then
        ns.souvenirs.premiere(db, noter, "monture")
      end
    end)

  elseif evenement == "PLAYER_CONTROL_LOST" then
    -- Début d'un vol (ou d'un autre contrôle perdu) : on vérifie une seconde après.
    apresDelai(1, function()
      if UnitOnTaxi and UnitOnTaxi("player") then ns.souvenirs.premiere(db, noter, "vol") end
    end)

  elseif evenement == "PLAYER_MONEY" then
    -- Pendant le jeu, la valeur est fiable, zéro compris (tout dépensé). Seule la
    -- déconnexion renvoie un 0 faux, et finSession n'interroge pas le jeu.
    local argent = GetMoney()
    if db.session and argent then db.session.orActuel = argent end
    if argent then ns.argent.noter(argent) end

  elseif evenement == "PLAYER_EQUIPMENT_CHANGED" then
    verifierUnEmplacement((...))
    local ilvl = niveauObjetMoyen()
    if db.session and ilvl then db.session.ilvl = ilvl end

  elseif evenement == "CHARACTER_POINTS_CHANGED" or evenement == "TRAIT_CONFIG_UPDATED" then
    if ns.rafraichir then ns.rafraichir() end -- progression du plan de talents
    verifierTalents()

  elseif evenement == "LEARNED_SPELL_IN_TAB" or evenement == "LEARNED_SPELL_IN_SKILL_LINE" then
    noterSort((...))

  elseif evenement == "SKILL_LINES_CHANGED" then
    verifierMetiers()

  elseif evenement == "ZONE_CHANGED_NEW_AREA" then
    ns.personnages.releve()
    ns.notes.declencher("zone", GetZoneText and GetZoneText() or "")
    sur(ns.souvenirs.lieu, db, noter, zoneBrute())

  elseif evenement == "MAIL_SHOW" then
    ns.notes.declencher("courrier")

  elseif evenement == "MERCHANT_SHOW" then
    ns.notes.declencher("marchand")

  elseif evenement == "TRAINER_SHOW" then
    ns.notes.declencher("maitre")

  elseif evenement == "PLAYER_UPDATE_RESTING" then
    ns.personnages.releve()

  elseif evenement == "PLAYER_XP_UPDATE" then
    ns.progression.xp()
    ns.personnages.releve()

  elseif evenement == "BAG_UPDATE_DELAYED" then
    ns.notifs.verifierSacs()

  elseif evenement == "UPDATE_INVENTORY_DURABILITY" then
    ns.notifs.verifierReparations()

  elseif evenement == "AUCTION_HOUSE_SHOW" then
    ns.encheres.ouverture()
    ns.notes.declencher("encheres")

  elseif evenement == "AUCTION_OWNED_LIST_UPDATE" or evenement == "OWNED_AUCTIONS_UPDATED" then
    ns.encheres.miseAJour()

  elseif evenement == "CHAT_MSG_SYSTEM" then
    ns.encheres.messageSysteme((...)) -- peut être une valeur secrète : Encheres.lua vérifie
  end
end)

for _, evenement in ipairs({
  "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "PLAYER_LEVEL_UP",
  "QUEST_TURNED_IN", "PLAYER_DEAD", "PLAYER_MONEY", "PLAYER_EQUIPMENT_CHANGED",
  "CHARACTER_POINTS_CHANGED", "TRAIT_CONFIG_UPDATED",
  "AUCTION_HOUSE_SHOW", "AUCTION_OWNED_LIST_UPDATE", "OWNED_AUCTIONS_UPDATED", "CHAT_MSG_SYSTEM",
  "BAG_UPDATE_DELAYED", "UPDATE_INVENTORY_DURABILITY", "PLAYER_XP_UPDATE", "PLAYER_UPDATE_RESTING",
  "ZONE_CHANGED_NEW_AREA", "MAIL_SHOW", "MERCHANT_SHOW", "TRAINER_SHOW",
  "LEARNED_SPELL_IN_TAB", "LEARNED_SPELL_IN_SKILL_LINE",
  "SKILL_LINES_CHANGED", "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_CONTROL_LOST",
  "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED",
}) do
  enregistrer(evenement)
end

-- Commandes : /rj (fenêtre), log, options, test, oublier Nom, bienvenue

SLASH_RACINEJOURNAL1 = "/rj"
SlashCmdList.RACINEJOURNAL = function(argument)
  if not db then return end
  argument = (argument or ""):lower():match("^%s*(.-)%s*$")
  if argument == "" then
    ns.basculerFenetre()
  elseif argument == "log" then
    local liste = db.log
    print(string.format(L.LOG_COUNT, #liste))
    for i = math.max(1, #liste - 4), #liste do
      print(ns.dateAffichee(liste[i]))
    end
  elseif argument == "carte" or argument == "card" then
    ns.carte.basculer()
  elseif argument == "carte demo" or argument == "card demo" then
    ns.carte.basculer(true) -- journée d'exemple, rien n'est écrit dans le journal
  elseif argument == "carte demo en" or argument == "card demo en" then
    ns.carte.basculer(true, true) -- la même, en anglais (captures pour les sites anglophones)
  elseif argument == "test" then
    ns.notifs.ajouter(L.N_TEST, ns.notifs.ICONES.vente, "test") -- voir la fenêtre surgissante et le halo
  elseif argument == "options" and ns.ouvrirOptions then
    ns.ouvrirOptions()
  elseif argument:match("^oublier%s+.+$") or argument:match("^forget%s+.+$") then
    local n = ns.personnages.oublier(argument:match("^%a+%s+(.+)$"))
    print(string.format(L.CHAR_FORGOT, n))
  elseif argument == "verif" or argument == "check" then
    print(ns.verif.texte())
  elseif argument == "bug" then
    ns.rapport.ouvrir()
  elseif argument == "bienvenue" or argument == "welcome" then
    ns.bienvenue.ouvrir()
  else
    print(L.HELP)
  end
end
