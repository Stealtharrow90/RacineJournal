-- Simulation de l'API WoW pour tester RacineJournal.lua hors du jeu.
local maintenant = os.time({ year = 2026, month = 11, day = 27, hour = 20, min = 0 })
time = function() return maintenant end
date = function(fmt, t) return os.date(fmt, t or maintenant) end
local function avancer(minutes) maintenant = maintenant + minutes * 60 end

local gestionnaire, cadreFactice, principalTrouve
TEXTE_FENETRE = nil
-- Objet d'interface factice : toute méthode inconnue ne fait rien.
local CLES_ABSENTES = { TitleText = true, CloseButton = true }
local function objetFactice()
  local o = { visible = false }
  o.Show = function(self) self.visible = true end
  o.Hide = function(self) self.visible = false end
  o.IsShown = function(self) return self.visible end
  o.GetStringHeight = function() return 120 end
  o.SetText = function(self, t) TEXTE_FENETRE = t end
  o.CreateFontString = function() return objetFactice() end
  o.CreateTexture = function() return objetFactice() end
  o.CreateAnimationGroup = function() return objetFactice() end
  o.CreateAnimation = function() return objetFactice() end
  o.GetFont = function() return nil end
  return setmetatable(o, { __index = function(_, k)
    if CLES_ABSENTES[k] then return nil end
    return function() end
  end })
end
CreateFrame = function()
  local o = objetFactice()
  -- Le gestionnaire simulé est celui du cadre principal (celui qui attend ADDON_LOADED) :
  -- les autres cadres (journal de combat des souvenirs…) ne doivent pas le remplacer.
  o.SetScript = function(self, nom, f)
    if nom == "OnEvent" then
      self.surEvenement = f
      if not principalTrouve then gestionnaire = f; cadreFactice = self end
    end
  end
  o.RegisterEvent = function(self, e)
    if e == "ADDON_LOADED" and self.surEvenement then
      gestionnaire, cadreFactice, principalTrouve = self.surEvenement, self, true
    end
  end
  return o
end
UIParent, UISpecialFrames = {}, {}
Minimap = objetFactice()
Minimap.GetWidth = function() return 140 end
Minimap.GetHeight = function() return 140 end
GetMinimapShape = function() return "SQUARE" end
UnitName = function() return NOM_SIMULE or "Aelwyn" end
GetXPExhaustion = function() return 600 end
C_Container = {
  GetContainerNumFreeSlots = function(sac) return sac == 0 and 3 or 0 end,
  GetContainerNumSlots = function(sac) return sac <= 1 and 16 or 0 end,
}
GetInventoryItemDurability = function(slot) if slot == 7 then return 10, 60 end return 50, 50 end
local function evenement(nom, ...) gestionnaire(cadreFactice, nom, ...) end

-- Minuteries : mises en file, exécutées par attendre()
local file = {}
C_Timer = { After = function(_, f) table.insert(file, f) end }
local avantChaqueTour = function() end
local function attendre()
  local tours = 0
  while #file > 0 and tours < 50 do
    tours = tours + 1
    avantChaqueTour(tours)
    local courante = file
    file = {}
    for _, f in ipairs(courante) do f() end
  end
end

-- État du personnage simulé
local equipement = {
  [10] = "|cff9d9d9d|Hitem:1:0|h[Gants usés]|h|r",
  [18] = "|cffffffff|Hitem:2:0|h[Arc court]|h|r",
  [5]  = "|cffffffff|Hitem:4:0|h[]|h|r", -- torse pas encore chargé
}
local niveauxObjets = { ["Gants usés"] = 5, ["Arc court"] = 7, ["Gants du traqueur"] = 11, ["Tunique de cuir"] = 9 }
-- au 3e tour de minuterie, le torse devient lisible
avantChaqueTour = function(tour)
  if tour == 3 then equipement[5] = "|cffffffff|Hitem:4:0|h[Tunique de cuir]|h|r" end
end
local talents = { { "Aspects mortels", 5, 5 }, { "Feu focalisé", 0, 2 } }
local competences = { { "Métiers", true, 0 }, { "Dépeçage", false, 70 }, { "Épées", false, 40 } }
local argent, niveau = 32500, 19

