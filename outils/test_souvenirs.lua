-- Test de Souvenirs.lua (zones, morts, premières fois, carte du jour) hors du jeu.
-- Usage, depuis outils/ : lua5.1 test_souvenirs.lua ..
local dossier = arg[1] or ".."
local echecs = 0
local function verifier(condition, message)
  print((condition and "OK    " or "ÉCHEC ") .. message)
  if not condition then echecs = echecs + 1 end
end

GetLocale = function() return "frFR" end
local ns = {}
for _, f in ipairs({ "Locales.lua", "Bilan.lua", "Souvenirs.lua" }) do
  assert(loadfile(dossier .. "/" .. f))("RacineJournal", ns)
end
local S = ns.souvenirs

-- Journal de départ : un personnage suivi avant cette version (une mort déjà).
local db = { log = {
  "2026-12-17 20:00 S niv8 xp40% ilvl? 0po50pa0pc Teldrassil (Teldrassil)",
  "2026-12-17 21:00 F 1h00 q6 m1 +0po30pa0pc ilvl?",
} }
local notes = {}
local function noter(code, texte) table.insert(db.log, "2026-12-18 20:10 " .. code .. " " .. texte); table.insert(notes, code .. " " .. texte) end

verifier(S.initialiser(db, 8, { 1, 2 }, "Sombrivage (Darkshore)"), "premier passage fait")
verifier(db.premieres.mort == true, "la mort d'avant compte déjà : pas de « première mort »")
verifier(not db.premieres.vol and not db.premieres.rare, "niveau 8, objets communs : vol et rare restent à vivre")
verifier(db.zones["Sombrivage"] and db.zones["Teldrassil (Teldrassil)"], "zones déjà connues (zone actuelle et lignes S)")
verifier(S.initialiser(db, 8, {}, "x") == false, "deuxième passage : rien ne change")

