-- Test de la logique de l'or (Argent.lua) hors du jeu.
-- Usage, depuis outils/ : lua5.1 test_argent.lua ..
local dossier = arg[1] or ".."
local echecs = 0
local function verifier(condition, message)
  print((condition and "OK    " or "ÉCHEC ") .. message)
  if not condition then echecs = echecs + 1 end
end

local maintenant = os.time({ year = 2026, month = 11, day = 28, hour = 22, min = 0 })
time = function(t) if t then return os.time(t) end return maintenant end
date = function(f, t) return os.date(f, t or maintenant) end
GetLocale = function() return "frFR" end
GetRealmName = function() return "Royaume" end
UnitName = function() return "Aelwyn" end
UnitClass = function() return "Chasseresse", "HUNTER" end

local ns = { db = { log = {
  "ancien essai",
  "2026-11-27 00:26 S niv19 xp29% ilvl9 2,56po Kalimdor",        -- ancien format
  "2026-11-27 00:38 F 0h11 q0 m0 +0,00po ilvl9",
  "2026-11-28 19:46 S niv19 xp29% ilvl9 2po57pa7pc Darnassus",   -- nouveau format
  "2026-11-28 20:30 F 0h44 q2 m0 +1po10pa5pc ilvl9",
} } }
for _, f in ipairs({ "Locales.lua", "Bilan.lua", "Argent.lua" }) do
  assert(loadfile(dossier .. "/" .. f))("RacineJournal", ns)
end
local A = ns.argent