GetInventoryItemLink = function(_, slot) return equipement[slot] end
C_Item = { GetDetailedItemLevelInfo = function(lien) return niveauxObjets[lien:match("%[(.-)%]")] end }
-- API moderne des talents (comme dans WoW Forever) : nœud i -> sort 9000+i
C_ClassTalents = { GetActiveConfigID = function() return 77 end }
C_Traits = {
  GetConfigInfo = function() return { treeIDs = { 1 } } end,
  GetTreeNodes = function() return { 101, 102, 103 } end,
  GetNodeInfo = function(_, n)
    if n == 103 then return { maxRanks = 0 } end -- nœud décoratif : ignoré
    local t = talents[n - 100]
    return { maxRanks = t[3], ranksPurchased = t[2], activeRank = t[2],
             activeEntry = { entryID = n }, entryIDs = { n } }
  end,
  GetEntryInfo = function(_, e) return { definitionID = e } end,
  GetDefinitionInfo = function(d) return { spellID = 9000 + d - 100 } end,
  GetTreeCurrencyInfo = function() return { { quantity = 3 } } end,
}
GetSpellInfo = function(id)
  if id > 9000 then return talents[id - 9000][1] end
  return ({ [5118] = "Aspect du guépard" })[id]
end
GetSpellSubtext = function(id) return "" end
GetNumSkillLines = function() return #competences end
GetSkillLineInfo = function(i) local c = competences[i]; return c[1], c[2], true, c[3] end
GetMoney = function() return argent end
GetAverageItemLevel = function() return 15, 14.6 end
UnitXP = function() return 420 end
UnitXPMax = function() return 1000 end
UnitLevel = function() return niveau end
local essaisZone = 0
GetZoneText = function() essaisZone = essaisZone + 1; if essaisZone < 3 then return "" end; return "Sombrivage (Darkshore)" end
GetRealZoneText = function() return "Sombrivage (Darkshore)" end
SlashCmdList = {}
local langue = arg[3] or "frFR"
-- 4e argument « ldb » : fausses bibliothèques LibDataBroker et LibDBIcon (bouton standard)
if arg[4] == "ldb" then
  local icones = {}
  local libs = {
    ["LibDataBroker-1.1"] = { NewDataObject = function(_, nom, o) LDB_OBJET = o; return o end },
    ["LibDBIcon-1.0"] = {
      Register = function(_, nom, o, base) icones[nom] = { base = base, visible = not base.hide } end,
      Show = function(_, nom) icones[nom].visible = true end,
      Hide = function(_, nom) icones[nom].visible = false end,
      GetMinimapButton = function(_, nom)
        if not BOUTON_LDB then BOUTON_LDB = CreateFrame("Button"); BOUTON_LDB.halo = false end
        return BOUTON_LDB
      end,
    },
  }
  LibStub = setmetatable({}, { __call = function(_, nom) return libs[nom] end })
  LDB_ICONES = icones
end
GetLocale = function() return langue end
-- Gestionnaire d'erreurs du jeu : on récupère celui que Rapport.lua installe.
geterrorhandler = function() return function() end end
seterrorhandler = function(f) GESTIONNAIRE_ERREURS = f end
GetBuildInfo = function() return "1.60.1", "99999", "nov 2026", 16001 end

-- Chargement comme le jeu : fichiers du .toc dans l'ordre, avec (nom, espace partagé).
if arg[2] and arg[2] ~= "" then dofile(arg[2]) end -- plan facultatif (addon personnel)
local ns = {}
-- Hôtel de vente (API classique) et message de vente du client français
local encheres = {
  { "Cuir léger", 20, 1500, 1, 3 },          -- nom, quantité, rachat, statut (1 = vendu), durée (1 à 4)
  { "Peau légère", 5, 8005, 0, 4 },
  { "Viande de loup", 1, 250, 0, 2 },
}
GetNumAuctionItems = function() return #encheres end
GetAuctionItemInfo = function(_, i)
  local e = encheres[i]
  return e[1], nil, e[2], 1, true, 1, nil, 100, 10, e[3], 0, nil, nil, "Aelwyn", nil, e[4], 1
