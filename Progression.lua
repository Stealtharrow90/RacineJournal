-- Progression : temps de jeu, XP, quêtes et morts par niveau ; XP par heure ;
-- estimation du temps restant jusqu'au niveau suivant.
-- Données dans db.progression (par personnage) :
--   niveaux[n] = { secondes, xp, quetes, morts, entre, complet, estime }
--   jours["AAAA-MM-JJ"] = { secondes, xp }  (30 derniers jours)
-- Le temps n'est compté que pendant le jeu : à chaque événement, on ajoute le temps
-- écoulé depuis le précédent au niveau en cours.
local _, ns = ...
local L = ns.L

local P = {}
ns.progression = P

local JOURS_GARDES = 30
local MIN_SECONDES_RYTHME = 15 * 60 -- en dessous, le rythme n'est pas assez fiable
local LARGEUR_BARRE = 150

local etat = {} -- dernier instant compté, dernier état de l'XP

-- Créées à la demande : l'onglet peut être ouvert avant P.charger (3 s après la connexion).
local function donnees()
  ns.db.progression = ns.db.progression or { niveaux = {}, jours = {} }
  return ns.db.progression
end

local function niveau(n)
  local d = donnees()
  d.niveaux[n] = d.niveaux[n] or { secondes = 0, xp = 0, quetes = 0, morts = 0 }
  return d.niveaux[n]
end

local function jourCourant()
  local d = donnees()
  local cle = date("%Y-%m-%d")
  d.jours[cle] = d.jours[cle] or { secondes = 0, xp = 0 }
  return d.jours[cle]
end

-- Reprise depuis le journal (une seule fois) ------------------------------------
-- Pour chaque session terminée (S … F) : temps découpé aux passages de niveau (N).
-- Ni XP ni quêtes par niveau : le journal ne les donne pas à ce niveau de détail.

local function instant(ligne)
  local a, mo, j, h, mi = ligne:match("^(%d+)-(%d+)-(%d+) (%d+):(%d+)")
  if not a then return nil end
  return time({ year = tonumber(a), month = tonumber(mo), day = tonumber(j), hour = tonumber(h), min = tonumber(mi) })
end

function P.depuisJournal(log)
  local niveaux = {}
  local function n(k)
    niveaux[k] = niveaux[k] or { secondes = 0, xp = 0, quetes = 0, morts = 0, estime = true }
    return niveaux[k]
  end
  local session -- { debut, niveau, passages = { {t, niveau} } }
  for _, ligne in ipairs(log or {}) do
    local code, texte = tostring(ligne):match("^%S+ %S+ (%u) (.*)$")
    local t = code and instant(ligne)
    if code == "S" and t then
      session = { debut = t, niveau = tonumber(texte:match("niv(%d+)")), passages = {} }
    elseif code == "N" and t and session then
      table.insert(session.passages, { t, tonumber(texte) })
    elseif code == "F" and t and session and session.niveau then
      local h, m = texte:match("^(%d+)h(%d+)")
      local fin = session.debut + (tonumber(h or 0) * 60 + tonumber(m or 0)) * 60
      local curseur, courant = session.debut, session.niveau
      for _, p in ipairs(session.passages) do
        local tp = math.min(math.max(p[1], curseur), fin)
        n(courant).secondes = n(courant).secondes + (tp - curseur)
        n(courant).complet = n(courant).entre or nil -- niveau vu en entier : entrée et sortie
        curseur, courant = tp, p[2] or (courant + 1)
        n(courant).entre = true
      end
      n(courant).secondes = n(courant).secondes + math.max(0, fin - curseur)
      session = nil
    end
  end
  return niveaux
end

-- Mesures en jeu ---------------------------------------------------------------------

function P.charger()
  ns.db.progression = ns.db.progression or { niveaux = {}, jours = {} }
  local d = donnees()
  if not d.reprise then
    for k, v in pairs(P.depuisJournal(ns.db.log)) do d.niveaux[k] = v end
    d.reprise = true
  end
  -- Oublier les jours trop anciens.
  local limite = date("%Y-%m-%d", time() - JOURS_GARDES * 86400)
  for cle in pairs(d.jours) do if cle < limite then d.jours[cle] = nil end end
end

-- Début du comptage (connexion ou /reload).
function P.demarrer()
  etat.dernier = time()
  etat.niveau = UnitLevel("player")
  etat.xp, etat.xpMax = UnitXP("player") or 0, UnitXPMax("player") or 0
  etat.niveauXp = etat.niveau -- niveau mesuré par la barre d'XP actuelle
end

