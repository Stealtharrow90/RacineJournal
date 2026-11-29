-- Test de Progression.lua hors du jeu.
-- Usage, depuis outils/ : lua5.1 test_progression.lua ..
local dossier = arg[1] or ".."
local echecs = 0
local function verifier(condition, message)
  print((condition and "OK    " or "ÉCHEC ") .. message)
  if not condition then echecs = echecs + 1 end
end

local maintenant = os.time({ year = 2026, month = 11, day = 28, hour = 20, min = 0 })
time = function(t) if t then return os.time(t) end return maintenant end
date = function(f, t) return os.date(f, t or maintenant) end
GetLocale = function() return "frFR" end
local niveauJeu, xpJeu, xpMaxJeu, repos = 19, 2900, 10000, 0
UnitLevel = function() return niveauJeu end
UnitXP = function() return xpJeu end
UnitXPMax = function() return xpMaxJeu end
GetXPExhaustion = function() return repos end
local function avancer(minutes) maintenant = maintenant + minutes * 60 end

local ns = { db = { session = {}, log = {
  -- Session 1 : niveau 17, passe 18 au bout de 30 min, puis 19 au bout de 1 h 20 ; fin à 1 h 40.
  "2026-11-25 20:00 S niv17 xp50% ilvl9 1,00po Sombrivage",
  "2026-11-25 20:30 N 18",
  "2026-11-25 21:20 N 19",
  "2026-11-25 21:40 F 1h40 q5 m1 +0,50po ilvl9",
  -- Session 2 : tout au niveau 19, 45 min.
  "2026-11-26 18:00 S niv19 xp10% ilvl9 1,50po Sombrivage",
  "2026-11-26 18:45 F 0h45 q2 m0 +0,20po ilvl9",
  -- Session en cours (pas de F) : ignorée par la reprise.
  "2026-11-28 20:00 S niv19 xp29% ilvl9 1,70po Sombrivage",
} } }
for _, f in ipairs({ "Locales.lua", "Bilan.lua", "Progression.lua" }) do
  assert(loadfile(dossier .. "/" .. f))("RacineJournal", ns)
end
local P = ns.progression

-- 1. Reprise du journal
P.charger()
local n = ns.db.progression.niveaux
verifier(n[17] and n[17].secondes == 30 * 60, "reprise : niveau 17 = 30 min (partiel)")
verifier(n[18] and n[18].secondes == 50 * 60 and n[18].complet, "reprise : niveau 18 = 50 min, vu en entier")
verifier(n[19] and n[19].secondes == (20 + 45) * 60, "reprise : niveau 19 = 20 min + 45 min")
verifier(not n[17].complet and n[19].estime, "reprise : 17 partiel, temps marqué comme estimé")
P.charger()
verifier(n[19].secondes == 65 * 60, "reprise faite une seule fois")

-- 2. Mesures en jeu
P.demarrer()
avancer(10); xpJeu = 3900; P.xp()
avancer(10); P.quete(); xpJeu = 5400; P.xp()
verifier(n[19].secondes == 85 * 60 and n[19].xp == 2500, "en jeu : +20 min et 2 500 XP au niveau 19")
verifier(n[19].quetes == 1, "en jeu : 1 quête comptée")
-- Passage de niveau : PLAYER_LEVEL_UP puis PLAYER_XP_UPDATE (barre repartie de zéro)
avancer(30); niveauJeu = 20; P.niveauGagne(20)
xpJeu, xpMaxJeu = 600, 11000; P.xp()
verifier(n[19].xp == 2500 + (10000 - 5400) and n[20].xp == 600, "passage de niveau : la fin de la barre au 19, le début au 20 (" .. n[19].xp .. " / " .. n[20].xp .. ")")
verifier(n[19].secondes == 115 * 60, "passage de niveau : les 30 min vont au 19")
avancer(5); P.mort(); P.compter()
verifier(n[20] and n[20].secondes == 5 * 60 and n[20].morts == 1 and n[20].entre, "niveau 20 : 5 min, 1 mort, début vu")
verifier(ns.db.session.secondes == 55 * 60 and ns.db.session.xp == 2500 + 4600 + 600, "session : 55 min, 7 700 XP")

-- 3. Rythmes et estimation
local r7, xp7, s7 = P.rythme7j()
verifier(r7 and math.floor(r7) == math.floor(7700 / (55 * 60) * 3600), "rythme 7 jours : " .. P.nombre(r7) .. " XP/h")
local reste, base = P.estimation()
verifier(reste and math.floor(reste) == math.floor((11000 - 600) / r7 * 3600) and base == ns.L.PROG_BASE_7D,
  "estimation : " .. P.duree(reste) .. " (" .. tostring(base) .. ")")
verifier(P.nombre(12345) == "12 345" and P.nombre(999) == "999" and P.nombre(1234567) == "1 234 567", "nombres : 12 345, 999, 1 234 567")
verifier(P.duree(3 * 3600 + 40 * 60) == "3 h 40" and P.duree(55 * 60) == "55 min", "durées : 3 h 40, 55 min")

-- 4. Texte de l'onglet
repos = 500
print("--- onglet Progression ---")
print(P.texte())
print("--- accueil ---")
print(P.resumeAccueil())

print(echecs == 0 and "TOUT EST BON" or (echecs .. " ÉCHEC(S)"))