end
GetAuctionItemTimeLeft = function(_, i) return encheres[i][5] end
GetOwnerAuctionItems = function() end
ERR_AUCTION_SOLD_S = "Un acheteur a été trouvé pour votre vente aux enchères de %s."
ERR_AUCTION_EXPIRED_S = "Votre vente aux enchères de %s a expiré."
HasNewMail = function() return true end

for _, fichier in ipairs({ "Locales.lua", "Rapport.lua", "Verif.lua", "Themes.lua", "Bilan.lua", "Souvenirs.lua", "Chronique.lua", "Decouverte.lua", "Notifications.lua", "Talents.lua", "Planificateur.lua", "Encheres.lua", "Argent.lua", "Progression.lua", "Personnages.lua", "Notes.lua", "Carte.lua", "Album.lua", "Veillee.lua", "Fenetre.lua", "RacineJournal.lua", "Options.lua", "Bienvenue.lua" }) do
  assert(loadfile(arg[1] .. "/" .. fichier))("RacineJournal", ns)
end

-- Scénario d'une soirée
-- Journal existant en version 3 (avant les migrations) : rien ne doit être perdu.
RacineJournalDB = { v = 3, equip = { [5] = "", [10] = "Gants usés", [18] = "Arc court" }, talents = { n101 = 5 },
                    log = { "ancien essai", "2026-11-25 21:00 S niv18 xp10% ilvl14 2,00po Sombrivage",
                            "2026-11-25 22:00 F 1h00 q4 m0 +0,50po ilvl14" } }
evenement("ADDON_LOADED", "RacineJournal")
evenement("SKILL_LINES_CHANGED")                     -- avant la fin de connexion : ignoré
evenement("PLAYER_ENTERING_WORLD", true, false)      -- première connexion
attendre()
avancer(15)
equipement[10] = "|cff1eff00|Hitem:3:0|h[Gants du traqueur]|h|r"
evenement("PLAYER_EQUIPMENT_CHANGED", 10, true)
evenement("PLAYER_EQUIPMENT_CHANGED", 10, true)      -- doublon : ne doit rien noter
evenement("QUEST_TURNED_IN", 1, 100, 50)
evenement("QUEST_TURNED_IN", 2, 100, 50)
avancer(20)
evenement("PLAYER_ENTERING_WORLD", false, false)     -- changement de zone : rien
niveau = 20
evenement("PLAYER_LEVEL_UP", 20)
talents[2][2] = 1
evenement("TRAIT_CONFIG_UPDATED", 77)
evenement("LEARNED_SPELL_IN_TAB", 5118)
competences[2][3] = 75
evenement("SKILL_LINES_CHANGED")
competences[2][3] = 76
evenement("SKILL_LINES_CHANGED")                     -- 76 : pas de nouveau palier
evenement("PLAYER_DEAD")
avancer(10)
evenement("PLAYER_LOGOUT")                            -- /reload ...
evenement("ADDON_LOADED", "RacineJournal")
evenement("PLAYER_ENTERING_WORLD", false, true)      -- ... la session continue
attendre()
evenement("QUEST_TURNED_IN", 3, 100, 50)
argent = argent + 11005 -- 1 po 10 pa 5 pc : le cuivre doit apparaître
evenement("PLAYER_MONEY")
evenement("AUCTION_HOUSE_SHOW")
evenement("AUCTION_OWNED_LIST_UPDATE")
evenement("CHAT_MSG_SYSTEM", "Un acheteur a été trouvé pour votre vente aux enchères de Viande de loup.")
evenement("CHAT_MSG_SYSTEM", "Message sans rapport.")
local libresSac0 = 1 -- sacs presque pleins : une alerte, pas deux
C_Container.GetContainerNumFreeSlots = function(sac) return sac == 0 and libresSac0 or 0 end
evenement("BAG_UPDATE_DELAYED")
evenement("BAG_UPDATE_DELAYED")
print("--- nouveautés (attendu : niveau, vente, sacs) ---")
for _, n in ipairs(RacineJournalDB.nouveautes) do print(n.cle or "-", (n.texte:gsub("\n", " | "))) end
libresSac0 = 3
argent = 0 -- à la déconnexion, le jeu répond 0
avancer(50)
evenement("PLAYER_LOGOUT")                            -- vraie déconnexion

