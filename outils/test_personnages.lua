-- Test de Personnages.lua hors du jeu.
-- Usage, depuis outils/ : lua5.1 test_personnages.lua ..
local dossier = arg[1] or ".."
local echecs = 0
local function verifier(condition, message)
  print((condition and "OK    " or "ÉCHEC ") .. message)
  if not condition then echecs = echecs + 1 end
end

local maintenant = os.time({ year = 2026, month = 11, day = 28, hour = 23, min = 30 })
time = function(t) if t then return os.time(t) end return maintenant end
date = function(f, t) return os.date(f, t or maintenant) end
GetLocale = function() return "frFR" end
GetRealmName = function() return "Autreroyaume" end
UnitName = function() return "Gaspard" end
UnitClass = function() return "Paladin", "PALADIN" end
UnitLevel = function() return 9 end
UnitXP = function() return 1500 end
UnitXPMax = function() return 8800 end
GetXPExhaustion = function() return 1700 end
IsResting = function() return true end
GetZoneText = function() return "Forêt d'Elwynn (Elwynn Forest)" end
RAID_CLASS_COLORS = { PALADIN = { r = 0.96, g = 0.55, b = 0.73 }, HUNTER = { r = 0.67, g = 0.83, b = 0.45 } }

local ns = { db = { log = {}, metiers = { Minage = 45 } } }
for _, f in ipairs({ "Locales.lua", "Bilan.lua", "Argent.lua", "Personnages.lua" }) do
  assert(loadfile(dossier .. "/" .. f))("RacineJournal", ns)
end
local C = ns.personnages

-- Compte : Aelwyn relevé il y a 16 h, déconnecté à l'auberge ; un ancien sans détails.
RacineJournalCompte = { v = 1, persos = {
  ["Aelwyn-Royaume"] = { nom = "Aelwyn", classe = "HUNTER", classeNom = "Chasseresse",
    royaume = "Royaume", niveau = 19, xp = 2900, xpMax = 10000, repos = 3000, auRepos = true,
    quand = maintenant - 16 * 3600, zone = "Darnassus", metiers = { ["Dépeçage"] = 121 },
    points = { { maintenant - 16 * 3600, 28858 } } },
  ["Ancien-Autreroyaume"] = { nom = "Ancien", points = { { maintenant - 86400, 500 } } },
} }
ns.argent.charger()
ns.argent.noter(692, true)
C.releve()
local b = ns.argent.perso
verifier(b.niveau == 9 and b.zone == "Forêt d'Elwynn" and b.auRepos and b.metiers.Minage == 45,
  "relevé : niveau, zone sans le nom anglais, repos, métiers")

-- Estimation du repos
local s = RacineJournalCompte.persos["Aelwyn-Royaume"]
local estime = C.reposEstime(s, maintenant)
verifier(math.floor(estime) == 3000 + 10000 * 0.05 * 2, "auberge, 16 h : +10 % d'un niveau (" .. math.floor(estime) .. ")")
s.auRepos = false
verifier(math.floor(C.reposEstime(s, maintenant)) == 3000 + 10000 * 0.05 * 2 * 0.25, "hors repos, 16 h : quatre fois moins")
s.auRepos = true
verifier(C.reposEstime(s, maintenant + 30 * 86400) == 15000, "plafond : 150 % d'un niveau")
verifier(C.reposEstime({ xpMax = 0, quand = maintenant }, maintenant) == nil, "niveau maximum : pas d'estimation")

-- Texte de l'onglet
print("--- onglet Personnages ---")
print(C.texte())

-- Oublier
verifier(C.oublier("ancien") == 1 and RacineJournalCompte.persos["Ancien-Autreroyaume"] == nil, "oublier : personnage retiré")
verifier(C.oublier("Gaspard") == 0, "oublier : jamais le personnage connecté")
verifier(C.oublier("inconnu") == 0, "oublier : nom inconnu, rien")

print(echecs == 0 and "TOUT EST BON" or (echecs .. " ÉCHEC(S)"))
-- Déconnexion : le jeu renvoie des valeurs fausses ; seule l'heure est notée.
UnitLevel = function() return 8 end
UnitXPMax = function() return 0 end
GetAverageItemLevel = function() return 1, 1 end
maintenant = maintenant + 60
C.releve(true)
verifier(b.niveau == 9 and b.xpMax == 8800 and b.quand == maintenant, "déconnexion : niveau et XP gardés, heure notée")
C.releve()
verifier(b.niveau == 9 and b.xpMax == 8800, "barre d'XP vide hors niveau maximum : relevé ignoré")
print(echecs == 0 and "TOUT EST BON (déconnexion comprise)" or (echecs .. " ÉCHEC(S)"))
