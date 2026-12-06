-- Test de Talents.lua hors du jeu, sur le vrai arbre du chasseur (arbre_chasseur.lua).
-- Usage, depuis outils/ : lua5.1 test_talents.lua ..
local dossier = arg[1] or ".."
local A = dofile("arbre_chasseur.lua")
local echecs = 0
local function verifier(condition, message)
  print((condition and "OK    " or "ÉCHEC ") .. message)
  if not condition then echecs = echecs + 1 end
end

-- Faux jeu : l'arbre du chasseur, rangs modifiables.
local rangs, hashJeu, parId = {}, {}, {}
for i, v in ipairs(A.hash) do hashJeu[i] = v end
for _, n in ipairs(A.noeuds) do rangs[n.id] = n.rang; parId[n.id] = n end
GetLocale = function() return "frFR" end
niveauJoueur = 19
UnitLevel = function() return niveauJoueur end
date = function(f) return os.date(f, os.time({ year = 2026, month = 11, day = 28, hour = 21, min = 30 })) end
time = os.time
C_ClassTalents = { GetActiveConfigID = function() return 1 end }
C_Traits = {
  GetConfigInfo = function() return { treeIDs = { 1091 } } end,
  GetTreeHash = function() return hashJeu end,
  GetTreeNodes = function() local l = {} for _, n in ipairs(A.noeuds) do l[#l + 1] = n.id end return l end,
  GetNodeInfo = function(_, id)
    local n = parId[id]
    local liens = {} for _, c in ipairs(n.liens or {}) do liens[#liens + 1] = { targetNode = c } end
    return { posX = n.x, posY = n.y, maxRanks = n.max, ranksPurchased = rangs[id], entryIDs = { id }, visibleEdges = liens }
  end,
  GetEntryInfo = function(_, e) return { definitionID = e } end,
  GetDefinitionInfo = function(d) return { overrideName = parId[d].nom } end,
  GenerateImportString = function() return A.chaine end,
}
local nouveautes = {}
local ns = { db = {} }
for _, f in ipairs({ "Locales.lua", "Bilan.lua", "Talents.lua" }) do
  assert(loadfile(dossier .. "/" .. f))("RacineJournal", ns)
end
ns.notifs = { ajouter = function(texte) table.insert(nouveautes, texte) end, ICONES = {} }
local T = ns.talents

-- Encodeur (l'inverse du décodeur) pour fabriquer des chaînes de test.
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function encoder(cible, hash)
  local bits = {}
  local function ecrire(v, n) for _ = 1, n do bits[#bits + 1] = v % 2; v = math.floor(v / 2) end end
  ecrire(2, 8); ecrire(1485, 16)
  for i = 1, 16 do ecrire(hash[i] or 0, 8) end
  for _, n in ipairs(A.noeuds) do
    local r = cible[n.id]
    if r then
      ecrire(1, 1); ecrire(1, 1)
      if r < n.max then ecrire(1, 1); ecrire(r, 6) else ecrire(0, 1) end
      ecrire(0, 1)
    else
      ecrire(0, 1)
    end
  end
  while #bits % 6 ~= 0 do bits[#bits + 1] = 0 end
  local s = {}
  for i = 1, #bits, 6 do
    local v = 0
    for j = 5, 0, -1 do v = v * 2 + bits[i + j] end
    s[#s + 1] = B64:sub(v + 1, v + 1)
  end
  return table.concat(s)
end
local function idDe(nom) for _, n in ipairs(A.noeuds) do if n.nom == nom then return n.id end end end

-- 1. Ta vraie chaîne -------------------------------------------------------------
local ordre = C_Traits.GetTreeNodes()
local r = T.decoder(A.chaine, ordre)
local n = 0
for _ in pairs(r.cible) do n = n + 1 end
verifier(r and n == 4, "vraie chaîne : 4 talents décodés")
verifier(encoder({ [104960] = 5, [104972] = 2, [104975] = 2, [104976] = 1 }, A.hash) == A.chaine,
  "l'encodeur de test redonne exactement ta chaîne")

-- 2. Un plan Maîtrise des bêtes à 31 points --------------------------------------
local cible = {
  [idDe("Aspects mortels")] = 5, [idDe("Entraînement à l'Endurance")] = 5, [idDe("Feu focalisé")] = 2,
  [idDe("Science des chemins")] = 2, [idDe("Rapidité bestiale")] = 1, [idDe("Fureur libérée")] = 5,
  [idDe("Ferocité")] = 5, [idDe("Intimidation")] = 1, [idDe("Discipline bestiale")] = 2,
  [idDe("Frénésie")] = 3,
}
local plan, erreur = T.importer(encoder(cible, A.hash), "Bêtes 31")
verifier(plan and #plan.ordre == 31, "plan à 31 points importé" .. (erreur and (" : " .. erreur) or ""))
-- Colonne d'un nœud d'après sa position (Bêtes < 4000 < Précision < 8000 < Survie).
local function colonne(id) local x = parId[id].x; return x < 4000 and 1 or (x < 8000 and 2 or 3) end
-- Vérifie : colonnes d'un seul tenant, et rangée par rangée dans chaque colonne.
local function ordreValide(o)
  local vues, colonnePrecedente, yPrecedent = {}, nil, 0
  for _, p in ipairs(o) do
    local c, y = colonne(p.id), parId[p.id].y
    if c ~= colonnePrecedente then
      if vues[c] then return false end
      vues[c], colonnePrecedente, yPrecedent = true, c, 0
    end
    if y < yPrecedent then return false end
    yPrecedent = y
  end
  return true
end
verifier(ordreValide(plan.ordre), "ordre : colonne par colonne, rangée par rangée dans chaque colonne")

-- Plan hybride (comme ta capture) : Bêtes en premier, Précision ensuite, jamais mélangés.
local hybride = {}
for id, rang in pairs(cible) do hybride[id] = rang end
hybride[idDe("Oeil de faucon")] = 3
hybride[idDe("Attaques mortelles")] = 5
hybride[idDe("Efficacité")] = 5
hybride[idDe("Visée minutieuse")] = 5
local planH = T.importer(encoder(hybride, A.hash), "Hybride")
verifier(planH and #planH.ordre == 49, "plan hybride à 49 points importé")
verifier(ordreValide(planH.ordre), "hybride : colonnes jamais mélangées")
verifier(colonne(planH.ordre[1].id) == 1 and colonne(planH.ordre[32].id) == 2,
  "hybride : les 31 points de Bêtes d'abord, puis Précision")
-- Un plan importé avec l'ancienne règle est recalculé.
planH.algo = nil
planH.ordre = { planH.ordre[49] }
verifier(#T.plan().ordre == 49 and T.plan().algo == 2, "ancien plan recalculé avec la nouvelle règle")
T.importer(encoder(cible, A.hash), "Bêtes 31")
plan = T.plan()
local faits, prochain, horsPlan = T.progression(plan, T.arbreActuel())
verifier(faits == 8 and prochain == 7, "progression : 8 points faits (dont 2 hors ordre), prochain = 7e point (faits " .. faits .. ", prochain " .. tostring(prochain) .. ")")
verifier(#horsPlan == 1, "hors plan : Ressusciter le familier amélioré (" .. table.concat(horsPlan, ", ") .. ")")
print("--- conseils au niveau 19 avec 0 et 2 points libres ---")
for _, c in ipairs(T.conseils(19, 0)) do print("  " .. c) end
for _, c in ipairs(T.conseils(19, 2)) do print("  " .. c) end
print("--- onglet Talents (début) ---")
local texte = T.texte()
local lignes = 0
for ligne in texte:gmatch("[^\n]+") do lignes = lignes + 1; if lignes <= 14 then print("  " .. ligne) end end
verifier(not texte:find("s'ouvrent au niveau 10", 1, true), "niveau 19 : pas de ligne « avant le niveau 10 »")
niveauJoueur = 5
verifier(T.texte():find("^Les talents s'ouvrent au niveau 10, mais"), "niveau 5 : l'onglet commence par « tu peux déjà préparer ton plan »")
niveauJoueur = 19

-- 3. Chaînes refusées -----------------------------------------------------------
verifier(select(2, T.decoder("", ordre)) == ns.L.TAL_ERR_EMPTY, "chaîne vide refusée")
verifier(select(2, T.decoder("pas une chaîne !", ordre)) == ns.L.TAL_ERR_FORMAT, "texte quelconque refusé")
verifier(select(2, T.decoder(A.chaine:sub(1, 20), ordre)) == ns.L.TAL_ERR_TREE, "chaîne tronquée refusée")
local autreHash = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 }
verifier(select(2, T.importer(encoder(cible, autreHash))) == ns.L.TAL_ERR_TREE, "chaîne d'un autre arbre refusée")
local sansHash = T.importer(encoder(cible, {}))
verifier(sansHash ~= nil, "chaîne sans empreinte (certains calculateurs) acceptée")

-- 4. Vérification à la connexion -------------------------------------------------
T.importer(encoder(cible, A.hash), "Bêtes 31")
T.verifierConnexion()
verifier(#nouveautes == 0, "arbre inchangé : aucune nouveauté")
hashJeu[1] = hashJeu[1] + 1 -- mise à jour du mercredi : l'arbre change
parId[idDe("Frénésie")].max = 2
T.verifierConnexion()
verifier(#nouveautes == 1, "arbre modifié : une nouveauté")
print("  " .. (nouveautes[1] or ""):gsub("\n", " | "))
T.verifierConnexion()
verifier(#nouveautes == 1, "pas de répétition à la connexion suivante")


-- 5. Planificateur ----------------------------------------------------------------
hashJeu[1] = hashJeu[1] - 1
parId[idDe("Frénésie")].max = 5
local arbre = T.arbreActuel()
local s = T.structure(arbre)
local nGrille, parCol = 0, {}
for _, p in pairs(s.noeuds) do nGrille = nGrille + 1; parCol[p.colonne] = (parCol[p.colonne] or 0) + 1 end
verifier(s.colonnes == 3, "grille : 3 colonnes (" .. s.colonnes .. ")")
verifier(nGrille == 50, "grille : 50 talents placés, 2 aberrants ignorés (" .. nGrille .. ")")
local function place(nom) local p = s.noeuds[idDe(nom)]; return p.colonne .. "/" .. p.rangee .. "/" .. p.case end
verifier(place("Aspects mortels") == "1/1/2" and place("Courroux bestial") == "1/7/2" and place("Invocation de faucon") == "1/4/4",
  "grille : positions (Aspects mortels " .. place("Aspects mortels") .. ", Courroux bestial " .. place("Courroux bestial") .. ")")
local preInt = s.noeuds[idDe("Intimidation")].prerequis
verifier(#preInt == 1 and preInt[1] == idDe("Rapidité bestiale"), "prérequis : Intimidation demande Rapidité bestiale")
verifier(#s.noeuds[idDe("Rapidité bestiale")].prerequis == 0, "flèche dans les deux sens : pas de prérequis inversé")

local seq = {}
local function ajouter(nom, fois)
  for _ = 1, fois or 1 do
    local ok, raison = T.peutAjouter(seq, idDe(nom), arbre, s)
    if not ok then return false, raison end
    table.insert(seq, idDe(nom))
  end
  return true
end
local ok, raison = ajouter("Feu focalisé")
verifier(not ok, "rangée 2 refusée sans 5 points au-dessus (" .. tostring(raison) .. ")")
ajouter("Aspects mortels", 5)
verifier(ajouter("Feu focalisé", 2), "rangée 2 accordée après 5 points")
ajouter("Entraînement à l'Endurance", 3)
verifier(ajouter("Rapidité bestiale"), "rangée 3 accordée après 10 points")
ok, raison = ajouter("Oeil de faucon", 6)
verifier(not ok, "Œil de faucon : pas plus de 3 rangs (" .. tostring(raison) .. ")")
seq = { seq[1], seq[2], seq[3], seq[4], seq[5], seq[6], seq[7], seq[8], seq[9], seq[10], seq[11] }
ok, raison = ajouter("Oeil de faucon", 4)
local nOeil = 0
for _, id in ipairs(seq) do if id == idDe("Oeil de faucon") then nOeil = nOeil + 1 end end
verifier(nOeil == 3, "Œil de faucon plafonné à 3/3")
verifier(not T.peutAjouter(seq, idDe("Efficacité"), arbre, s), "Précision rangée 2 refusée : les points de Bêtes ne comptent pas")
ajouter("Entraînement à l'Endurance", 2)
ajouter("Fureur libérée", 4)
verifier(ajouter("Intimidation") == false, "Intimidation refusée : rangée 5 = 20 points dans la colonne")
ajouter("Fureur libérée", 1); ajouter("Science des chemins", 2); ajouter("Ferocité", 3)
verifier(ajouter("Intimidation"), "Intimidation accordée : 20 points et Rapidité bestiale")
local apres, refus = T.retirer(seq, idDe("Rapidité bestiale"), arbre, s)
verifier(apres == nil and refus == ns.L.PLAN_ERR_DEPENDS, "retirer Rapidité bestiale refusé : Intimidation en dépend")
apres = T.retirer(seq, idDe("Intimidation"), arbre, s)
verifier(apres and #apres == #seq - 1, "retirer Intimidation accordé")
-- Plafond de 51 points
local plein = {}
for _ = 1, 51 do plein[#plein + 1] = idDe("Aspects mortels") end
verifier(not T.peutAjouter(plein, idDe("Ferocité"), arbre, s), "52e point refusé")
-- Enregistrer : l'ordre choisi est gardé, la chaîne se relit à l'identique
local planM = T.enregistrerManuel(seq, "Mon plan", arbre)
verifier(planM.manuel and #planM.ordre == #seq and planM.ordre[6].id == idDe("Feu focalisé"),
  "plan manuel : ordre des clics conservé (6e point = Feu focalisé)")
local relu = T.decoder(planM.chaine, arbre.ordre)
local identique = true
for id, r in pairs(planM.cible) do if relu.cible[id] ~= r and not (relu.cible[id] == true and r == arbre.noeuds[id].max) then identique = false end end
verifier(identique, "chaîne du plan manuel relue à l'identique")
verifier(T.plan().ordre[6].id == idDe("Feu focalisé"), "plan manuel jamais réordonné automatiquement")

print(echecs == 0 and "TOUT EST BON" or (echecs .. " ÉCHEC(S)"))
