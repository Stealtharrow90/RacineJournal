-- Plans de talents : le joueur importe une chaîne de talents (format de Blizzard, celle
-- qu'exportent le jeu et les calculateurs), l'addon en déduit un ordre de leveling,
-- suit la progression et vérifie à chaque connexion que l'arbre n'a pas changé.
--
-- Format de la chaîne (Blizzard_ClassTalentImportExport) : base64, bits lus du faible au fort.
--   version (8 bits), spécialisation (16), empreinte de l'arbre (16 × 8),
--   puis pour chaque nœud, dans l'ordre de C_Traits.GetTreeNodes :
--   choisi (1) ; si choisi : acheté (1, version ≥ 2) ; si acheté : rang partiel (1)
--   [+ rang (6)], nœud à choix (1) [+ indice du choix (2)].
local _, ns = ...
local L = ns.L

local T = {}
ns.talents = T

local PREMIER_NIVEAU = 10 -- premier point de talent

-- Décodage ---------------------------------------------------------------------

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local VALEUR = {}
for i = 1, 64 do VALEUR[B64:sub(i, i)] = i - 1 end

-- Lecteur de bits (sans bibliothèque bit : simples divisions, marche partout).
local function lecteur(chaine)
  local bits = {}
  for i = 1, #chaine do
    local v = VALEUR[chaine:sub(i, i)]
    if not v then return nil end
    for _ = 1, 6 do
      bits[#bits + 1] = v % 2
      v = math.floor(v / 2)
    end
  end
  local pos = 1
  local l = {}
  function l.lire(n)
    local r, p = 0, 1
    for _ = 1, n do
      r = r + (bits[pos] or 0) * p
      p, pos = p * 2, pos + 1
    end
    return r
  end
  function l.reste() return #bits - pos + 1 end
  return l
end

-- Décode une chaîne pour un arbre dont on connaît l'ordre des nœuds.
-- Renvoie { version, spec, hash = {16 octets}, cible = { [nœud] = rang } } ou nil, erreur.
function T.decoder(chaine, ordre)
  chaine = tostring(chaine or ""):gsub("%s", "")
  if chaine == "" then return nil, L.TAL_ERR_EMPTY end
  local l = lecteur(chaine)
  if not l then return nil, L.TAL_ERR_FORMAT end
  local r = { version = l.lire(8), spec = l.lire(16), hash = {}, cible = {} }
  if r.version < 1 or r.version > 2 then return nil, L.TAL_ERR_FORMAT end
  for i = 1, 16 do r.hash[i] = l.lire(8) end
  for _, noeud in ipairs(ordre) do
    if l.lire(1) == 1 then
      local achete = r.version < 2 or l.lire(1) == 1
      if achete then
        local rang
        if l.lire(1) == 1 then rang = l.lire(6) end
        if l.lire(1) == 1 then l.lire(2) end -- nœud à choix : WoW Forever n'en a pas
        r.cible[noeud] = rang or true -- true = rang maximum du nœud
      end
    end
  end
  -- Une chaîne faite pour un autre arbre ne tombe pas juste : bits manquants ou en trop.
  if l.reste() < 0 or l.reste() >= 6 then return nil, L.TAL_ERR_TREE end
  return r
end

-- Lecture de l'arbre du personnage ---------------------------------------------

local function nomNoeud(config, infos)
  local entree = infos.activeEntry and infos.activeEntry.entryID or (infos.entryIDs and infos.entryIDs[1])
  local ie = entree and C_Traits.GetEntryInfo(config, entree)
  local def = ie and ie.definitionID and C_Traits.GetDefinitionInfo(ie.definitionID)
  if not def then return nil end
  if def.overrideName and def.overrideName ~= "" then return def.overrideName, def.spellID end
  if def.spellID then
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(def.spellID), def.spellID end
    if GetSpellInfo then return (GetSpellInfo(def.spellID)), def.spellID end
  end
end

-- { config, id, hash, ordre = {nœuds},
--   noeuds = { [id] = { x, y, max, rang, nom, sort, liens = {nœuds liés} } } } ou nil.
function T.arbreActuel()
  if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits) then return nil end
  local config = C_ClassTalents.GetActiveConfigID()
  local infos = config and C_Traits.GetConfigInfo(config)
  local id = infos and infos.treeIDs and infos.treeIDs[1]
  if not id then return nil end
  local a = { config = config, id = id, ordre = {}, noeuds = {} }
  if C_Traits.GetTreeHash then
    local h = C_Traits.GetTreeHash(id)
    if type(h) == "table" then a.hash = h end
  end
  for _, noeud in ipairs(C_Traits.GetTreeNodes(id) or {}) do
    local n = C_Traits.GetNodeInfo(config, noeud)
    if n then
      table.insert(a.ordre, noeud)
      local nom, sort = nomNoeud(config, n)
      local liens = {}
      for _, l in ipairs(n.visibleEdges or {}) do table.insert(liens, l.targetNode) end
      a.noeuds[noeud] = { x = n.posX or 0, y = n.posY or 0, max = n.maxRanks or 0,
        rang = n.ranksPurchased or n.activeRank or 0, nom = nom, sort = sort, liens = liens }
    end
  end
  return a
end

local function memeEmpreinte(h1, h2)
  if type(h1) ~= "table" or type(h2) ~= "table" then return true end -- inconnue : on ne peut pas comparer
  local vide = true
  for i = 1, 16 do if (h1[i] or 0) ~= 0 then vide = false end end
  if vide then return true end -- chaîne sans empreinte (certains calculateurs)
  for i = 1, 16 do if (h1[i] or 0) ~= (h2[i] or 0) then return false end end
  return true
end

-- Ordre de leveling ------------------------------------------------------------
-- Colonne par colonne (comme en Classic : on monte d'abord sa colonne principale),
-- en commençant par celle qui a le plus de points dans le plan ; dans une colonne,
-- rangée par rangée puis de gauche à droite ; un talent commencé est terminé avant
-- le suivant. Toujours valide : les paliers d'une colonne ne dépendent que des points
-- placés dans ses rangées du dessus. Ce n'est pas forcément l'ordre du site.

-- Paliers vérifiés en jeu (bulles d'aide, 2026-11-28) : la rangée n d'une colonne demande
-- 5 × (n − 1) points dépensés dans cette colonne (0, 5, 10, 15, 20, 25, 30).
-- Ne pas utiliser spentAmountRequired de C_Traits.GetConditionInfo : décalé de 10 pour
-- Maîtrise des bêtes (0, 0, 5, 10…), juste pour Précision. À reprendre pour le planificateur.
local ALGO_ORDRE = 2 -- à monter quand la règle change : les plans existants sont recalculés
local ECART_COLONNE = 1500 -- écart horizontal qui sépare deux colonnes de l'arbre

-- Numéro de colonne de chaque nœud, d'après les positions horizontales.
local function colonnes(noeuds)
  local xs, vus = {}, {}
  for _, n in pairs(noeuds) do
    if not vus[n.x] then vus[n.x] = true; table.insert(xs, n.x) end
  end
  table.sort(xs)
  local colonneDeX, numero = {}, 1
  for i, x in ipairs(xs) do
    if i > 1 and x - xs[i - 1] > ECART_COLONNE then numero = numero + 1 end
    colonneDeX[x] = numero
  end
  return colonneDeX
end

function T.ordre(cible, noeuds)
  local colonneDeX = colonnes(noeuds)
  local liste, pointsColonne = {}, {}
  for id, rang in pairs(cible) do
    local n = noeuds[id]
    if not n then return nil, L.TAL_ERR_TREE end
    if rang == true then rang = n.max end
    if rang > 0 then
      local c = colonneDeX[n.x]
      pointsColonne[c] = (pointsColonne[c] or 0) + rang
      table.insert(liste, { id = id, rang = rang, x = n.x, y = n.y, c = c })
    end
  end
  table.sort(liste, function(a, b)
    if a.c ~= b.c then
      local pa, pb = pointsColonne[a.c], pointsColonne[b.c]
      if pa ~= pb then return pa > pb end
      return a.c < b.c
    end
    if a.y ~= b.y then return a.y < b.y end
    if a.x ~= b.x then return a.x < b.x end
    return a.id < b.id
  end)
  local ordre = {}
  for _, e in ipairs(liste) do
    for r = 1, e.rang do table.insert(ordre, { id = e.id, rang = r }) end
  end
  return ordre
end

-- Plan du personnage -----------------------------------------------------------

-- Plan du personnage ; recalcule l'ordre d'un plan importé avec une ancienne règle.
function T.plan()
  local plan = ns.db and ns.db.planTalents
  -- Un plan fait dans le planificateur garde l'ordre choisi par le joueur.
  if plan and not plan.manuel and plan.algo ~= ALGO_ORDRE then
    local arbre = T.arbreActuel()
    local ordre = arbre and T.ordre(plan.cible, arbre.noeuds)
    if ordre then plan.ordre, plan.algo = ordre, ALGO_ORDRE end
  end
  return plan
end

-- Message quand l'arbre est illisible : avant le niveau 10, le jeu n'a souvent pas
-- encore d'arbre actif ; ce n'est pas que le système manque.
function T.messageSansArbre()
  if C_ClassTalents and (UnitLevel("player") or 0) < PREMIER_NIVEAU then return L.TAL_LOW_LEVEL end
  return L.TAL_NO_API
end

function T.importer(chaine, nom)
  local arbre = T.arbreActuel()
  if not arbre then return nil, T.messageSansArbre() end
  local r, erreur = T.decoder(chaine, arbre.ordre)
  if not r then return nil, erreur end
  if not memeEmpreinte(r.hash, arbre.hash) then return nil, L.TAL_ERR_TREE end
  local cible = {}
  for id, rang in pairs(r.cible) do cible[id] = (rang == true) and arbre.noeuds[id].max or rang end
  local ordre, erreurOrdre = T.ordre(cible, arbre.noeuds)
  if not ordre then return nil, erreurOrdre end
  if #ordre == 0 then return nil, L.TAL_ERR_EMPTY end
  nom = tostring(nom or ""):match("^%s*(.-)%s*$")
  local hash -- copie : l'empreinte de l'import ne doit pas suivre l'arbre du jeu
  if arbre.hash then
    hash = {}
    for i = 1, 16 do hash[i] = arbre.hash[i] end
  end
  ns.db.planTalents = {
    nom = (nom ~= "" and nom) or string.format(L.TAL_DEFAULT_NAME, ns.dateAffichee(date("%Y-%m-%d"))),
    chaine = (tostring(chaine):gsub("%s", "")), hash = hash, cible = cible, ordre = ordre,
    quand = date("%Y-%m-%d %H:%M"), algo = ALGO_ORDRE,
  }
  return ns.db.planTalents
end

function T.supprimer() ns.db.planTalents = nil end

function T.exporter()
  local arbre = T.arbreActuel()
  if not arbre or not C_Traits.GenerateImportString then return nil end
  return C_Traits.GenerateImportString(arbre.config)
end

-- Progression : points faits (dans l'ordre), indice du prochain, points hors plan.
function T.progression(plan, arbre)
  local faits, prochain = 0, nil
  for k, p in ipairs(plan.ordre) do
    local n = arbre.noeuds[p.id]
    if n and n.rang >= p.rang then
      faits = faits + 1
    elseif not prochain then
      prochain = k
    end
  end
  local horsPlan = {}
  for _, id in ipairs(arbre.ordre) do
    local n = arbre.noeuds[id]
    if n.rang > (plan.cible[id] or 0) then table.insert(horsPlan, (n.nom or ("#" .. id)) .. " " .. n.rang .. "/" .. n.max) end
  end
  return faits, prochain, horsPlan
end

-- Problèmes : arbre modifié depuis l'import, talents disparus ou raccourcis.
-- 2e valeur : les mêmes problèmes en codes, indépendants de la langue (pour ne pas
-- prévenir de nouveau quand le joueur change la langue du jeu).
function T.verifier(plan, arbre)
  local problemes, codes = {}, {}
  if not memeEmpreinte(plan.hash, arbre.hash) then
    table.insert(problemes, L.TAL_CHANGED); table.insert(codes, "arbre")
  end
  local ids = {}
  for id in pairs(plan.cible) do table.insert(ids, id) end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local rang, n = plan.cible[id], arbre.noeuds[id]
    if not n then
      table.insert(problemes, string.format(L.TAL_MISSING, "#" .. id)); table.insert(codes, "absent" .. id)
    elseif n.max < rang then
      table.insert(problemes, string.format(L.TAL_SHORTER, n.nom or ("#" .. id), n.max, rang))
      table.insert(codes, "court" .. id .. ":" .. n.max)
    end
  end
  return problemes, codes
end

local function libellePoint(arbre, p)
  local n = arbre.noeuds[p.id]
  return string.format("%s %d/%d", (n and n.nom) or ("#" .. p.id), p.rang, (n and n.max) or p.rang)
end

-- Lignes pour l'accueil et les nouveautés : points à placer maintenant, puis le suivant.
function T.conseils(niveau, pointsLibres)
  local plan = T.plan()
  if not plan then return nil end
  local arbre = T.arbreActuel()
  if not arbre then return nil end
  local _, prochain = T.progression(plan, arbre)
  local c = {}
  if not prochain then
    table.insert(c, L.TAL_DONE)
    return c
  end
  local aPlacer = {}
  for k = prochain, math.min(#plan.ordre, prochain + (pointsLibres or 0) - 1) do
    table.insert(aPlacer, libellePoint(arbre, plan.ordre[k]))
  end
  if #aPlacer > 0 then table.insert(c, string.format(L.PLAN_PLACE, table.concat(aPlacer, ", "))) end
  local suivant = prochain + (pointsLibres or 0)
  if plan.ordre[suivant] then
    table.insert(c, string.format(L.PLAN_NEXT, math.max(niveau + 1, PREMIER_NIVEAU + suivant - 1),
      libellePoint(arbre, plan.ordre[suivant])))
  end
  return c
end

-- À la connexion : prévenir une fois si l'arbre a changé depuis l'import.
function T.verifierConnexion()
  local plan = T.plan()
  if not plan then return end
  local arbre = T.arbreActuel()
  if not arbre then return end
  local problemes, codes = T.verifier(plan, arbre)
  local signature = table.concat(codes, "|")
  -- Ancienne mémoire (texte traduit) : convertie sans prévenir de nouveau.
  if plan.signale and not plan.signale:find("^[%w:|]*$") and #problemes > 0 then plan.signale = signature end
  if #problemes > 0 and plan.signale ~= signature then
    plan.signale = signature
    ns.notifs.ajouter(L.TAL_REVIEW .. "\n" .. table.concat(problemes, "\n"), ns.notifs.ICONES.niveau, "talents")
  elseif #problemes == 0 then
    plan.signale = nil
  end
end

-- Onglet Talents ---------------------------------------------------------------

local COCHE = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14:0:0|t"
local FLECHE = "|TInterface\\ChatFrame\\ChatFrameExpandArrow:14:14:0:0|t"

function T.texte()
  local arbre = T.arbreActuel()
  if not arbre then return T.messageSansArbre() end
  local plan = T.plan()
  -- Avant le niveau 10, la fenêtre de talents du jeu est fermée, mais l'arbre est
  -- déjà lisible : on peut préparer son plan. On le dit, sinon le joueur croit à un bug.
  local avant = (UnitLevel("player") or 0) < PREMIER_NIVEAU and (L.TAL_BEFORE_10 .. "\n\n") or ""
  if not plan then return avant .. L.TAL_NONE end

  local l = {}
  local faits, prochain, horsPlan = T.progression(plan, arbre)
  table.insert(l, "|cff80c0ff" .. plan.nom .. "|r |cff999999(" .. string.format(L.TAL_IMPORTED,
    ns.dateAffichee(plan.quand)) .. ")|r")
  table.insert(l, string.format(L.TAL_PROGRESS, faits, #plan.ordre))
  for _, probleme in ipairs(T.verifier(plan, arbre)) do table.insert(l, "|cffff4040" .. probleme .. "|r") end
  if #horsPlan > 0 then
    table.insert(l, "|cffff8040" .. string.format(L.TAL_OFF_PLAN, table.concat(horsPlan, ", ")) .. "|r")
  end
  table.insert(l, " ")
  for k, p in ipairs(plan.ordre) do
    local niveau = PREMIER_NIVEAU + k - 1
    local texte = string.format(L.TAL_LINE, niveau, libellePoint(arbre, p))
    if k == prochain then
      table.insert(l, FLECHE .. " |cffffd100" .. texte .. "|r")
    elseif (arbre.noeuds[p.id] and arbre.noeuds[p.id].rang or 0) >= p.rang then
      table.insert(l, COCHE .. " |cff999999" .. texte .. "|r")
    else
      table.insert(l, "      " .. texte)
    end
  end
  table.insert(l, " ")
  table.insert(l, "|cff999999" .. L.TAL_ORDER_NOTE .. "|r")
  table.insert(l, " ") -- marge : la dernière ligne ne touche pas le bord orné du cadre
  return avant .. table.concat(l, "\n")
end

-- Fenêtre d'import / d'export --------------------------------------------------

local dialogue

local function creerDialogue()
  local f = ns.creerCadre("RacineJournalDialogueTalents") -- au style choisi
  f:SetSize(440, 200)
  f:SetPoint("CENTER", 0, 80)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if UISpecialFrames then table.insert(UISpecialFrames, "RacineJournalDialogueTalents") end
  f.aide = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.teinterTexte(f.aide)
  f.aide:SetPoint("TOPLEFT", 16, -32)
  f.aide:SetWidth(408)
  f.aide:SetJustifyH("LEFT")

  local function champ(y)
    local e = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    e:SetSize(400, 24)
    e:SetPoint("TOPLEFT", 22, y)
    e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", function() f:Hide() end)
    return e
  end
  f.etiquetteNom = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.etiquetteNom:SetPoint("TOPLEFT", 18, -76)
  f.etiquetteNom:SetText(L.TAL_NAME_LABEL)
  f.nom = champ(-90)
  f.etiquetteChaine = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.etiquetteChaine:SetPoint("TOPLEFT", 18, -118)
  f.etiquetteChaine:SetText(L.TAL_STRING_LABEL)
  f.saisie = champ(-132)

  f.message = f:CreateFontString(nil, "OVERLAY", "GameFontRedSmall")
  f.message:SetPoint("BOTTOMLEFT", 18, 16)
  f.message:SetWidth(300)
  f.message:SetJustifyH("LEFT")

  f.bouton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  f.bouton:SetSize(110, 24)
  f.bouton:SetPoint("BOTTOMRIGHT", -14, 12)
  f.bouton:SetScript("OnClick", function()
    if f.mode ~= "import" then f:Hide() return end
    local plan, erreur = T.importer(f.saisie:GetText(), f.nom:GetText())
    if not plan then
      f.message:SetText(erreur)
      return
    end
    f:Hide()
    print(string.format(L.TAL_IMPORT_OK, plan.nom, #plan.ordre))
    ns.afficherAccueil("talents")
  end)
  f.saisie:SetScript("OnEnterPressed", function() f.bouton:Click() end)
  f:Hide()
  return f
end

local function ouvrirDialogue(mode)
  dialogue = dialogue or creerDialogue()
  dialogue.mode = mode
  dialogue.message:SetText("")
  if mode == "import" then
    dialogue.titre:SetText(L.TAL_IMPORT_TITLE)
    dialogue.aide:SetText(L.TAL_IMPORT_HELP)
    dialogue.etiquetteNom:Show()
    dialogue.nom:Show()
    dialogue.nom:SetText("")
    dialogue.saisie:SetText("")
    dialogue.bouton:SetText(L.TAL_IMPORT)
    dialogue:Show()
    dialogue.saisie:SetFocus()
  else
    local chaine = T.exporter()
    dialogue.titre:SetText(L.TAL_EXPORT_TITLE)
    dialogue.aide:SetText(L.TAL_EXPORT_HELP)
    dialogue.etiquetteNom:Hide()
    dialogue.nom:Hide()
    dialogue.saisie:SetText(chaine or "")
    dialogue.bouton:SetText(L.CLOSE)
    dialogue:Show()
    dialogue.saisie:SetFocus()
    dialogue.saisie:HighlightText()
  end
end

function T.ouvrirImport() ouvrirDialogue("import") end
function T.ouvrirExport() ouvrirDialogue("export") end

function T.demanderSuppression()
  if not T.plan() then return end
  if StaticPopupDialogs and StaticPopup_Show then
    StaticPopupDialogs.RACINEJOURNAL_SUPPRIMER_PLAN = StaticPopupDialogs.RACINEJOURNAL_SUPPRIMER_PLAN or {
      text = L.TAL_DELETE_CONFIRM, button1 = YES or "Oui", button2 = NO or "Non",
      OnAccept = function() T.supprimer(); if ns.rafraichir then ns.rafraichir() end end,
      timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopup_Show("RACINEJOURNAL_SUPPRIMER_PLAN")
  else
    T.supprimer()
    if ns.rafraichir then ns.rafraichir() end
  end
end

-- Planificateur : structure de l'arbre et règles ----------------------------------
-- Grille : colonnes (Maîtrise des bêtes, Précision, Survie…), rangées, cases dans la
-- colonne. Règles vérifiées en jeu : la rangée n demande 5 × (n − 1) points placés dans
-- sa colonne ; un talent relié par une flèche demande le talent du dessus au rang maximum ;
-- 51 points au plus (niveaux 10 à 60).

T.MAX_POINTS = 51
local MAX_RANGEES, MAX_CASES = 9, 4

-- Pas le plus fréquent entre deux valeurs voisines (600 dans WoW Forever).
local function pas(valeurs)
  table.sort(valeurs)
  local compte, meilleur, nMeilleur = {}, nil, 0
  for i = 2, #valeurs do
    local d = valeurs[i] - valeurs[i - 1]
    if d > 0 then
      compte[d] = (compte[d] or 0) + 1
      if compte[d] > nMeilleur then meilleur, nMeilleur = d, compte[d] end
    end
  end
  return meilleur or 1
end

-- Renvoie { colonnes = n, noeuds = { [id] = { colonne, rangee, case, prerequis = {ids} } } }.
-- Les nœuds hors de la grille (positions aberrantes, doublons) sont ignorés.
function T.structure(arbre)
  local colonneDeX = colonnes(arbre.noeuds)
  local parColonne, ys, distinctsY = {}, {}, {}
  for id, n in pairs(arbre.noeuds) do
    local c = colonneDeX[n.x]
    parColonne[c] = parColonne[c] or {}
    table.insert(parColonne[c], id)
    if not distinctsY[n.y] then distinctsY[n.y] = true; table.insert(ys, n.y) end
  end
  local pasY = pas(ys)
  local yMin = math.huge
  for _, y in ipairs(ys) do if y < yMin then yMin = y end end

  local s = { colonnes = 0, noeuds = {} }
  local numeros, gardees = {}, {}
  for c in pairs(parColonne) do
    if #parColonne[c] >= 3 then table.insert(gardees, c) end -- une « colonne » de 1 nœud = doublon
  end
  table.sort(gardees)
  for i, c in ipairs(gardees) do numeros[c] = i end
  s.colonnes = #gardees

  for c, ids in pairs(parColonne) do
    if numeros[c] then
      local xs, vus = {}, {}
      for _, id in ipairs(ids) do
        local x = arbre.noeuds[id].x
        if not vus[x] then vus[x] = true; table.insert(xs, x) end
      end
      local pasX = pas(xs)
      local xMin = math.huge
      for _, x in ipairs(xs) do if x < xMin then xMin = x end end
      for _, id in ipairs(ids) do
        local n = arbre.noeuds[id]
        local rangee = math.floor((n.y - yMin) / pasY + 0.5) + 1
        local case = math.floor((n.x - xMin) / pasX + 0.5) + 1
        if rangee >= 1 and rangee <= MAX_RANGEES and case >= 1 and case <= MAX_CASES then
          s.noeuds[id] = { colonne = numeros[c], rangee = rangee, case = case, prerequis = {} }
        end
      end
    end
  end
  -- Flèches : le jeu les donne parfois dans les deux sens ; le nœud du dessus est le prérequis.
  for id, n in pairs(arbre.noeuds) do
    for _, cible in ipairs(n.liens or {}) do
      local a, b = s.noeuds[id], s.noeuds[cible]
      if a and b and a.rangee ~= b.rangee then
        local haut, bas = id, cible
        if a.rangee > b.rangee then haut, bas = cible, id end
        local deja = false
        for _, p in ipairs(s.noeuds[bas].prerequis) do if p == haut then deja = true end end
        if not deja then table.insert(s.noeuds[bas].prerequis, haut) end
      end
    end
  end
  return s
end

-- Peut-on placer un point de plus dans ce nœud, après la séquence donnée ?
-- Renvoie true, ou false et la raison.
function T.peutAjouter(sequence, id, arbre, s)
  local n, place = arbre.noeuds[id], s.noeuds[id]
  if not n or not place then return false, L.PLAN_ERR_UNKNOWN end
  local rangs, total = {}, 0
  for _, p in ipairs(sequence) do
    rangs[p] = (rangs[p] or 0) + 1
    total = total + 1
  end
  if total >= T.MAX_POINTS then return false, string.format(L.PLAN_ERR_MAX, T.MAX_POINTS) end
  if (rangs[id] or 0) >= n.max then return false, L.PLAN_ERR_FULL end
  local auDessus = 0
  for autre, r in pairs(rangs) do
    local pa = s.noeuds[autre]
    if pa and pa.colonne == place.colonne and pa.rangee < place.rangee then auDessus = auDessus + r end
  end
  local requis = 5 * (place.rangee - 1)
  if auDessus < requis then return false, string.format(L.PLAN_ERR_GATE, requis - auDessus) end
  for _, p in ipairs(place.prerequis) do
    local np = arbre.noeuds[p]
    if (rangs[p] or 0) < np.max then
      return false, string.format(L.PLAN_ERR_PREREQ, (np.nom or ("#" .. p)) .. " " .. np.max .. "/" .. np.max)
    end
  end
  return true
end

-- Une séquence est valide si chaque point l'était au moment où il a été placé.
function T.sequenceValide(sequence, arbre, s)
  local partielle = {}
  for _, id in ipairs(sequence) do
    local ok, raison = T.peutAjouter(partielle, id, arbre, s)
    if not ok then return false, raison end
    table.insert(partielle, id)
  end
  return true
end

-- Retire le dernier point placé dans ce nœud ; refuse si le plan devient impossible.
-- Renvoie la nouvelle séquence, ou nil et la raison.
function T.retirer(sequence, id, arbre, s)
  local dernier
  for i = #sequence, 1, -1 do
    if sequence[i] == id then dernier = i; break end
  end
  if not dernier then return nil end
  local nouvelle = {}
  for i, p in ipairs(sequence) do if i ~= dernier then table.insert(nouvelle, p) end end
  if not T.sequenceValide(nouvelle, arbre, s) then return nil, L.PLAN_ERR_DEPENDS end
  return nouvelle
end

-- Encodeur (inverse de T.decoder) : la chaîne d'un plan, à partager ou à comparer.
function T.encoder(cible, arbre)
  local bits = {}
  local function ecrire(v, nb) for _ = 1, nb do bits[#bits + 1] = v % 2; v = math.floor(v / 2) end end
  ecrire(2, 8)
  ecrire(0, 16) -- spécialisation inconnue de l'addon : 0
  for i = 1, 16 do ecrire(arbre.hash and arbre.hash[i] or 0, 8) end
  for _, id in ipairs(arbre.ordre) do
    local r, n = cible[id], arbre.noeuds[id]
    if r and r > 0 then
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

-- Enregistre une séquence du planificateur comme plan du personnage.
function T.enregistrerManuel(sequence, nom, arbre)
  local cible, ordre = {}, {}
  for _, id in ipairs(sequence) do
    cible[id] = (cible[id] or 0) + 1
    table.insert(ordre, { id = id, rang = cible[id] })
  end
  local hash
  if arbre.hash then
    hash = {}
    for i = 1, 16 do hash[i] = arbre.hash[i] end
  end
  nom = tostring(nom or ""):match("^%s*(.-)%s*$")
  ns.db.planTalents = {
    nom = (nom ~= "" and nom) or string.format(L.TAL_DEFAULT_NAME, ns.dateAffichee(date("%Y-%m-%d"))),
    chaine = T.encoder(cible, arbre), hash = hash, cible = cible, ordre = ordre,
    quand = date("%Y-%m-%d %H:%M"), manuel = true,
  }
  return ns.db.planTalents
end
