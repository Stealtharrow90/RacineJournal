-- Planificateur de talents : l'arbre du personnage redessiné ; clic gauche = un rang de
-- plus, clic droit = retirer le dernier rang. L'ordre des clics devient l'ordre de leveling.
-- Les règles (paliers, prérequis, 51 points) sont dans Talents.lua.
local _, ns = ...
local L = ns.L
local T = ns.talents

local CASE, ICONE = 46, 36          -- pas de la grille et taille des icônes
local MARGE_COLONNE = 22            -- espace entre deux colonnes
local HAUT, BAS = 64, 92            -- place de l'en-tête et du pied de fenêtre

local fenetre, arbre, structure, sequence = nil, nil, nil, {}
local boutons = {}

local function iconeDuSort(sort)
  if not sort then return "Interface\\Icons\\INV_Misc_QuestionMark" end
  if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(sort) end
  if GetSpellTexture then return GetSpellTexture(sort) end
  return select(3, GetSpellInfo(sort))
end

local function rangsPlan()
  local r, parColonne = {}, {}
  for _, id in ipairs(sequence) do
    r[id] = (r[id] or 0) + 1
    local p = structure.noeuds[id]
    if p then parColonne[p.colonne] = (parColonne[p.colonne] or 0) + 1 end
  end
  return r, parColonne
end

local function erreur(texte)
  if UIErrorsFrame and UIErrorsFrame.AddMessage then
    UIErrorsFrame:AddMessage(texte, 1, 0.2, 0.2)
  else
    print(L.ADDON_NAME .. " — " .. texte)
  end
end

local function positionCase(p)
  local x = 16 + (p.colonne - 1) * (4 * CASE + MARGE_COLONNE) + (p.case - 1) * CASE
  local y = -(HAUT + (p.rangee - 1) * CASE)
  return x, y
end

-- Mise à jour de tout l'affichage ------------------------------------------------

