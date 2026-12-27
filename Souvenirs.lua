-- Souvenirs : ce que le joueur a vécu, noté dans le journal pour la carte du jour.
--   Z  zone où le personnage met les pieds pour la première fois (depuis Racine)
--   D  mort : « niv12 Sombrivage · Murloc des marées » (tueur quand le jeu le dit)
--   P  première fois : « donjon Les Mortemines », « monture », « vol », « rare Nom »…
--   I  image : capture d'écran légendée, « Zone · légende » (Album.lua)
-- Règle : rien de ce que le joueur n'a pas encore découvert. On ne note que le passé.
local _, ns = ...
local L = ns.L

local S = {}
ns.souvenirs = S

-- Premières fois reconnues (clé = mot du journal, sans espace).
S.PREMIERES = { "mort", "donjon", "raid", "vol", "monture", "rare", "epique" }

-- Zone sans le nom anglais que WoW Forever ajoute entre parenthèses.
local function nettoyerZone(zone)
  if type(zone) ~= "string" or zone == "" then return nil end
  return (zone:gsub("%s*%b()$", ""))
end
S.nettoyerZone = nettoyerZone

-- Premier passage pour ce personnage : on reconstitue ce qu'on peut, pour ne pas
-- fêter comme « première fois » ce qui a été vécu avant cette version de l'addon.
-- niveau : niveau actuel ; qualites : qualités des objets équipés ; zone : zone actuelle.
function S.initialiser(db, niveau, qualites, zone)
  if type(db.zones) == "table" and type(db.premieres) == "table" then return false end
  db.zones, db.premieres = {}, {}
  local p = db.premieres
  for _, ligne in ipairs(db.log or {}) do
    local code, texte = tostring(ligne):match("^%S+ %S+ (%u) (.*)$")
    if code == "S" then
      local lieu = texte:match("^niv%d+ xp%d+%% ilvl%S+ %S+ (.+)$")
      if lieu then db.zones[lieu] = true end
    elseif code == "F" and (tonumber(texte:match(" m(%d+)")) or 0) > 0 then
      p.mort = true
    end
  end
  niveau = tonumber(niveau) or 1
  -- Ce qu'un personnage de ce niveau a presque sûrement déjà vécu.
  if niveau >= 10 then p.mort = true end
  if niveau >= 15 then p.vol = true end
  if niveau >= 20 then p.donjon = true end
  if niveau >= 40 then p.monture = true end
  for _, q in ipairs(qualites or {}) do
    if q >= 3 then p.rare = true end
    if q >= 4 then p.epique = true end
  end
  zone = nettoyerZone(zone)
  if zone then db.zones[zone] = true end -- on y est déjà : pas une découverte
  return true
end

-- Note une première fois si elle n'a pas encore eu lieu. Renvoie true si notée.
function S.premiere(db, noter, cle, detail)
  if type(db.premieres) ~= "table" or db.premieres[cle] then return false end
  db.premieres[cle] = true
  noter("P", cle .. (detail and detail ~= "" and (" " .. detail) or ""))
  if ns.notifs and ns.notifs.ajouter then
    ns.notifs.ajouter(S.textePremiere(cle, detail), ns.notifs.ICONES.niveau, "premiere-" .. cle)
  end
  return true
end

-- Nouvelle zone : notée une seule fois par personnage. Renvoie true si notée.
function S.zone(db, noter, zone)
  -- Le nom anglais, quand le jeu le donne (« Orneval (Ashenvale) »), est retenu aussi :
  -- jouer un jour en anglais ne fait pas redécouvrir une zone déjà visitée.
  local anglais = type(zone) == "string" and zone:match("%((.-)%)$") or nil
  zone = nettoyerZone(zone)
  if not zone or zone == "?" or type(db.zones) ~= "table" then return false end
  local connue = db.zones[zone] or (anglais and db.zones[anglais])
  db.zones[zone] = true
  if anglais and anglais ~= "" then db.zones[anglais] = true end
  if connue then return false end
  noter("Z", zone)
  return true
end

-- Ligne D : « niv12 Sombrivage » ou « niv12 Sombrivage · Murloc ».
function S.ligneMort(niveau, zone, tueur)
  local t = "niv" .. (tonumber(niveau) or 0) .. " " .. (nettoyerZone(zone) or "?")
  if tueur and tueur ~= "" then t = t .. " · " .. tueur end
  return t
