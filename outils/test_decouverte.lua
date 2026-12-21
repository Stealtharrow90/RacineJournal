-- Test de Decouverte.lua hors du jeu : le filtre d'infobulle saute les lignes de
-- quête seulement quand la case est cochée.
-- Usage, depuis outils/ : lua5.1 test_decouverte.lua ..
local dossier = arg[1] or ".."
local echecs = 0
local function verifier(condition, message)
  print((condition and "OK    " or "ÉCHEC ") .. message)
  if not condition then echecs = echecs + 1 end
end
local filtres = {}
Enum = { TooltipDataLineType = { QuestObjective = 8, QuestTitle = 17, QuestPlayer = 18, UnitName = 2 } }
TooltipDataProcessor = { AddLinePreCall = function(t, f) filtres[t] = f end }
GetLocale = function() return "frFR" end
local ns = {}
for _, f in ipairs({ "Locales.lua", "Decouverte.lua" }) do
  assert(loadfile(dossier .. "/" .. f))("RacineJournal", ns)
end
ns.options = {}
verifier(filtres[8] and filtres[17] and filtres[18], "filtre posé sur les trois types de lignes de quête")
verifier(filtres[2] == nil, "les autres lignes ne sont pas filtrées")
verifier(not filtres[8](), "case décochée : la ligne « 0/5 » s'affiche")
ns.decouverte.regler("infobulles", true)
verifier(filtres[8]() == true and filtres[17]() == true, "case cochée : les lignes de quête sont sautées")
ns.decouverte.regler("infobulles", false)
verifier(not filtres[17](), "décochée à nouveau : affichage habituel")
verifier(ns.decouverte.demarrer() == true, "deuxième démarrage sans doublon")
print(echecs == 0 and "Tout est bon." or (echecs .. " échec(s)."))
