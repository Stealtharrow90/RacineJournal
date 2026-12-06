-- Or : historique du portefeuille de chaque personnage et du compte entier, en courbes.
-- Données dans RacineJournalCompte (commun au compte) :
--   persos[« Nom-Royaume »] = { nom, classe, points = { { temps, cuivre }, … } }
-- Un point à la connexion, puis à chaque changement, au plus un tous les 15 min (le
-- dernier est mis à jour). Au-delà de 14 jours, un seul point par jour (le dernier).
local _, ns = ...
local L = ns.L

local A = {}
ns.argent = A

local INTERVALLE = 15 * 60
local DETAIL_JOURS = 14
local compte -- RacineJournalCompte

-- Données ------------------------------------------------------------------------

local function cleDuPerso()
  local royaume = GetRealmName and GetRealmName() or ""
  return (UnitName("player") or "?") .. "-" .. royaume
end

local function jour(t) return date("%Y-%m-%d", t) end

-- Garde un point par jour pour ce qui est plus vieux que DETAIL_JOURS.
function A.compacter(points, maintenant)
  local limite = maintenant - DETAIL_JOURS * 86400
  local gardes = {}
  for i, p in ipairs(points) do
    local suivant = points[i + 1]
    -- Ancien point : on ne le garde que s'il est le dernier de sa journée.
    if p[1] >= limite or not suivant or jour(suivant[1]) ~= jour(p[1]) then
      table.insert(gardes, p)
    end
  end
  return gardes
end

-- Reprise de l'historique depuis le journal : or au début de chaque session (S),
-- et à la fin (F = or du début + gain de la session).
function A.depuisJournal(log)
  local points, debut = {}, nil
  for _, ligne in ipairs(log or {}) do
    local a, mo, j, h, mi, code, texte = tostring(ligne):match("^(%d+)-(%d+)-(%d+) (%d+):(%d+) (%u) (.*)$")
    if code == "S" or code == "F" then
      local t = time({ year = tonumber(a), month = tonumber(mo), day = tonumber(j),
                       hour = tonumber(h), min = tonumber(mi) })
      local montant = ns.lireOr(texte)
      if code == "S" and montant then
        debut = montant
        table.insert(points, { t, montant })
      elseif code == "F" and montant and debut then
        table.insert(points, { t, debut + montant })
        debut = nil
      end
    end
  end
  return points
end

function A.charger()
  if type(RacineJournalCompte) ~= "table" then RacineJournalCompte = { v = 1, persos = {} } end
  compte = RacineJournalCompte
  compte.persos = compte.persos or {}
  local cle = cleDuPerso()
  local p = compte.persos[cle]
  if not p then
    p = { points = A.depuisJournal(ns.db and ns.db.log) }
    compte.persos[cle] = p
  end
  p.nom = UnitName("player")
  if UnitClass then p.classe = select(2, UnitClass("player")) end
  p.points = A.compacter(p.points, time())
  A.perso = p
end