-- Ajoute le temps écoulé depuis le dernier comptage au niveau en cours.
function P.compter()
  if not etat.dernier then return end
  local maintenant = time()
  local ecart = maintenant - etat.dernier
  if ecart > 0 then
    niveau(etat.niveau).secondes = niveau(etat.niveau).secondes + ecart
    niveau(etat.niveau).mesure = true -- du temps mesuré en jeu (pas seulement repris du journal)
    jourCourant().secondes = jourCourant().secondes + ecart
    if ns.db.session then ns.db.session.secondes = (ns.db.session.secondes or 0) + ecart end
  end
  etat.dernier = maintenant
end

-- PLAYER_XP_UPDATE : XP gagnée depuis le relevé précédent, passage de niveau compris.
function P.xp()
  if not etat.dernier then return end
  P.compter()
  local xp, xpMax = UnitXP("player") or 0, UnitXPMax("player") or 0
  local actuel = math.max(etat.niveau or 0, UnitLevel("player") or 0)
  local gain = xp - (etat.xp or xp)
  if gain < 0 then
    -- La barre est repartie de zéro : la fin de l'ancienne barre va au niveau qu'elle
    -- mesurait, le début de la nouvelle au niveau actuel.
    local fin = math.max(0, (etat.xpMax or 0) - (etat.xp or 0))
    niveau(etat.niveauXp or actuel).xp = niveau(etat.niveauXp or actuel).xp + fin
    niveau(actuel).xp = niveau(actuel).xp + xp
    gain = fin + xp
  elseif gain > 0 then
    niveau(actuel).xp = niveau(actuel).xp + gain
  end
  if gain > 0 then
    jourCourant().xp = jourCourant().xp + gain
    if ns.db.session then ns.db.session.xp = (ns.db.session.xp or 0) + gain end
  end
  etat.xp, etat.xpMax, etat.niveauXp = xp, xpMax, actuel
end

-- PLAYER_LEVEL_UP : le temps écoulé va à l'ancien niveau, qui est alors vu en entier
-- si on l'avait vu commencer.
function P.niveauGagne(nouveau)
  if not etat.dernier then return end
  P.compter()
  local ancien = niveau(etat.niveau)
  if ancien.entre then ancien.complet = true end
  etat.niveau = nouveau
  niveau(nouveau).entre = true
end

function P.quete() if etat.niveau then niveau(etat.niveau).quetes = niveau(etat.niveau).quetes + 1 end end
function P.mort() if etat.niveau then niveau(etat.niveau).morts = niveau(etat.niveau).morts + 1 end end

-- Calculs ---------------------------------------------------------------------------

-- XP par heure sur les 7 derniers jours : xp, secondes, rythme (nil si trop peu de jeu).
function P.rythme7j()
  local limite = date("%Y-%m-%d", time() - 6 * 86400)
  local xp, secondes = 0, 0
  for cle, j in pairs(donnees().jours) do
    if cle >= limite then xp, secondes = xp + j.xp, secondes + j.secondes end
  end
  local rythme = secondes >= MIN_SECONDES_RYTHME and xp / secondes * 3600 or nil
  return rythme, xp, secondes
end

function P.rythmeSession()
  local s = ns.db.session
  local secondes = s and s.secondes or 0
  if secondes < MIN_SECONDES_RYTHME / 3 then return nil, s and s.xp or 0, secondes end
  return (s.xp or 0) / secondes * 3600, s.xp or 0, secondes
end

-- Niveau maximum atteint ? Un seul test pour tout l'addon : sur les clients récents,
-- la barre d'XP peut garder une valeur au niveau maximum, on ne peut pas s'y fier.
function ns.auNiveauMax()
  local actuel = UnitLevel("player") or 0
  local maxi = GetMaxPlayerLevel and GetMaxPlayerLevel()
  if maxi and maxi > 0 and actuel >= maxi then return true end
  return (UnitXPMax("player") or 0) <= 0
end

-- Secondes de jeu estimées jusqu'au prochain niveau, et la base utilisée.
function P.estimation()
  if ns.auNiveauMax() then return nil end
  local xpMax = UnitXPMax("player") or 0
  local reste = xpMax - (UnitXP("player") or 0)
  local rythme, base = P.rythme7j(), L.PROG_BASE_7D
  if not rythme or rythme <= 0 then rythme, base = P.rythmeSession(), L.PROG_BASE_SESSION end
  if not rythme or rythme <= 0 then return nil end
  return reste / rythme * 3600, base
end

-- Mise en forme ---------------------------------------------------------------------

function P.duree(secondes)
  secondes = math.floor(secondes or 0)
  local h, m = math.floor(secondes / 3600), math.floor(secondes % 3600 / 60)
  if h == 0 then return m .. " min" end
  return string.format("%d h %02d", h, m)
end

