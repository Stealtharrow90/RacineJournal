-- Test de Notes.lua hors du jeu (données, rappels, accueil).
-- Usage, depuis outils/ : lua5.1 test_notes.lua ..
local dossier = arg[1] or ".."
local echecs = 0
local function verifier(condition, message)
  print((condition and "OK    " or "ÉCHEC ") .. message)
  if not condition then echecs = echecs + 1 end
end

local maintenant = os.time({ year = 2026, month = 11, day = 29, hour = 14, min = 0 })
time = function(t) if t then return os.time(t) end return maintenant end
date = function(f, t) return os.date(f, t or maintenant) end
GetLocale = function() return "frFR" end
GetZoneText = function() return "Darnassus (Darnassus)" end
UnitLevel = function() return 19 end
local nomPerso = "Aelwyn"
UnitName = function() return nomPerso end
GetRealmName = function() return "Royaume" end
C_Map = {
  GetBestMapForUnit = function() return 1457 end,
  GetPlayerMapPosition = function() return { GetXY = function() return 0.452, 0.678 end } end,
}

local nouveautes = {}
local ns = { db = {} }
for _, f in ipairs({ "Locales.lua", "Themes.lua", "Bilan.lua", "Notes.lua" }) do
  assert(loadfile(dossier .. "/" .. f))("RacineJournal", ns)
end
ns.notifs = { ajouter = function(texte, _, cle) table.insert(nouveautes, { texte = texte, cle = cle }) end }
RacineJournalCompte = { persos = {} }
local N = ns.notes