-- Note l'or actuel. force = nouveau point même si le précédent est récent (connexion).
function A.noter(cuivre, force)
  local p = A.perso
  if not p or not cuivre then return end
  local pts = p.points
  local dernier = pts[#pts]
  local maintenant = time()
  if dernier and dernier[2] == cuivre and not force then return end
  if dernier and not force and maintenant - dernier[1] < INTERVALLE and not dernier.connexion then
    dernier[1], dernier[2] = maintenant, cuivre -- même quart d'heure : on met à jour
  else
    table.insert(pts, { maintenant, cuivre, connexion = force or nil })
  end
end

-- Séries ---------------------------------------------------------------------------

-- Valeur d'une liste de points (triée par date) à l'instant t : dernier point connu,
-- ou nil. Recherche par dichotomie : appelée à chaque image pendant le survol.
local function valeurA(points, t)
  local bas, haut, v = 1, #points, nil
  while bas <= haut do
    local milieu = math.floor((bas + haut) / 2)
    if points[milieu][1] <= t then
      v, bas = points[milieu][2], milieu + 1
    else
      haut = milieu - 1
    end
  end
  return v
end

-- Points d'un personnage entre debut et fin, avec un point au bord gauche
-- (valeur connue à ce moment) et un au bord droit (valeur actuelle).
function A.serie(points, debut, fin)
  local s = {}
  local avant = valeurA(points, debut)
  if avant then table.insert(s, { debut, avant }) end
  for _, p in ipairs(points) do
    if p[1] > debut and p[1] <= fin then table.insert(s, { p[1], p[2] }) end
  end
  if #s > 0 then table.insert(s, { fin, s[#s][2] }) end
  return s
end

-- Total du compte : à chaque instant où un personnage change, somme des dernières
-- valeurs connues de tous les personnages (un personnage compte dès son premier relevé).
function A.serieCompte(persos, debut, fin)
  local instants, vus = { debut, fin }, {}
  for _, p in pairs(persos) do
    for _, pt in ipairs(p.points) do
      if pt[1] > debut and pt[1] < fin and not vus[pt[1]] then
        vus[pt[1]] = true
        table.insert(instants, pt[1])
      end
    end
  end
  table.sort(instants)
  -- Balayage en un seul passage : un curseur par personnage avance avec le temps, et
  -- le total change de la différence (ancienne → nouvelle valeur). Sans cela, chaque
  -- instant relisait tout l'historique de chaque personnage : des millions de tours
  -- après quelques mois de jeu avec plusieurs personnages.
  local curseurs = {}
  for _, p in pairs(persos) do
    if #p.points > 0 then table.insert(curseurs, { points = p.points, k = 0 }) end
  end
  local s, total, connus = {}, 0, 0
  for _, t in ipairs(instants) do
    for _, c in ipairs(curseurs) do
      local suivant = c.points[c.k + 1]
      while suivant and suivant[1] <= t do
        c.k = c.k + 1
        if c.valeur == nil then connus = connus + 1 else total = total - c.valeur end
        c.valeur = suivant[2]
        total = total + c.valeur
        suivant = c.points[c.k + 1]
      end
    end
    if connus > 0 then table.insert(s, { t, total }) end
  end
  return s
end

function A.premierInstant(persos)
  local premier
  for _, p in pairs(persos) do
    if p.points[1] and (not premier or p.points[1][1] < premier) then premier = p.points[1][1] end
  end
  return premier
end

function A.persos() return compte and compte.persos or {} end

-- Graphique ------------------------------------------------------------------------

local COULEUR_PERSO = { 1, 0.82, 0 }
local COULEUR_COMPTE = { 0.3, 0.6, 1 }
local PERIODES = { { cle = 7, texte = L.GOLD_7D }, { cle = 30, texte = L.GOLD_30D }, { cle = 0, texte = L.GOLD_ALL } }
local MAX_POINTS_TRACES = 250

local g -- cadre du graphique
local periode = 7

-- Deux vues, chacune avec sa propre échelle : sur un axe commun, la courbe d'un petit
-- personnage serait écrasée par celle du compte. Le résumé et le survol donnent les deux.
local VUES = {
  { cle = "perso", texte = L.GOLD_LEGEND_CHAR, couleur = COULEUR_PERSO },
  { cle = "compte", texte = L.GOLD_ACCOUNT_SHORT, couleur = COULEUR_COMPTE },
}
local function vueActive()
  return (ns.options and ns.options.vueOr == "compte") and VUES[2] or VUES[1]
end

-- Ramène une série à au plus MAX_POINTS_TRACES points (le dernier de chaque tranche).
local function alleger(s)
  if #s <= MAX_POINTS_TRACES then return s end
  local r, pasT = {}, #s / MAX_POINTS_TRACES
  for i = 1, MAX_POINTS_TRACES do table.insert(r, s[math.floor(i * pasT)]) end
  r[1] = s[1]
  return r
end

-- Étiquette de l'axe : précision adaptée à l'écart affiché, pour que deux graduations
-- voisines ne s'écrivent jamais pareil (po pour un grand écart, puis pa, puis pc).
function A.libelleOr(cuivre, etendue)
  local unite = 1
  if etendue >= 5 * 10000 then unite = 10000 elseif etendue >= 5 * 100 then unite = 100 end
  return ns.orAffiche(math.floor(cuivre / unite + 0.5) * unite)
end
local libelleOr = A.libelleOr

local function dateCourte(t)
  if GetLocale and GetLocale() == "frFR" then return date("%d/%m", t) end
  return date("%m-%d", t)
end

-- Traits réutilisés d'un affichage à l'autre.
local function trait(i)

  local t = g.traits[i]
  if not t then
    if g.zone.CreateLine then t = g.zone:CreateLine(nil, "ARTWORK") end
    if t then
      t:SetThickness(2)
    else
      t = g.zone:CreateTexture(nil, "ARTWORK") -- sans lignes : un point par sommet
      t:SetSize(3, 3)
      t.point = true
    end
    g.traits[i] = t
  end
  t:Show()
  return t
end

local function tracer(s, couleur, debut, fin, mini, maxi, n)
  local w, h = g.zone:GetWidth() or 300, g.zone:GetHeight() or 150
  local function pos(p)
    local x = (p[1] - debut) / math.max(1, fin - debut) * w
    local y = (p[2] - mini) / math.max(1, maxi - mini) * h
    return x, y
  end
  for i = 1, #s do
    local x, y = pos(s[i])
    if i > 1 then
      local px, py = pos(s[i - 1])
      local t = trait(n)
      n = n + 1
      if t.point then
        t:SetColorTexture(couleur[1], couleur[2], couleur[3], 1)
        t:ClearAllPoints()
        t:SetPoint("CENTER", g.zone, "BOTTOMLEFT", x, y)
      else
        t:SetColorTexture(couleur[1], couleur[2], couleur[3], 1)
        -- Marche d'escalier : l'or reste au même niveau jusqu'au changement suivant.
        t:SetStartPoint("BOTTOMLEFT", g.zone, px, py)
        t:SetEndPoint("BOTTOMLEFT", g.zone, x, py)
        local v = trait(n)
        n = n + 1
        v:SetColorTexture(couleur[1], couleur[2], couleur[3], 1)
        v:SetStartPoint("BOTTOMLEFT", g.zone, x, py)
        v:SetEndPoint("BOTTOMLEFT", g.zone, x, y)
      end
    end
  end
  return n
end

-- Place la grille et les étiquettes de l'axe vertical selon la taille de la zone.
local function placerGrille()
  local h = g.zone:GetHeight() or 0
  for i = 1, 5 do
    local y = (i - 1) / 4 * h
    local ligne = g.zone["grille" .. i]
    ligne:ClearAllPoints()
    ligne:SetPoint("BOTTOMLEFT", g.zone, "BOTTOMLEFT", 0, y)
    ligne:SetPoint("BOTTOMRIGHT", g.zone, "BOTTOMRIGHT", 0, y)
    g.etiquettesY[i]:ClearAllPoints()
    g.etiquettesY[i]:SetPoint("RIGHT", g.zone, "BOTTOMLEFT", -4, y)
  end
end

local function majGraphique()
  placerGrille()
  local maintenant = time()
  local persos = A.persos()
  local debut = periode > 0 and (maintenant - periode * 86400) or (A.premierInstant(persos) or maintenant - 86400)
  local sPerso = A.perso and A.serie(A.perso.points, debut, maintenant) or {}
  local sCompte = A.serieCompte(persos, debut, maintenant)
  g.donnees = { debut = debut, fin = maintenant, perso = sPerso, compte = sCompte }

  for _, t in ipairs(g.traits) do t:Hide() end
  for i, b in ipairs(g.periodes) do
    if b.SetEnabled then b:SetEnabled(PERIODES[i].cle ~= periode) end
  end
  local vue = vueActive()
  for i, b in ipairs(g.vues) do
    if b.SetEnabled then b:SetEnabled(VUES[i] ~= vue) end -- la vue affichée est grisée
  end

  -- Résumé : valeur actuelle et évolution sur la période.
  local function evolution(s)
    if #s < 2 then return "" end
    local d = s[#s][2] - s[1][2]
    local couleur = d >= 0 and "|cff40ff40" or "|cffff4040"
    return " " .. couleur .. "(" .. ns.orAffiche(d, true) .. ")|r"
  end
  local nPersos = 0
  for _ in pairs(persos) do nPersos = nPersos + 1 end
  local lignes = {}
  if #sPerso > 0 then
    table.insert(lignes, string.format("|cffffd100%s|r : %s%s", UnitName("player") or "?",
      ns.orAffiche(sPerso[#sPerso][2]), evolution(sPerso)))
  end
  if #sCompte > 0 then
    table.insert(lignes, string.format("|cff4d99ff" .. L.GOLD_ACCOUNT .. "|r : %s%s", nPersos,
      ns.orAffiche(sCompte[#sCompte][2]), evolution(sCompte)))
  end
  g.resume:SetText(ns.recolorer(#lignes > 0 and table.concat(lignes, "\n") or L.GOLD_EMPTY))

  -- Échelle verticale de la seule courbe affichée, avec une marge.
  local serie = vue.cle == "compte" and sCompte or sPerso
  local mini, maxi = math.huge, -math.huge
  for _, p in ipairs(serie) do mini, maxi = math.min(mini, p[2]), math.max(maxi, p[2]) end
  if mini == math.huge then mini, maxi = 0, 10000 end
  local marge = math.max((maxi - mini) * 0.1, 100)
  mini, maxi = math.max(0, mini - marge), maxi + marge
  g.echelle = { mini = mini, maxi = maxi }
  for i, etiquette in ipairs(g.etiquettesY) do
    etiquette:SetText(libelleOr(mini + (maxi - mini) * (i - 1) / (#g.etiquettesY - 1), maxi - mini))
  end
  g.dateDebut:SetText(dateCourte(debut))
  g.dateFin:SetText(dateCourte(maintenant))

  -- Courbe du personnage : couleur adaptée au style (ocre foncé sur le parchemin).
  local couleurCourbe = vue.couleur
  local cg = ns.theme().graphique
  if vue.cle == "perso" and cg and cg.perso then couleurCourbe = cg.perso end
  tracer(alleger(serie), couleurCourbe, debut, maintenant, mini, maxi, 1)
  -- Repère sur la dernière valeur : visible même avec un seul relevé
  -- (personnage tout juste enregistré, trait de longueur nulle).
  local w, h = g.zone:GetWidth() or 300, g.zone:GetHeight() or 150
  local dernier = serie[#serie]
  if dernier then
    local x = (dernier[1] - debut) / math.max(1, maintenant - debut) * w
    local y = (dernier[2] - mini) / math.max(1, maxi - mini) * h
    g.repere:SetColorTexture(couleurCourbe[1], couleurCourbe[2], couleurCourbe[3], 1)
    g.repere:ClearAllPoints()
    g.repere:SetPoint("CENTER", g.zone, "BOTTOMLEFT", x, y)
    g.repere:Show()
  else
    g.repere:Hide()
  end

  -- Personnages du compte, du plus riche au moins riche.
  local liste = {}
  for cle, p in pairs(persos) do
    local v = p.points[#p.points]
    if v then table.insert(liste, { nom = p.nom or cle, classe = p.classe, v = v[2] }) end
  end
  table.sort(liste, function(a, b) return a.v > b.v end)
  local morceaux = {}
  for _, p in ipairs(liste) do
    local c = p.classe and RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.classe]
    local nom = c and string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, p.nom) or p.nom
    table.insert(morceaux, nom .. " " .. ns.orAffiche(p.v))
  end
  g.liste:SetText(ns.recolorer(L.GOLD_CHARACTERS .. " " .. table.concat(morceaux, " · ")))
end

-- Survol : date et valeurs sous le curseur.
local function survol()
  local d = g.donnees
  if not d or not GetCursorPosition then return end
  local x = GetCursorPosition() / (g.zone:GetEffectiveScale() or 1) - (g.zone:GetLeft() or 0)
  local w = g.zone:GetWidth() or 1
  x = math.max(0, math.min(w, x))
  local t = d.debut + (d.fin - d.debut) * x / w
  g.curseur:ClearAllPoints()
  g.curseur:SetPoint("TOP", g.zone, "TOPLEFT", x, 0)
  g.curseur:SetPoint("BOTTOM", g.zone, "BOTTOMLEFT", x, 0)
  g.curseur:Show()
  GameTooltip:SetOwner(g.zone, "ANCHOR_CURSOR")
  GameTooltip:AddLine(ns.dateAffichee(date("%Y-%m-%d %H:%M", t)))
  local vp, vc = valeurA(d.perso, t), valeurA(d.compte, t)
  if vp then GameTooltip:AddDoubleLine(UnitName("player") or "?", ns.orAffiche(vp), 1, 0.82, 0, 1, 1, 1) end
  if vc then GameTooltip:AddDoubleLine(L.GOLD_ACCOUNT_SHORT, ns.orAffiche(vc), 0.3, 0.6, 1, 1, 1, 1) end
  GameTooltip:Show()
end

-- Crée le graphique dans le cadre parent (zone de contenu de la fenêtre).
function A.creerGraphique(parent)
  g = CreateFrame("Frame", nil, parent)
  g.traits = {} -- traits réutilisés d'un affichage à l'autre
  g.periodes = {}
  for i, p in ipairs(PERIODES) do
    local b = CreateFrame("Button", nil, g, "UIPanelButtonTemplate")
    b:SetSize(80, 20)
    b:SetPoint("TOPLEFT", (i - 1) * 84, 0)
    b:SetText(p.texte)
    if b.SetNormalFontObject then pcall(b.SetNormalFontObject, b, "GameFontNormalSmall") end
    b:SetScript("OnClick", function() periode = p.cle; majGraphique() end)
    g.periodes[i] = b
  end
  -- Boutons de vue (à droite) : un carré de la couleur de la courbe devant le nom.
  -- (Texture blanche teintée : le symbole ■ manque dans les polices du jeu.)
  local carre = "|TInterface\\Buttons\\WHITE8X8:10:10:0:0:8:8:0:8:0:8:%d:%d:%d|t "
  g.vues = {}
  for i, v in ipairs(VUES) do
    local b = CreateFrame("Button", nil, g, "UIPanelButtonTemplate")
    b:SetSize(100, 20)
    b:SetPoint("TOPRIGHT", -(#VUES - i) * 104, 0)
    b:SetText(string.format(carre, v.couleur[1] * 255, v.couleur[2] * 255, v.couleur[3] * 255) .. v.texte)
    if b.SetNormalFontObject then pcall(b.SetNormalFontObject, b, "GameFontNormalSmall") end
    b:SetScript("OnClick", function()
      ns.options.vueOr = v.cle -- retenue pour la prochaine fois
      majGraphique()
    end)
    g.vues[i] = b
  end

  g.resume = g:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  ns.policeContenu(g.resume)
  ns.teinterTexte(g.resume)
  g.resume:SetPoint("TOPLEFT", 0, -28)
  g.resume:SetJustifyH("LEFT")
  g.resume:SetSpacing(2)

  -- Zone de tracé, avec la place des étiquettes à gauche et en bas.
  g.zone = CreateFrame("Frame", nil, g)
  g.zone:SetPoint("TOPLEFT", 92, -70)
  g.zone:SetPoint("BOTTOMRIGHT", -6, 52)
  local fond = g.zone:CreateTexture(nil, "BACKGROUND")
  fond:SetAllPoints()
  local cf = ns.theme().graphique and ns.theme().graphique.fond or { 0, 0, 0, 0.35 }
  fond:SetColorTexture(cf[1], cf[2], cf[3], cf[4]) -- voile de la zone, selon le style
  g.etiquettesY = {}
  for i = 1, 5 do
    local ligne = g.zone:CreateTexture(nil, "BORDER")
    local cg = ns.theme().graphique
    local cl = cg and cg.grille or { 1, 1, 1, 0.08 }
    ligne:SetColorTexture(cl[1], cl[2], cl[3], cl[4])
    ligne:SetHeight(1)
    g.zone["grille" .. i] = ligne
    local e = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ns.teinterTexte(e)
    e:SetJustifyH("RIGHT")
    g.etiquettesY[i] = e
  end
  g.dateDebut = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.teinterTexte(g.dateDebut)
  g.dateDebut:SetPoint("TOPLEFT", g.zone, "BOTTOMLEFT", 0, -4)
  g.dateFin = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.teinterTexte(g.dateFin)
  g.dateFin:SetPoint("TOPRIGHT", g.zone, "BOTTOMRIGHT", 0, -4)
  g.liste = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.teinterTexte(g.liste)
  g.liste:SetPoint("BOTTOMLEFT", 0, 4)
  g.liste:SetPoint("BOTTOMRIGHT", 0, 4)
  g.liste:SetJustifyH("LEFT")

  -- Repère de fin de courbe (couleur de la vue affichée).
  g.repere = g.zone:CreateTexture(nil, "OVERLAY", nil, 1)
  g.repere:SetSize(8, 8)

  g.curseur = g.zone:CreateTexture(nil, "OVERLAY")
  g.curseur:SetColorTexture(1, 1, 1, 0.4)
  g.curseur:SetWidth(1)
  g.curseur:Hide()
  g.zone:EnableMouse(true)
  g.zone:SetScript("OnEnter", function(self) self:SetScript("OnUpdate", survol) end)
  g.zone:SetScript("OnLeave", function(self)
    self:SetScript("OnUpdate", nil)
    g.curseur:Hide()
    GameTooltip:Hide()
  end)
  -- Grille et étiquettes placées une fois la taille connue.
  g.zone:SetScript("OnSizeChanged", function()
    if g:IsShown() then majGraphique() end
  end)
  g:Hide()
  return g
end

function A.afficher()
  if g then
    g:Show()
    majGraphique()
  end
end