local function rafraichir()
  local rangs, parColonne = rangsPlan()
  for id, b in pairs(boutons) do
    local n, r = arbre.noeuds[id], rangs[id] or 0
    b.rang:SetText(r .. "/" .. n.max)
    local possible = T.peutAjouter(sequence, id, arbre, structure)
    if r >= n.max then
      b.cadre:SetColorTexture(1, 0.82, 0, 1)        -- complet : doré
      b.icone:SetDesaturated(false)
      b.rang:SetTextColor(1, 0.82, 0)
    elseif r > 0 then
      b.cadre:SetColorTexture(0.25, 0.9, 0.25, 1)   -- commencé : vert
      b.icone:SetDesaturated(false)
      b.rang:SetTextColor(0.4, 1, 0.4)
    elseif possible then
      b.cadre:SetColorTexture(0.6, 0.6, 0.6, 1)     -- disponible : gris clair
      b.icone:SetDesaturated(false)
      b.rang:SetTextColor(1, 1, 1)
    else
      b.cadre:SetColorTexture(0.15, 0.15, 0.15, 1)  -- bloqué : sombre, icône en gris
      b.icone:SetDesaturated(true)
      b.rang:SetTextColor(0.5, 0.5, 0.5)
    end
  end
  for c, t in pairs(fenetre.totaux) do t:SetText(string.format(L.PLAN_COLUMN_POINTS, parColonne[c] or 0)) end
  local texte = string.format(L.PLAN_POINTS, #sequence, T.MAX_POINTS)
  if #sequence > 0 then texte = texte .. " · " .. string.format(L.PLAN_LAST_LEVEL, 9 + #sequence) end
  fenetre.compteur:SetText(texte)
end

local function bulle(b)
  local id, n = b.id, arbre.noeuds[b.id]
  GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
  if n.sort and GameTooltip.SetSpellByID then
    GameTooltip:SetSpellByID(n.sort)
  else
    GameTooltip:AddLine(n.nom or ("#" .. id))
  end
  local niveaux = {}
  for k, p in ipairs(sequence) do if p == id then table.insert(niveaux, 9 + k) end end
  GameTooltip:AddLine(" ")
  if #niveaux > 0 then
    GameTooltip:AddLine(string.format(L.PLAN_TIP_LEVELS, table.concat(niveaux, ", ")), 0.4, 0.8, 1)
  end
  local ok, raison = T.peutAjouter(sequence, id, arbre, structure)
  if ok then
    GameTooltip:AddLine(L.PLAN_TIP_ADD, 0.6, 0.6, 0.6)
  elseif #niveaux < n.max then
    GameTooltip:AddLine(raison, 1, 0.3, 0.3, true)
  end
  if #niveaux > 0 then GameTooltip:AddLine(L.PLAN_TIP_REMOVE, 0.6, 0.6, 0.6) end
  GameTooltip:Show()
end

local function clic(b, bouton)
  if bouton == "RightButton" then
    local nouvelle, raison = T.retirer(sequence, b.id, arbre, structure)
    if nouvelle then sequence = nouvelle elseif raison then erreur(raison) end
  else
    local ok, raison = T.peutAjouter(sequence, b.id, arbre, structure)
    if ok then table.insert(sequence, b.id) else erreur(raison) end
  end
  rafraichir()
  if GameTooltip:IsOwned(b) then bulle(b) end
end

-- Construction -----------------------------------------------------------------

local function creerBouton(f, id, p)
  local b = CreateFrame("Button", nil, f)
  b:SetSize(ICONE + 4, ICONE + 4)
  local x, y = positionCase(p)
  b:SetPoint("TOPLEFT", x, y)
  b.id = id
  b.cadre = b:CreateTexture(nil, "BACKGROUND")
  b.cadre:SetAllPoints()
  b.icone = b:CreateTexture(nil, "ARTWORK")
  b.icone:SetPoint("TOPLEFT", 2, -2)
  b.icone:SetPoint("BOTTOMRIGHT", -2, 2)
  b.icone:SetTexture(iconeDuSort(arbre.noeuds[id].sort))
  b.rang = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.rang:SetPoint("BOTTOMRIGHT", 2, -2)
  local police = b.rang:GetFont()
  if police then b.rang:SetFont(police, 11, "OUTLINE") end
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", clic)
  b:SetScript("OnEnter", bulle)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- Trait vertical entre un prérequis et le talent qui en dépend (même case).
local function creerLien(f, haut, bas)
  local ph, pb = structure.noeuds[haut], structure.noeuds[bas]
  if ph.colonne ~= pb.colonne or ph.case ~= pb.case then return end
  local x, yHaut = positionCase(ph)
  local _, yBas = positionCase(pb)
  local t = f:CreateTexture(nil, "BORDER")
  t:SetColorTexture(1, 0.82, 0, 0.5)
  t:SetWidth(3)
  t:SetPoint("TOP", f, "TOPLEFT", x + (ICONE + 4) / 2, yHaut - (ICONE + 4))
  t:SetPoint("BOTTOM", f, "TOPLEFT", x + (ICONE + 4) / 2, yBas)
end

local function creerFenetre()
  local largeur = 32 + structure.colonnes * (4 * CASE) + (structure.colonnes - 1) * MARGE_COLONNE
  local rangees = 0
  for _, p in pairs(structure.noeuds) do if p.rangee > rangees then rangees = p.rangee end end
  local hauteur = HAUT + rangees * CASE + BAS

  local f = ns.creerCadre("RacineJournalPlanificateur") -- au style choisi
  f:SetSize(largeur, hauteur)
  f:SetPoint("CENTER", 0, 40)
  f:SetFrameStrata("FULLSCREEN")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if UISpecialFrames then table.insert(UISpecialFrames, "RacineJournalPlanificateur") end
  f.titre:SetText(L.PLAN_TITLE_WINDOW)

  local aide = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  aide:SetPoint("TOPLEFT", 16, ns.theme().bordEpais and -36 or -30) -- sous le titre, même avec la bordure épaisse
  aide:SetText(L.PLAN_HELP)
  ns.teinterTexte(aide)

  -- Fond léger et total de points pour chaque colonne.
  f.totaux = {}
  for c = 1, structure.colonnes do
    local x = 16 + (c - 1) * (4 * CASE + MARGE_COLONNE)
    local fond = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    fond:SetColorTexture(1, 1, 1, 0.04)
    fond:SetPoint("TOPLEFT", x - 4, -(HAUT - 6))
    fond:SetSize(4 * CASE + 4, rangees * CASE + 4)
    local total = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    local ctt = ns.theme().titre -- doré en Classique, brun rouge sur le parchemin
    total:SetTextColor(ctt[1], ctt[2], ctt[3])
    total:SetPoint("TOP", f, "TOPLEFT", x + 2 * CASE - 4, -(HAUT + rangees * CASE + 4))
    f.totaux[c] = total
  end

  for id, p in pairs(structure.noeuds) do boutons[id] = creerBouton(f, id, p) end
  for id, p in pairs(structure.noeuds) do
    for _, haut in ipairs(p.prerequis) do creerLien(f, haut, id) end
  end

  -- Pied : compteur, nom, boutons.
  f.compteur = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  ns.teinterTexte(f.compteur)
  f.compteur:SetPoint("BOTTOMLEFT", 18, 44)

  f.nom = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  f.nom:SetSize(180, 22)
  f.nom:SetPoint("BOTTOMRIGHT", -16, 42)
  f.nom:SetAutoFocus(false)
  f.nom:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local etiquette = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  etiquette:SetPoint("RIGHT", f.nom, "LEFT", -10, 0)
  etiquette:SetText(L.TAL_NAME_LABEL)
  local ct = ns.theme().titre
  etiquette:SetTextColor(ct[1], ct[2], ct[3])

  local function bouton(texte, ancre, x, action)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(150, 24)
    b:SetPoint(ancre, x, 12)
    b:SetText(texte)
    b:SetScript("OnClick", action)
    return b
  end
  bouton(L.PLAN_CLEAR, "BOTTOMLEFT", 14, function()
    sequence = {}
    rafraichir()
  end)
  bouton(L.PLAN_FROM_CURRENT, "BOTTOMLEFT", 170, function()
    local actuels = {}
    for id, n in pairs(arbre.noeuds) do if n.rang > 0 and structure.noeuds[id] then actuels[id] = n.rang end end
    local ordre = T.ordre(actuels, arbre.noeuds) or {}
    sequence = {}
    for _, p in ipairs(ordre) do table.insert(sequence, p.id) end
    rafraichir()
  end)
  bouton(L.PLAN_SAVE, "BOTTOMRIGHT", -14, function()
    if #sequence == 0 then erreur(L.TAL_ERR_EMPTY) return end
    local plan = T.enregistrerManuel(sequence, f.nom:GetText(), arbre)
    f:Hide()
    print(string.format(L.PLAN_SAVED, plan.nom, #plan.ordre))
    ns.afficherAccueil("talents")
  end)
  f:Hide()
  return f
end

-- Ouvre le planificateur, prérempli avec le plan actuel s'il respecte les règles.
function T.ouvrirPlanificateur()
  arbre = T.arbreActuel()
  if not arbre then print(T.messageSansArbre()) return end
  structure = T.structure(arbre)
  -- Les boutons sont faits pour un ensemble de nœuds : s'il a changé depuis la dernière
  -- ouverture (arbre lu incomplet, mise à jour du jeu), on refait la fenêtre.
  local ids = {}
  for id in pairs(structure.noeuds) do table.insert(ids, id) end
  table.sort(ids)
  local signature = table.concat(ids, ",")
  if fenetre and fenetre.signature ~= signature then
    fenetre:Hide()
    fenetre, boutons = nil, {}
  end
  if not fenetre then
    fenetre = creerFenetre()
    fenetre.signature = signature
  end
  sequence = {}
  local plan = T.plan()
  if plan then
    local depart = {}
    for _, p in ipairs(plan.ordre) do table.insert(depart, p.id) end
    if T.sequenceValide(depart, arbre, structure) then sequence = depart end
    fenetre.nom:SetText(plan.nom or "")
  else
    fenetre.nom:SetText("")
  end
  rafraichir()
  fenetre:Show()
end
