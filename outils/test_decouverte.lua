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
-- Mini-carte : filtre trouvé par son nom, remis comme avant quand on décoche.
local suivi = { { name = "Banquier", active = true }, { name = "Suivi des points d'intérêts de quêtes", active = true } }
C_Minimap = { GetNumTrackingTypes = function() return #suivi end,
  GetTrackingInfo = function(i) return suivi[i] end,
  SetTracking = function(i, v) suivi[i].active = v end }
verifier(ns.decouverte.filtrePOI() == 2, "filtre des repères de quête trouvé par son nom")
ns.decouverte.regler("minicarte", true)
verifier(suivi[2].active == false and suivi[1].active, "case cochée : seuls les repères de quête sont cachés")
ns.decouverte.regler("minicarte", false)
verifier(suivi[2].active == true, "décochée : les repères reviennent")
suivi[2].active = false
ns.decouverte.regler("minicarte", true); ns.decouverte.regler("minicarte", false)
verifier(suivi[2].active == false, "déjà décoché avant : Racine ne le réactive pas")
print(echecs == 0 and "Tout est bon." or (echecs .. " échec(s)."))