verifier(S.zone(db, noter, "Sombrivage (Darkshore)") == false, "zone déjà connue : pas notée")
verifier(S.zone(db, noter, "Orneval (Ashenvale)") == true and notes[#notes] == "Z Orneval", "nouvelle zone notée, sans le nom anglais")
verifier(S.zone(db, noter, "Orneval") == false, "même zone : notée une seule fois")

verifier(S.zone(db, noter, "Ashenvale") == false, "même zone, jeu passé en anglais : pas une découverte")
db.zones["Felwood"] = true
verifier(S.zone(db, noter, "Gangrebois (Felwood)") == false, "zone vue en anglais, puis jeu en français : connue")
verifier(S.premiere(db, noter, "vol") and notes[#notes] == "P vol", "premier vol noté")
verifier(not S.premiere(db, noter, "vol"), "deuxième vol : rien")
S.objetEquipe(db, noter, 3, "Bottes de cuir")
verifier(notes[#notes] == "P rare Bottes de cuir", "premier objet rare noté avec son nom")
S.objetEquipe(db, noter, 2, "Ceinture")
verifier(notes[#notes] == "P rare Bottes de cuir", "objet peu commun : pas de première fois")

-- Mort : ligne D puis relecture.
local ligne = S.ligneMort(12, "Orneval (Ashenvale)", "Murloc des marées")
verifier(ligne == "niv12 Orneval · Murloc des marées", "ligne D : " .. ligne)
local niv, zone, tueur = S.lireMort(ligne)
verifier(niv == 12 and zone == "Orneval" and tueur == "Murloc des marées", "ligne D relue")
niv, zone, tueur = S.lireMort("niv5 Les Tarides")
verifier(niv == 5 and zone == "Les Tarides" and tueur == nil, "ligne D sans tueur relue")
verifier(S.texteLigne("D", ligne) == "Mort au niveau 12 à Orneval, face à Murloc des marées", "mort lisible")
verifier(S.texteLigne("P", "donjon Les Mortemines") == "Premier donjon : Les Mortemines", "première fois lisible")
verifier(S.texteLigne("P", "monture") == "Première chevauchée", "première fois sans détail")
verifier(S.texteLigne("Z", "Orneval") == "Premiers pas : Orneval", "zone lisible")
verifier(S.texteLigne("S", "niv1") == nil, "les autres codes ne sont pas touchés")

-- Journée : une session finie, une en cours.
local log = {
  "2026-12-17 22:00 S niv7 xp10% ilvl? 0po10pa0pc Teldrassil",
  "2026-12-17 22:30 F 0h30 q2 m0 +0po5pa0pc ilvl?",
  "2026-12-18 14:00 S niv8 xp40% ilvl? 0po50pa0pc Teldrassil",
  "2026-12-18 14:20 N 9",
  "2026-12-18 14:30 Z Sombrivage",
  "2026-12-18 14:40 D niv9 Sombrivage · Ours",
  "2026-12-18 14:41 P mort",
  "2026-12-18 15:00 E Pieds: - > Bottes (12)",
  "2026-12-18 15:10 F 1h10 q8 m1 +1po0pa0pc ilvl?",
  "2026-12-18 20:00 S niv9 xp60% ilvl? 1po50pa0pc Sombrivage",
  "2026-12-18 20:30 N 10",
  "2026-12-18 20:40 P donjon Les Mortemines",
}
local enCours = { debut = os.time({ year = 2026, month = 12, day = 18, hour = 20 }), q = 3, m = 0, or0 = 15000, orActuel = 17500 }
verifier(S.dernierJour(log) == "2026-12-18", "jour de la dernière session")
local j = S.journee(log, "2026-12-18", enCours, enCours.debut + 45 * 60)
verifier(j.sessions == 2 and j.minutes == 70 + 45, "durée : session finie + en cours (" .. j.minutes .. " min)")
verifier(j.q == 11 and j.m == 1, "quêtes et morts additionnées")
verifier(j.cuivre == 10000 + 2500, "or : session finie + en cours")
verifier(j.niv0 == 8 and j.xp0 == 40 and j.niveaux == 2, "niveau de départ et niveaux gagnés")
verifier(#j.zones == 1 and #j.morts == 1 and j.morts[1].tueur == "Ours", "zones et morts du jour")
verifier(#j.premieres == 2 and j.premieres[2].detail == "Les Mortemines", "premières fois du jour")
verifier(j.pieces == 1, "pièces d'équipement")

verifier(S.titre(j) == "TITLE_UNSTOPPABLE", "titre : deux niveaux gagnés")
verifier(S.nomTitre("Marek", j, false) == "Marek l'Inarrêtable", "nom et titre")
verifier(S.titre({ m = 3, niveaux = 0, premieres = {}, zones = {}, q = 0, minutes = 60 }) == "TITLE_RECKLESS", "titre : trois morts")
verifier(S.nomTitre("Aelis", { m = 0, niveaux = 0, premieres = {}, zones = {}, q = 0, minutes = 10 }, true) == "Aelis la Passante", "titre au féminin")

local lignes = S.lignesCarte(j, { niv1 = 10, xp1 = 5 })
local texte = table.concat(lignes, "\n")
verifier(texte:find("1h55 de jeu", 1, true) and texte:find("Niveau 8 » 10", 1, true), "carte : résumé et niveaux")
verifier(texte:find("Premier donjon : Les Mortemines", 1, true) and texte:find("Mort au niveau 9 à Sombrivage, face à Ours", 1, true), "carte : premières fois et morts")
local discord = S.texteDiscord(j, { niv1 = 10, xp1 = 5, nomTitre = "Marek l'Inarrêtable", sousTitre = "Niveau 10", jourAffiche = "18/12/2026" })
verifier(discord:find("**Marek l'Inarrêtable**", 1, true) and discord:find("Racine : Carnet de route", 1, true), "texte Discord : nom en gras et signature")
verifier(not discord:find("|c", 1, true), "texte Discord sans codes couleur du jeu")
print(discord)

print(echecs == 0 and "Tout est bon." or (echecs .. " échec(s)."))
os.exit(echecs == 0 and 0 or 1)