for _, ligne in ipairs(RacineJournalDB.log) do print(ligne) end
print("--- /rj log ---")
SlashCmdList.RACINEJOURNAL("log")

-- Le lendemain : nouvelle connexion, la fenêtre d'accueil doit s'ouvrir seule
argent = 43500
avancer(60 * 20)
evenement("ADDON_LOADED", "RacineJournal")
evenement("PLAYER_ENTERING_WORLD", true, false)
attendre()
print("--- onglet Accueil ---")
print(ns.texteAccueil())
print("--- onglet Journal (équipement) ---")
print(ns.texteJournal("equipement"))
print("--- onglet Journal (sessions) ---")
print(ns.texteJournal("sessions"))
print("--- onglet Hôtel de vente ---")
print(ns.encheres.texte())
print("--- monnaie ---")
GOLD_AMOUNT_SYMBOL, SILVER_AMOUNT_SYMBOL, COPPER_AMOUNT_SYMBOL = "o", "a", "c" -- symboles du client WoW Forever : ignorés
print(ns.orAffiche(11905, true), ns.orAffiche(-250), ns.orAffiche(0, true), ns.orAffiche(30000))
print("--- contrôles ---")
print("ancien essai conservé :", RacineJournalDB.log[1] == "ancien essai")
print("version :", RacineJournalDB.v, "talentsInit :", RacineJournalDB.talentsInit)