-- 12345 → « 12 345 » (espace en français, virgule en anglais).
function P.nombre(n)
  local s = tostring(math.floor((n or 0) + 0.5))
  local sep = (GetLocale and GetLocale() == "frFR") and " " or ","
  local r = s:reverse():gsub("(%d%d%d)", "%1" .. sep):reverse()
  return (r:gsub("^" .. (sep == " " and " " or ","), ""))
end

local function barre(fraction, r, v, b)
  local largeur = math.max(2, math.floor(LARGEUR_BARRE * fraction + 0.5))
  return string.format("|TInterface\\Buttons\\WHITE8X8:10:%d:0:0:8:8:0:8:0:8:%d:%d:%d|t", largeur, r, v, b)
end

-- Ligne courte pour l'accueil, ou nil.
function P.resumeAccueil()
  local secondes = P.estimation()
  if not secondes then return nil end
  return string.format(L.PROG_NEXT_SHORT, UnitLevel("player") + 1, P.duree(secondes))
end

function P.texte()
  P.compter()
  local l = { "|cff80c0ff" .. L.NOW .. "|r" }
  local niv = UnitLevel("player")
  local secondes, base = P.estimation()
  if secondes then
    table.insert(l, string.format(L.PROG_NEXT, niv + 1, P.duree(secondes), base))
    local repos = GetXPExhaustion and GetXPExhaustion() or 0
    if repos > 0 then table.insert(l, "|cff999999" .. L.PROG_RESTED_NOTE .. "|r") end
  elseif (UnitXPMax("player") or 0) > 0 then
    table.insert(l, L.PROG_NOT_ENOUGH)
  end
  local rs, xps, ss = P.rythmeSession()
  table.insert(l, string.format(L.PROG_SESSION, P.duree(ss), P.nombre(xps),
    rs and (P.nombre(rs) .. " " .. L.PROG_XP_H) or "—"))
  local r7, xp7, s7 = P.rythme7j()
  table.insert(l, string.format(L.PROG_7D, P.duree(s7), P.nombre(xp7),
    r7 and (P.nombre(r7) .. " " .. L.PROG_XP_H) or "—"))

  -- Temps par niveau, du plus haut au plus bas.
  local liste, maxi, record = {}, 1, nil
  for k, n in pairs(donnees().niveaux) do
    if n.secondes > 0 then
      table.insert(liste, k)
      maxi = math.max(maxi, n.secondes)
      if n.complet and k ~= niv and (not record or n.secondes < donnees().niveaux[record].secondes) then record = k end
    end
  end
  table.sort(liste, function(a, b) return a > b end)
  table.insert(l, " ")
  table.insert(l, "|cff80c0ff" .. L.PROG_PER_LEVEL .. "|r")
  if #liste == 0 then table.insert(l, L.PROG_NO_LEVEL) end
  for _, k in ipairs(liste) do
    local n = donnees().niveaux[k]
    local couleur = (k == niv) and { 255, 209, 0 } or (n.complet and { 64, 200, 64 } or { 120, 120, 120 })
    local details = { P.duree(n.secondes) }
    -- Quêtes, morts et XP/h seulement pour un niveau mesuré en entier en jeu : pour un
    -- niveau dont une partie vient du journal, ces chiffres seraient trompeurs.
    if not n.estime then
      table.insert(details, string.format(L.RECAP_QUESTS, n.quetes))
      if n.morts > 0 then table.insert(details, string.format(L.RECAP_DEATHS, n.morts)) end
      if n.xp > 0 and n.secondes >= MIN_SECONDES_RYTHME / 3 then
        table.insert(details, P.nombre(n.xp / n.secondes * 3600) .. " " .. L.PROG_XP_H)
      end
    end
    local etiquettes = {}
    if k == niv then table.insert(etiquettes, L.PROG_CURRENT)
    elseif not n.complet then table.insert(etiquettes, L.PROG_PARTIAL) end
    if n.estime then table.insert(etiquettes, n.mesure and L.PROG_ESTIMATED or L.PROG_ESTIMATED_FULL) end
    table.insert(l, string.format("%s  %s  %s", string.format(L.PROG_LEVEL_SHORT, k),
      barre(n.secondes / maxi, couleur[1], couleur[2], couleur[3]),
      table.concat(details, " · ")) .. (#etiquettes > 0 and (" |cff999999" .. table.concat(etiquettes, " ") .. "|r") or ""))
  end
  if record then
    table.insert(l, " ")
    table.insert(l, string.format(L.PROG_RECORD, record, P.duree(donnees().niveaux[record].secondes)))
  end
  table.insert(l, " ")
  table.insert(l, "|cff999999" .. L.PROG_NOTE .. "|r")
  return table.concat(l, "\n")
end