end

function S.lireMort(texte)
  local niv, reste = tostring(texte):match("^niv(%d+) (.+)$")
  if not niv then return nil end
  local zone, tueur = reste:match("^(.-) · (.+)$")
  return tonumber(niv), zone or reste, tueur
end

-- Ligne I : « Orneval · Enfin arrivée » → zone, légende.
function S.lireImage(texte)
  return tostring(texte):match("^(.-) · (.+)$")
end

-- Textes lisibles ---------------------------------------------------------------

function S.textePremiere(cle, detail)
  local modele = L["FIRST_" .. cle]
  if type(modele) ~= "string" or modele == "FIRST_" .. cle then return cle .. " " .. (detail or "") end
  if modele:find("%%s") then return string.format(modele, detail or "?") end
  return modele
end

function S.texteMort(niveau, zone, tueur)
  if tueur then return string.format(L.DEATH_BY, niveau or 0, zone or "?", tueur) end
  return string.format(L.DEATH_AT, niveau or 0, zone or "?")
end

-- Texte d'une ligne Z, D, P ou I pour l'onglet Journal (nil pour les autres codes).
function S.texteLigne(code, texte)
  if code == "Z" then
    return string.format(L.ZONE_NEW, texte)
  elseif code == "D" then
    local niv, zone, tueur = S.lireMort(texte)
    if niv then return S.texteMort(niv, zone, tueur) end
  elseif code == "I" then
    local zone, legende = S.lireImage(texte)
    if zone then return string.format(L.ALBUM_LINE, zone, legende) end
  elseif code == "P" then
    local cle, detail = tostring(texte):match("^(%S+)%s*(.*)$")
    if cle then return S.textePremiere(cle, detail ~= "" and detail or nil) end
  end
end

-- Journée pour la carte (fonctions pures, testables hors du jeu) ----------------

-- Jour de la dernière session (ligne S) : la carte suit la session même après minuit.
function S.dernierJour(log)
  for i = #log, 1, -1 do
    local jour, code = tostring(log[i]):match("^(%d%d%d%d%-%d%d%-%d%d) %d%d:%d%d (%u) ")
    if code == "S" then return jour end
  end
end

-- Jours où le personnage a joué (lignes S), du plus ancien au plus récent.
function S.jours(log)
  local liste, vus = {}, {}
  for _, ligne in ipairs(log) do
    local jour, code = tostring(ligne):match("^(%d%d%d%d%-%d%d%-%d%d) %d%d:%d%d (%u) ")
    if code == "S" and not vus[jour] then vus[jour] = true; table.insert(liste, jour) end
  end
  return liste
end