-- Nouveau joueur : aucun journal. Les talents déjà placés ne doivent pas être notés.
RacineJournalDB = nil
evenement("ADDON_LOADED", "RacineJournal")
evenement("PLAYER_ENTERING_WORLD", true, false)
attendre()
local lignesT = 0
for _, ligne in ipairs(RacineJournalDB.log) do if ligne:find(" T ") then lignesT = lignesT + 1 end end
print("nouveau joueur : lignes T =", lignesT, "(attendu 0) ; lignes =", #RacineJournalDB.log)
print("bilan sans session terminée :", ns.bilan(RacineJournalDB.log))
-- Onglet Or : le graphique se dessine sans erreur (faux cadres)
ns.argent.afficher()
print("graphique de l'or : OK ; points du personnage =", #ns.argent.perso.points)
-- Plan personnel : affiché pour Aelwyn, ignoré pour un autre personnage
print("plan pour Aelwyn :", ns.planPersonnel() ~= nil)
NOM_SIMULE = "Gaspard"
print("plan pour Gaspard (attendu false) :", ns.planPersonnel() ~= nil)
NOM_SIMULE = nil
if arg[4] == "ldb" then
  local i = LDB_ICONES.RacineJournal
  print("bouton standard enregistré :", i ~= nil, "visible :", i and i.visible, "position :", i and i.base.minimapPos)
  ns.options.boutonCarte = false; ns.majBoutonCarte()
  print("option décochée → caché :", not LDB_ICONES.RacineJournal.visible)
  ns.options.boutonCarte = true; ns.majBoutonCarte()
  ns.notifs.ajouter("essai", ns.notifs.ICONES.vente)
  print("halo sur le bouton standard : OK")
end
-- Styles et assistant de bienvenue
print("assistant déjà vu (attendu true après l'ouverture automatique) :", ns.options.bienvenueFaite)
for _, cle in ipairs(ns.THEMES_ORDRE) do
  ns.options.theme = cle
  local cadre = ns.creerCadre("Essai" .. cle)
  local exemple = ns.recolorer("|cff80c0ffTitre|r |cff999999gris|r |cffaad372Aelwyn|r")
  print("style " .. cle .. " : cadre OK, titre → " .. exemple)
end
ns.options.theme = "sombre"
ns.afficherAccueil("talents")
print("onglets plats en sombre : OK")
ns.options.theme = "parchemin"
ns.bienvenue.ouvrir()
print("assistant rouvert en style parchemin : OK")
ns.options.theme = nil
-- Onglet Notes et éditeur
ns.notes.enregistrer(nil, { texte = "Garder le cuir", pensebete = true })
ns.afficherAccueil("notes")
ns.notes.editer(nil)
print("onglet Notes et éditeur : OK ; accueil →", ns.notes.resumeAccueil() ~= nil)
-- Fenêtre surgissante dans chaque style
for _, cle in ipairs(ns.THEMES_ORDRE) do
  ns.options.theme = cle
  ns.notifs.ajouter("Essai " .. cle, ns.notifs.ICONES.vente)
end
print("fenêtre surgissante dans les trois styles : OK")
-- Le jeu change de langue : pièces et métiers traduits, rien de nouveau à noter
local function compter(code)
  local n = 0
  for _, ligne in ipairs(RacineJournalDB.log) do if ligne:find("^%S+ %S+ " .. code .. " ") then n = n + 1 end end
  return n
end
evenement("ADDON_LOADED", "RacineJournal")
evenement("PLAYER_ENTERING_WORLD", true, false)
attendre()
local piecesAvant, metiersAvant = compter("E"), compter("M")
RacineJournalDB.langue = "xxXX"
if langue == "frFR" then RacineJournalDB.metiers = { Skinning = 76 } end
equipement[18] = "|cffffffff|Hitem:2:0|h[Short Bow]|h|r"
evenement("PLAYER_ENTERING_WORLD", true, false)
attendre()
print("changement de langue sans fausse nouveauté (attendu true) :",
  compter("E") == piecesAvant and compter("M") == metiersAvant and RacineJournalDB.metiers.Skinning == (langue ~= "frFR" and RacineJournalDB.metiers.Skinning or nil))
equipement[18] = "|cffffffff|Hitem:9:0|h[Long Bow]|h|r"
evenement("PLAYER_EQUIPMENT_CHANGED", 18, true)
print("vraie nouvelle pièce ensuite notée (attendu true) :", compter("E") == piecesAvant + 1)
-- Un vol n'est pas une première monture ; une vraie monture l'est.
local enVol = true
IsMounted = function() return true end
UnitOnTaxi = function() return enVol end
RacineJournalDB.premieres.monture = nil
evenement("PLAYER_MOUNT_DISPLAY_CHANGED")
attendre()
print("vol pris pour une monture (attendu nil) :", RacineJournalDB.premieres.monture)
enVol = false
evenement("PLAYER_MOUNT_DISPLAY_CHANGED")
attendre()
print("vraie monture notée (attendu true) :", RacineJournalDB.premieres.monture)
-- Migration 5 : souvenir de monture oublié sous le niveau 40, gardé ensuite.
for _, niv in ipairs({ 23, 40 }) do
  RacineJournalDB = { v = 4, premieres = { monture = true, vol = true }, zones = {},
                      log = { "2026-12-27 06:28 S niv" .. niv .. " xp27% ilvl13 3po6pa97pc Orneval", "2026-12-27 06:42 P monture" } }
  evenement("ADDON_LOADED", "RacineJournal")
  print("migration 5, niveau " .. niv .. " (attendu " .. (niv < 40 and "nil" or "true") .. " true 2 5) :",
    RacineJournalDB.premieres.monture, RacineJournalDB.premieres.vol, #RacineJournalDB.log, RacineJournalDB.v)
end
-- Rapport de bug : erreur de l'addon notée, erreur d'un autre addon ignorée
GESTIONNAIRE_ERREURS("Interface/AddOns/RacineJournal/Notes.lua:42: attempt to index a nil value")
GESTIONNAIRE_ERREURS("Interface/AddOns/RacineJournal/Notes.lua:42: attempt to index a nil value")
GESTIONNAIRE_ERREURS("Interface/AddOns/AutreAddon/Truc.lua:1: boom")
print("--- rapport de bug ---")
print(ns.rapport.texte())
ns.rapport.ouvrir()
print("fenêtre du rapport : OK")
