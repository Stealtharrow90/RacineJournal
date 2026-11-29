-- Personnages : une fiche par personnage du compte (niveau, XP, XP reposée, or, métiers,
-- zone, dernière connexion). Données dans RacineJournalCompte.persos (Argent.lua),
-- complétées ici à la connexion, à la déconnexion et à l'entrée ou la sortie d'une zone
-- de repos. L'XP reposée d'un personnage déconnecté est estimée (règle de Classic).
local _, ns = ...
local L = ns.L

local C = {}
ns.personnages = C

-- Règle de Classic : 5 % d'une barre de niveau toutes les 8 h au repos (auberge,
-- capitale), quatre fois moins ailleurs ; au plus 150 % d'une barre.
local TAUX_8H, TAUX_HORS_REPOS, PLAFOND = 0.05, 0.25, 1.5

local function zone()
  local z = GetZoneText and GetZoneText() or ""
  return (z:gsub("%s*%b()$", ""))
end

-- Relevé du personnage connecté, fait pendant le jeu (connexion, XP, niveau, zone,
-- repos). À la déconnexion, le jeu renvoie des valeurs fausses (niveau, XP, niveau
-- d'objet, comme l'or) : on n'y note que l'heure, la fiche garde le dernier relevé.
function C.releve(deconnexion)
  local p = ns.argent and ns.argent.perso
  if not p then return end
  p.quand = time()
  if deconnexion then return end
  p.royaume = GetRealmName and GetRealmName() or p.royaume
  local niveau = UnitLevel("player")
  local xp, xpMax = UnitXP("player") or 0, UnitXPMax("player") or 0
  local niveauMax = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
  -- Barre d'XP vide : valeur fiable seulement au niveau maximum.
  if niveau and niveau > 0 and (xpMax > 0 or niveau >= niveauMax) then
    p.niveau, p.xp, p.xpMax = niveau, xp, xpMax
    p.repos = GetXPExhaustion and GetXPExhaustion() or 0
  end
  p.auRepos = IsResting and IsResting() or false
  if UnitClass then p.classeNom, p.classe = UnitClass("player") end
  local z = zone()
  if z ~= "" then p.zone = z end
  if GetAverageItemLevel then
    local _, equipe = GetAverageItemLevel()
    if equipe and equipe > 1 then p.ilvl = math.floor(equipe + 0.5) end
  end
  p.metiers = {}
  for nom, rang in pairs(ns.db and ns.db.metiers or {}) do p.metiers[nom] = rang end
end

-- XP reposée estimée à l'instant donné (nil au niveau maximum ou sans relevé).
function C.reposEstime(p, maintenant)
  if not p.xpMax or p.xpMax <= 0 or not p.quand then return nil end
  local heures = math.max(0, maintenant - p.quand) / 3600
  local gain = p.xpMax * TAUX_8H * heures / 8 * (p.auRepos and 1 or TAUX_HORS_REPOS)
  return math.min((p.repos or 0) + gain, p.xpMax * PLAFOND)
end

-- Retire un personnage de la liste (supprimé dans le jeu). Jamais le personnage connecté.
function C.oublier(nom)
  nom = tostring(nom or ""):lower():match("^%s*(.-)%s*$")
  if nom == "" then return 0 end
  local n = 0
  for cle, p in pairs(ns.argent.persos()) do
    local nomPerso = tostring(p.nom or cle):lower()
    if (nomPerso == nom or cle:lower() == nom) and p ~= ns.argent.perso then
      ns.argent.persos()[cle] = nil
      n = n + 1
    end
  end
  return n
end

-- Onglet ---------------------------------------------------------------------------

local function couleurClasse(p, texte)
  local c = p.classe and RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.classe]
  if not c then return texte end
  return string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, texte)
end

function C.texte()
  C.releve() -- le personnage connecté est toujours à jour
  local maintenant = time()
  local persos, liste = ns.argent.persos(), {}
  local orTotal = 0
  for cle, p in pairs(persos) do
    table.insert(liste, { cle = cle, p = p })
    local dernier = p.points and p.points[#p.points]
    if dernier then orTotal = orTotal + dernier[2] end
  end
  table.sort(liste, function(a, b)
    if (a.p.niveau or 0) ~= (b.p.niveau or 0) then return (a.p.niveau or 0) > (b.p.niveau or 0) end
    return tostring(a.p.nom) < tostring(b.p.nom)
  end)

  local royaumeActuel = GetRealmName and GetRealmName() or ""
  local l = { string.format(L.CHAR_HEADER, #liste, ns.orAffiche(orTotal)), " " }
  for _, e in ipairs(liste) do
    local p, connecte = e.p, e.p == ns.argent.perso
    -- Ligne 1 : nom (royaume s'il diffère), niveau, classe, connecté.
    local titre = couleurClasse(p, p.nom or e.cle)
    if p.royaume and p.royaume ~= royaumeActuel then titre = titre .. " |cff999999(" .. p.royaume .. ")|r" end
    if p.niveau then titre = titre .. " · " .. string.format(L.CHAR_LEVEL, p.niveau, p.classeNom or "") end
    if connecte then titre = titre .. " |cff40ff40" .. L.CHAR_ONLINE .. "|r" end
    table.insert(l, titre)

    if not p.quand then
      table.insert(l, "    |cff999999" .. L.CHAR_NO_DATA .. "|r")
    else
      -- Ligne 2 : XP et repos, or.
      local morceaux = {}
      if p.xpMax and p.xpMax > 0 then
        table.insert(morceaux, string.format(L.CHAR_XP, math.floor(p.xp / p.xpMax * 100)))
        local repos = connecte and (p.repos or 0) or C.reposEstime(p, maintenant)
        if repos and repos > 0 then
          local texte = string.format(L.CHAR_RESTED, math.floor(repos / p.xpMax * 100))
          if repos >= p.xpMax * PLAFOND then
            texte = "|cff40ff40" .. texte .. " · " .. L.CHAR_RESTED_FULL .. "|r"
          elseif not connecte then
            texte = texte .. " |cff999999(" .. (p.auRepos and L.CHAR_EST_INN or L.CHAR_EST_OUT) .. ")|r"
          end
          table.insert(morceaux, texte)
        end
      else
        table.insert(morceaux, L.MAX_LEVEL)
      end
      local dernier = p.points and p.points[#p.points]
      if dernier then table.insert(morceaux, ns.orAffiche(dernier[2])) end
      table.insert(l, "    " .. table.concat(morceaux, " · "))

      -- Ligne 3 : métiers, zone, niveau d'objet, dernière connexion.
      local infos = {}
      local metiers = {}
      for nom, rang in pairs(p.metiers or {}) do table.insert(metiers, nom .. " " .. rang) end
      table.sort(metiers)
      if #metiers > 0 then table.insert(infos, table.concat(metiers, ", ")) end
      if p.zone then table.insert(infos, p.zone) end
      if p.ilvl then table.insert(infos, string.format(L.CHAR_ILVL, p.ilvl)) end
      if not connecte then table.insert(infos, string.format(L.CHAR_LAST, ns.duree(maintenant - p.quand))) end
      if #infos > 0 then table.insert(l, "    |cffbbbbbb" .. table.concat(infos, " · ") .. "|r") end
    end
    table.insert(l, " ")
  end
  table.insert(l, "|cff999999" .. L.CHAR_NOTE .. "|r")
  return table.concat(l, "\n")
end