-- Tout ce qui s'est passé ce jour-là. enCours = session pas encore close (db.session),
-- maintenant = time(), ajoutée aux totaux (sa ligne F n'existe pas encore).
function S.journee(log, jour, enCours, maintenant)
  local j = { jour = jour, sessions = 0, minutes = 0, q = 0, m = 0, cuivre = 0, pieces = 0,
              niveaux = 0, zones = {}, morts = {}, premieres = {}, images = {} }
  local ouverte = false
  for _, ligne in ipairs(log) do
    local d, heure, code, texte = tostring(ligne):match("^(%d%d%d%d%-%d%d%-%d%d) (%d%d:%d%d) (%u) (.*)$")
    if d == jour then
      if code == "S" then
        ouverte = true
        if not j.niv0 then
          j.niv0, j.xp0 = tonumber(texte:match("niv(%d+)")), tonumber(texte:match("xp(%d+)%%"))
          j.heure, j.zoneDepart = heure, texte:match("^niv%d+ xp%d+%% ilvl%S+ %S+ (.+)$")
        end
      elseif code == "F" then
        ouverte = false
        local h, mn = texte:match("^(%d+)h(%d+)")
        j.sessions = j.sessions + 1
        j.minutes = j.minutes + (h and (tonumber(h) * 60 + tonumber(mn)) or 0)
        j.q = j.q + (tonumber(texte:match(" q(%d+)")) or 0)
        j.m = j.m + (tonumber(texte:match(" m(%d+)")) or 0)
        j.cuivre = j.cuivre + (ns.lireOr(texte) or 0)
      elseif code == "N" then
        j.niveaux = j.niveaux + 1
      elseif code == "E" and texte:find(" > ") and not texte:find(" > %-$") then
        j.pieces = j.pieces + 1
      elseif code == "Z" then
        table.insert(j.zones, texte)
      elseif code == "D" then
        local niv, zone, tueur = S.lireMort(texte)
        if niv then table.insert(j.morts, { niv = niv, zone = zone, tueur = tueur }) end
      elseif code == "I" then
        local zone, legende = S.lireImage(texte)
        if zone then table.insert(j.images, { zone = zone, legende = legende }) end
      elseif code == "P" then
        local cle, detail = texte:match("^(%S+)%s*(.*)$")
        if cle then table.insert(j.premieres, { cle = cle, detail = detail ~= "" and detail or nil }) end
      end
    end
  end
  -- Session en cours : comptée avec ses valeurs vivantes.
  if ouverte and type(enCours) == "table" and enCours.debut then
    j.sessions = j.sessions + 1
    j.minutes = j.minutes + math.floor(((maintenant or enCours.debut) - enCours.debut) / 60)
    j.q, j.m = j.q + (enCours.q or 0), j.m + (enCours.m or 0)
    j.cuivre = j.cuivre + ((enCours.orActuel or enCours.or0 or 0) - (enCours.or0 or 0))
  end
  return j
end

-- Titre honorifique du jour, tiré de ce que le joueur a fait. Renvoie une clé de L.
function S.titre(j)
  if j.m >= 3 then return "TITLE_RECKLESS" end
  if j.niveaux >= 2 then return "TITLE_UNSTOPPABLE" end
  if #j.premieres >= 2 then return "TITLE_PIONEER" end
  if #j.zones >= 3 then return "TITLE_WANDERER" end
  if j.q >= 15 then return "TITLE_HELPFUL" end
  if j.minutes < 30 then return "TITLE_PASSERBY" end
  return "TITLE_STEADFAST"
end

-- « Marek le Téméraire » : feminin choisit la forme du titre (français).
function S.nomTitre(nom, j, feminin)
  local cle = S.titre(j)
  local forme = feminin and L[cle .. "_F"] or nil
  if not forme or forme == cle .. "_F" then forme = L[cle] end
  return string.format(forme, nom), cle
end

-- Lignes du corps de la carte (texte simple, sans couleurs).
-- infos : niv1, xp1 (niveau et % actuels).
function S.lignesCarte(j, infos)
  local l = {}
  local resume = { string.format(L.CARD_PLAYED, math.floor(j.minutes / 60), j.minutes % 60),
                   string.format(L.RECAP_QUESTS, j.q) }
  if j.m > 0 then table.insert(resume, string.format(L.RECAP_DEATHS, j.m)) end
  if j.cuivre ~= 0 then table.insert(resume, ns.orAffiche(j.cuivre, true)) end
  table.insert(l, table.concat(resume, " · "))
  if j.niv0 and infos.niv1 then
    if infos.niv1 > j.niv0 then
      table.insert(l, string.format(L.CARD_LEVELS, j.niv0, infos.niv1))
    elseif j.xp0 and infos.xp1 and infos.xp1 > j.xp0 then
      table.insert(l, string.format(L.CARD_XP, infos.xp1 - j.xp0))
    end
  end
  if #j.premieres > 0 then
    table.insert(l, "")
    table.insert(l, L.CARD_FIRSTS)
    for _, p in ipairs(j.premieres) do table.insert(l, "  " .. S.textePremiere(p.cle, p.detail)) end
  end
  if #j.zones > 0 then
    table.insert(l, "")
    table.insert(l, string.format(L.CARD_ZONES, table.concat(j.zones, ", ")))
  end
  if #j.morts > 0 then
    table.insert(l, "")
    table.insert(l, L.CARD_DEATHS)
    for _, d in ipairs(j.morts) do table.insert(l, "  " .. S.texteMort(d.niv, d.zone, d.tueur)) end
  end
  if j.pieces > 0 then
    table.insert(l, "")
    table.insert(l, string.format(L.CARD_GEAR, j.pieces))
  end
  if #j.images > 0 then
    table.insert(l, "")
    table.insert(l, L.CARD_ALBUM)
    for _, im in ipairs(j.images) do table.insert(l, "  " .. string.format(L.ALBUM_LINE, im.zone, im.legende)) end
  end
  return l
end

-- Texte à coller dans Discord (gras en **…**, sans couleurs du jeu).
function S.texteDiscord(j, infos)
  local l = { string.format("**%s** · %s", infos.nomTitre, infos.sousTitre),
              string.format(L.CARD_DATE, infos.jourAffiche), "" }
  for _, ligne in ipairs(S.lignesCarte(j, infos)) do
    if ligne == L.CARD_FIRSTS or ligne == L.CARD_DEATHS or ligne == L.CARD_ALBUM then ligne = "**" .. ligne .. "**" end
    table.insert(l, ligne)
  end
  table.insert(l, "")
  table.insert(l, "_" .. L.CARD_FOOTER .. "_")
  return table.concat(l, "\n")
end

-- Événements du jeu (appelés par RacineJournal.lua) ------------------------------

-- Dernier coup reçu : source et instant (journal de combat, si le jeu le permet).
local agresseur, instantAgresseur

local function surCombat()
  if not CombatLogGetCurrentEventInfo then return end
  local _, sous, _, _, nomSource, _, _, guidCible, _, _, _, typeEnv = CombatLogGetCurrentEventInfo()
  -- Valeurs secrètes (client récent) : illisibles, on ignore.
  if issecretvalue and (issecretvalue(sous) or issecretvalue(guidCible)) then return end
  if type(sous) ~= "string" or not sous:find("_DAMAGE$") or guidCible ~= UnitGUID("player") then return end
  local nom
  if sous == "ENVIRONMENTAL_DAMAGE" and type(typeEnv) == "string" then
    nom = L["ENV_" .. typeEnv:upper()]
  elseif type(nomSource) == "string" and not (issecretvalue and issecretvalue(nomSource)) then
    nom = nomSource
  end
  if nom then agresseur, instantAgresseur = nom, GetTime() end
end

function S.demarrerCombat()
  if S.combat or not CreateFrame then return end
  S.combat = CreateFrame("Frame")
  -- pcall : le journal de combat peut être fermé aux addons selon la version du jeu.
  local ok = pcall(S.combat.RegisterEvent, S.combat, "COMBAT_LOG_EVENT_UNFILTERED")
  S.combatLisible = ok
  if ok then S.combat:SetScript("OnEvent", function() pcall(surCombat) end) end
end

-- Nom de la cible si elle est hostile, sinon nil.
local function cibleHostile()
  if UnitExists and UnitExists("target") and UnitCanAttack and UnitCanAttack("player", "target") then
    local nom = UnitName("target")
    if type(nom) == "string" and not (issecretvalue and issecretvalue(nom)) then return nom end
  end
end

-- Dernier ennemi ciblé (le journal de combat est fermé aux addons sur Forever) :
-- noté à chaque changement de cible et à l'entrée en combat.
local dernierEnnemi, instantEnnemi
function S.noterEnnemi()
  local nom = cibleHostile()
  if nom and GetTime then dernierEnnemi, instantEnnemi = nom, GetTime() end
end

-- Qui a tué le joueur : le dernier coup reçu (moins de 10 s), sinon la cible hostile,
-- sinon le dernier ennemi ciblé (moins de 60 s : à la mort, le jeu peut effacer la cible).
function S.tueur()
  if agresseur and GetTime and GetTime() - (instantAgresseur or 0) < 10 then return agresseur end
  local nom = cibleHostile()
  if nom then return nom end
  if dernierEnnemi and GetTime and GetTime() - (instantEnnemi or 0) < 60 then return dernierEnnemi end
end

function S.mort(db, noter, niveau, zone)
  noter("D", S.ligneMort(niveau, zone, S.tueur()))
  S.premiere(db, noter, "mort")
end

-- Arrivée dans une zone (connexion, changement de zone) : zone nouvelle, donjon, raid.
function S.lieu(db, noter, zone)
  S.zone(db, noter, zone)
  if IsInInstance then
    local dedans, typeInstance = IsInInstance()
    if dedans and (typeInstance == "party" or typeInstance == "raid") then
      local nom = GetInstanceInfo and GetInstanceInfo() or zone
      S.premiere(db, noter, typeInstance == "raid" and "raid" or "donjon", nettoyerZone(nom))
    end
  end
end

-- Qualité d'un objet qui vient d'être équipé : premier objet rare ou épique.
function S.objetEquipe(db, noter, qualite, nom)
  if not qualite then return end
  if qualite >= 4 then S.premiere(db, noter, "epique", nom)
  elseif qualite >= 3 then S.premiere(db, noter, "rare", nom) end
end
