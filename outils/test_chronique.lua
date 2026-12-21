-- Test de Chronique.lua (la journée racontée) hors du jeu.
-- Usage, depuis outils/ : lua5.1 test_chronique.lua ..
local dossier = arg[1] or ".."
local echecs = 0
local function verifier(condition, message)
  print((condition and "OK    " or "ÉCHEC ") .. message)
  if not condition then echecs = echecs + 1 end
end

for _, langue in ipairs({ "frFR", "enUS" }) do
  GetLocale = function() return langue end
  local ns = {}
  for _, f in ipairs({ "Locales.lua", "Bilan.lua", "Souvenirs.lua", "Chronique.lua" }) do
    assert(loadfile(dossier .. "/" .. f))("RacineJournal", ns)
  end
  local S, C = ns.souvenirs, ns.chronique
  local log = {
    "2026-12-20 21:10 S niv21 xp82% ilvl30 3po0pa0pc Orneval (Ashenvale)",
    "2026-12-20 21:30 Z Sombrivage",
    "2026-12-20 21:40 P vol",
    "2026-12-20 21:54 D niv21 Orneval",
    "2026-12-20 22:20 D niv21 Orneval · Clampant épineux",
    "2026-12-20 22:30 N niv22",
    "2026-12-20 22:40 F 1h30 q7 m2 +0po3pa52pc ilvl30",
    "2026-12-21 09:00 S niv22 xp5% ilvl30 3po3pa52pc Sombrivage (Darkshore)",
    "2026-12-21 09:20 F 0h20 q0 m0 +0po0pa0pc ilvl30",
  }
  verifier(#S.jours(log) == 2 and S.jours(log)[1] == "2026-12-20", langue .. " : deux jours joués, dans l'ordre")
  local j = S.journee(log, "2026-12-20")
  verifier(j.heure == "21:10" and j.zoneDepart == "Orneval (Ashenvale)", langue .. " : heure et zone de départ lues")
  local infos = { nom = "Stealtharrow", feminin = true, niv1 = 22 }
  local p = C.chapitre(j, infos)
  local tout = table.concat(p, "\n\n")
  print(tout)
  verifier(#p == 3, langue .. " : trois paragraphes")
  verifier(not tout:find("{"), langue .. " : aucun champ oublié")
  verifier(not tout:find("%(Ashenvale%)"), langue .. " : nom anglais de la zone retiré")
  verifier(tout:find("Clampant épineux", 1, true), langue .. " : le tueur est nommé")
  verifier(tout:find("22", 1, true), langue .. " : le niveau atteint apparaît")
  verifier(table.concat(C.chapitre(j, infos)) == table.concat(p), langue .. " : même journée, même texte")
  local calme = C.chapitre(S.journee(log, "2026-12-21"), { nom = "Stealtharrow", feminin = false, niv1 = 22, xp1 = 5 })
  print(table.concat(calme, "\n\n"))
  verifier(#calme >= 2 and not table.concat(calme):find("{"), langue .. " : journée calme racontée sans trou")
  verifier(not tout:find("de elle", 1, true), langue .. " : élision « d'elle »")
  verifier(C.moment("09:00") == "MATIN" and C.moment("02:00") == "NUIT", langue .. " : moments de la journée")
end
print(echecs == 0 and "Tout est bon." or (echecs .. " échec(s)."))