-- 1. Reprise du journal
local pts = A.depuisJournal(ns.db.log)
verifier(#pts == 4, "journal : 4 points repris (2 sessions × début et fin)")
verifier(pts[1][2] == 25600 and pts[2][2] == 25600, "ancien format : 2 po 56 pa, gain nul")
verifier(pts[3][2] == 25707 and pts[4][2] == 25707 + 11005, "nouveau format : 2 po 57 pa 7 pc puis +1 po 10 pa 5 pc")

-- 2. Chargement : le personnage est créé avec son historique
RacineJournalCompte = nil
A.charger()
verifier(RacineJournalCompte.persos["Aelwyn-Royaume"] ~= nil, "personnage créé dans la sauvegarde du compte")
verifier(#A.perso.points == 4 and A.perso.classe == "HUNTER", "historique repris et classe notée")

-- 3. Relevés : un nouveau point à la connexion, puis au plus un par quart d'heure
A.noter(36712, true)
local n = #A.perso.points
maintenant = maintenant + 5 * 60
A.noter(40000)
verifier(#A.perso.points == n + 1, "5 min après la connexion : nouveau point (le point de connexion est gardé)")
maintenant = maintenant + 5 * 60
A.noter(41000)
verifier(#A.perso.points == n + 1 and A.perso.points[#A.perso.points][2] == 41000, "même quart d'heure : le dernier point est mis à jour")
A.noter(41000)
verifier(#A.perso.points == n + 1, "montant inchangé : rien")
maintenant = maintenant + 20 * 60
A.noter(39000)
verifier(#A.perso.points == n + 2, "20 min plus tard : nouveau point")

-- 4. Compactage : au-delà de 14 jours, un point par jour
local vieux = {}
local base = os.time({ year = 2026, month = 10, day = 29, hour = 8, min = 0 }) -- 4 relevés de 8 h à 11 h
for jour = 0, 2 do
  for h = 0, 3 do table.insert(vieux, { base + jour * 86400 + h * 3600, jour * 100 + h }) end
end
table.insert(vieux, { maintenant - 3600, 999 })
table.insert(vieux, { maintenant - 1800, 1000 })
local compacte = A.compacter(vieux, maintenant)
verifier(#compacte == 5, "compactage : 3 jours anciens → 3 points, 2 récents gardés (" .. #compacte .. ")")
verifier(compacte[1][2] == 3 and compacte[3][2] == 203, "compactage : on garde le dernier point de chaque jour")

-- 5. Séries
local s = A.serie(A.perso.points, maintenant - 3600 * 2, maintenant)
verifier(s[1][1] == maintenant - 7200 and s[#s][1] == maintenant, "série : bords gauche et droit présents")
verifier(s[#s][2] == 39000, "série : valeur actuelle au bord droit")
local persos = {
  a = { points = { { 100, 1000 }, { 300, 1500 } } },
  b = { points = { { 200, 5000 } } },           -- second personnage, connu à partir de 200
}
local sc = A.serieCompte(persos, 50, 400)
local attendu = { [50] = nil, [100] = 1000, [200] = 6000, [300] = 6500, [400] = 6500 }
local okCompte = true
for _, p in ipairs(sc) do if attendu[p[1]] ~= p[2] then okCompte = false end end
verifier(okCompte and #sc == 4, "compte : total des dernières valeurs connues (1000, 6000, 6500, 6500)")
verifier(A.premierInstant(persos) == 100, "premier relevé du compte")

print(echecs == 0 and "TOUT EST BON" or (echecs .. " ÉCHEC(S)"))
-- 6. Étiquettes de l'axe : jamais deux fois la même pour 5 graduations
local function etiquettes(mini, maxi)
  local t, vus, distinctes = {}, {}, true
  for i = 1, 5 do
    local e = A.libelleOr(mini + (maxi - mini) * (i - 1) / 4, maxi - mini)
    if vus[e] then distinctes = false end
    vus[e] = true
    t[#t + 1] = e
  end
  return table.concat(t, " | "), distinctes
end
for _, cas in ipairs({ { 25500, 25810 }, { 20000, 31000 }, { 100000, 900000 }, { 25600, 25700 } }) do
  local texte, ok = etiquettes(cas[1], cas[2])
  verifier(ok, "axe " .. cas[1] .. "→" .. cas[2] .. " : " .. texte)
end
print(echecs == 0 and "TOUT EST BON (axe compris)" or (echecs .. " ÉCHEC(S)"))

-- 3. Total du compte : le balayage en un passage (2026-12-06) donne exactement le même
-- résultat que l'ancien calcul direct, sur des historiques tirés au hasard.
local function totalDirect(persos, debut, fin)
  local instants, vus = { debut, fin }, {}
  for _, p in pairs(persos) do
    for _, pt in ipairs(p.points) do
      if pt[1] > debut and pt[1] < fin and not vus[pt[1]] then vus[pt[1]] = true; table.insert(instants, pt[1]) end
    end
  end
  table.sort(instants)
  local s = {}
  for _, t in ipairs(instants) do
    local total, connu = 0, false
    for _, p in pairs(persos) do
      local v
      for _, pt in ipairs(p.points) do if pt[1] <= t then v = pt[2] else break end end
      if v then total, connu = total + v, true end
    end
    if connu then table.insert(s, { t, total }) end
  end
  return s
end
math.randomseed(42)
local identiques = true
for _ = 1, 200 do
  local persos = {}
  for k = 1, math.random(1, 6) do
    local pts, t = {}, math.random(0, 500)
    for _ = 1, math.random(0, 40) do
      t = t + math.random(1, 50)
      table.insert(pts, { t, math.random(0, 1000000) })
    end
    persos["P" .. k] = { points = pts }
  end
  local debut, fin = math.random(0, 800), 0
  fin = debut + math.random(1, 1500)
  local a, b = A.serieCompte(persos, debut, fin), totalDirect(persos, debut, fin)
  if #a ~= #b then identiques = false end
  for i = 1, math.min(#a, #b) do
    if a[i][1] ~= b[i][1] or a[i][2] ~= b[i][2] then identiques = false end
  end
end
verifier(identiques, "total du compte : même résultat que le calcul direct (200 tirages)")
-- Rapidité : 10 personnages × 1 500 points chacun.
local gros = {}
for k = 1, 10 do
  local pts = {}
  for i = 1, 1500 do table.insert(pts, { i * 60 + k, i * 100 }) end
  gros["P" .. k] = { points = pts }
end
local t0 = os.clock()
local serie = A.serieCompte(gros, 0, 1501 * 60)
local duree = os.clock() - t0
verifier(#serie > 10000 and duree < 0.5, string.format("total du compte rapide : %d points en %.3f s", #serie, duree))

-- 4. Bilan : une session interrompue (pas de ligne F) ne compte pas comme session.
local bilan = ns.bilan({
  "2026-11-28 10:00 S niv19 xp10% ilvl9 1po0pa0pc Darnassus",
  "2026-11-28 10:05 E Mains: - > Gants (9)",            -- jeu planté : pas de F
  "2026-11-28 14:00 S niv19 xp20% ilvl9 1po0pa0pc Darnassus",
  "2026-11-28 15:00 F 1h00 q3 m0 +0po50pa0pc ilvl9",
  "2026-11-29 09:00 S niv20 xp5% ilvl9 1po50pa0pc Darnassus",
})
verifier(bilan and bilan.sessions == 1 and bilan.minutes == 60 and #bilan.pieces == 1,
  "bilan : session plantée ignorée, ses objets gardés")
print(echecs == 0 and "TOUT EST BON (corrections du 2026-12-06 comprises)" or (echecs .. " ÉCHEC(S)"))