-- 1. Enregistrer, portée, ordre
local a = N.enregistrer(nil, { texte = "Garder le cuir épais", pensebete = true })
maintenant = maintenant + 60
local b = N.enregistrer(nil, { texte = "Vendre la soie à Darnassus", commune = true, rappel = "zone", valeur = "Darnassus" })
maintenant = maintenant + 60
local c = N.enregistrer(nil, { texte = "Acheter Visée", pensebete = true, rappel = "niveau", valeur = "20" })
verifier(#ns.db.notes == 2 and #RacineJournalCompte.notes == 1, "portée : 2 notes du personnage, 1 commune au compte")
local toutes = N.toutes()
verifier(#toutes == 3 and toutes[1] == c, "liste : 3 notes, la plus récente d'abord")
N.cocher(c, true)
verifier(N.toutes()[3] == c, "un pense-bête coché passe en bas de la liste")
N.cocher(c, false)

-- 2. Modifier : changer de portée déplace la note
N.enregistrer(a, { texte = "Garder le cuir épais (x10)", pensebete = true, commune = true })
verifier(#ns.db.notes == 1 and #RacineJournalCompte.notes == 2 and a.texte:find("x10"), "modifier : la note passe au compte")

-- 3. Rappels
N.declencher("zone", "Darnassus (Darnassus)")
verifier(#nouveautes == 1 and nouveautes[1].texte:find("soie"), "zone : rappel en entrant à Darnassus (nom anglais ignoré)")
N.declencher("zone", "Darnassus")
verifier(#nouveautes == 1, "zone : une seule fois par session")
N.declencher("zone", "Sombrivage")
verifier(#nouveautes == 1, "zone : rien ailleurs")
N.declencher("niveau", 19)
verifier(#nouveautes == 1, "niveau : rien avant le 20")
N.declencher("niveau", 20)
verifier(#nouveautes == 2 and nouveautes[2].texte:find("Visée"), "niveau : rappel au 20")
N.declencher("niveau", 21)
verifier(#nouveautes == 2 and c.rappel.faits["Aelwyn-Royaume"], "niveau : une seule fois")
local d = N.enregistrer(nil, { texte = "Récupérer le courrier", pensebete = true, rappel = "courrier" })
N.cocher(d, true)
N.declencher("courrier")
verifier(#nouveautes == 2, "pense-bête déjà coché : pas de rappel")
N.cocher(d, false)
N.declencher("courrier")
verifier(#nouveautes == 3, "boîte aux lettres : rappel")

-- 4. Accueil, position, effacer
local accueil = N.resumeAccueil()
verifier(accueil and accueil:find("Pense%-bêtes %(3%)"), "accueil : " .. tostring(accueil))
verifier(N.position() == "Darnassus (45.2, 67.8)", "position : " .. N.position())
N.cocher(a, true); N.cocher(d, true)
verifier(N.effacerCochees() == 2 and #N.toutes() == 2, "effacer les cochés : 2 pense-bêtes retirés")
N.supprimer(b)
verifier(#N.toutes() == 1, "supprimer une note")

print(echecs == 0 and "TOUT EST BON" or (echecs .. " ÉCHEC(S)"))
-- 5. Liens d'objets dans un texte (ligne « Objets : » de l'éditeur)
local lien1 = "|cff1eff00|Hitem:2318::::::::19:::::::|h[Cuir léger]|h|r"
local lien2 = "|cffffffff|Hitem:2589::::::::19:::::::|h[Étoffe de lin]|h|r"
local liens = N.liensDe("Garder " .. lien1 .. " et " .. lien2 .. " pour la quête")
verifier(#liens == 2 and liens[1] == lien1 and liens[2] == lien2, "liens : 2 objets retrouvés dans le texte")
verifier(#N.liensDe("Aucun objet ici") == 0, "liens : aucun dans un texte simple")
print(echecs == 0 and "TOUT EST BON (liens compris)" or (echecs .. " ÉCHEC(S)"))
-- 6. Couleur de qualité des versions récentes (|cnIQ…:) et lien sans couleur
local lien3 = "|cnIQ1:|Hitem:858::::::::9:::::::|h[Potion de soins inférieure]|h|r"
local lien4 = "|Hitem:2318::::::::9:::::::|h[Cuir léger]|h"
local l2 = N.liensDe("Avant " .. lien3 .. " puis " .. lien4 .. " et " .. lien1)
verifier(#l2 == 3 and l2[1] == lien3 and l2[2] == lien4 and l2[3] == lien1,
  "liens : couleur récente, sans couleur et classique, dans l'ordre")
print(echecs == 0 and "TOUT EST BON (formes récentes comprises)" or (echecs .. " ÉCHEC(S)"))

-- 7. Aperçu : lettres accentuées entières, liens jamais coupés (corrections du 2026-12-06)
local ap = N.apercu
verifier(ap("Été à Darnassus", 60) == "Été à Darnassus", "aperçu : texte court inchangé")
local court = ap("ééééé", 3)
verifier(court == "ééé|r…", "aperçu : 3 lettres accentuées gardées entières (" .. court .. ")")
local avecLien = ap("Garder " .. lien1 .. " pour plus tard", 10)
verifier(avecLien == "Garder |r…", "aperçu : un lien trop long n'est pas coupé (" .. avecLien .. ")")
local lienEntier = ap("Garder " .. lien1 .. " pour plus tard", 20)
verifier(lienEntier:find(lien1, 1, true) ~= nil, "aperçu : un lien qui tient reste entier")
local couleur = ap("|cff999999abcdef|r", 3)
verifier(couleur == "|cff999999abc|r…", "aperçu : un code de couleur ne compte pas (" .. couleur .. ")")

-- 8. Rappel de niveau d'une note commune : une fois sur chaque personnage
local e2 = N.enregistrer(nil, { texte = "Note commune niveau 10", commune = true, rappel = "niveau", valeur = "10" })
local avant = #nouveautes
N.declencher("niveau", 12)
N.declencher("niveau", 13)
verifier(#nouveautes == avant + 1, "note commune : sonne une fois sur le premier personnage")
nomPerso = "Gaspard"
N.declencher("niveau", 11)
verifier(#nouveautes == avant + 2, "note commune : sonne aussi sur un autre personnage")
nomPerso = "Aelwyn"
N.supprimer(e2)

-- 9. Rappels de zone gardés dans la session : un /reload ne les refait pas sonner
ns.db.session = { debut = maintenant }
local z = N.enregistrer(nil, { texte = "Zone Sombrivage", rappel = "zone", valeur = "Sombrivage" })
avant = #nouveautes
N.declencher("zone", "Sombrivage")
verifier(#nouveautes == avant + 1 and ns.db.session.rappels[z.id .. ":zone"], "zone : noté dans la session")
-- /reload : le fichier est rechargé (variables locales perdues), la session est gardée.
assert(loadfile(dossier .. "/Notes.lua"))("RacineJournal", ns)
ns.notes.declencher("zone", "Sombrivage")
verifier(#nouveautes == avant + 1, "zone : pas de nouveau rappel après un /reload")
ns.db.session = { debut = maintenant + 3600 } -- nouvelle connexion
ns.notes.declencher("zone", "Sombrivage")
verifier(#nouveautes == avant + 2, "zone : sonne à nouveau à la connexion suivante")
print(echecs == 0 and "TOUT EST BON (corrections du 2026-12-06 comprises)" or (echecs .. " ÉCHEC(S)"))
