-- Chronique : la journée racontée en quelques phrases, à partir des souvenirs du journal.
-- Modèles de phrases dans Locales.lua (CHR_…), plusieurs tournures par événement.
-- La tournure est choisie d'après la date : relire une journée donne toujours le même texte.
-- Fonctions pures (aucun appel au jeu) : testables hors de WoW.
local _, ns = ...
local L = ns.L

local C = {}
ns.chronique = C

-- Une clé existe dans les traductions (L renvoie la clé elle-même si elle manque).
local function existe(cle)
  local x = L[cle]
  return type(x) == "table" or (type(x) == "string" and x ~= cle)
end

-- Tournure choisie d'après une graine (texte) : toujours la même pour la même graine.
-- decal : rang de l'événement (2e mort…) ; deux événements du même genre qui se
-- suivent prennent ainsi des tournures différentes.
local function choisir(variantes, graine, decal)
  if type(variantes) ~= "table" then return tostring(variantes) end
  local h = 0
  for i = 1, #graine do h = (h * 31 + graine:byte(i)) % 1000003 end
  return variantes[(h + (decal or 0)) % #variantes + 1]
end

-- Remplace {nom}, {il}, {zone}… ; un champ inconnu reste tel quel.
local function remplir(modele, v)
  return (modele:gsub("{(%a+)}", function(k)
    if v[k] == nil then return "{" .. k .. "}" end
    return tostring(v[k])
  end))
end

local function majuscule(texte)
  return (texte:gsub("^%l", string.upper))
end

-- Moment de la journée (heure réelle de la première session) : « 20:15 » → SOIR.
function C.moment(heure)
  local h = tonumber(tostring(heure or ""):match("^(%d+)")) or 12
  if h >= 5 and h < 12 then return "MATIN" end
  if h >= 12 and h < 18 then return "APRESMIDI" end
  if h >= 18 and h < 23 then return "SOIR" end
  return "NUIT"
end

-- Nom de lieu au milieu d'une phrase : en français, l'article du nom officiel passe en
-- minuscule (« Les Tarides » → « depuis les Tarides »). Sans effet en anglais.
local function lieu(n)
  if not n or not L.CHR_LOWER_ARTICLE then return n end
  return (n:gsub("^Les ", "les "):gsub("^Le ", "le "):gsub("^La ", "la "):gsub("^L'", "l'"))
end
C.lieu = lieu

-- « Orneval, Sombrivage et les Tarides ».
local function listeNaturelle(t)
  if #t == 1 then return t[1] end
  return table.concat(t, ", ", 1, #t - 1) .. L.CHR_AND .. t[#t]
end

-- « 18 décembre » / « December 18 ».
function C.dateLongue(jour)
  local _, m, d = tostring(jour):match("^(%d+)-(%d+)-(%d+)$")
  if not m then return tostring(jour) end
  local mois = (type(L.MONTHS) == "table" and L.MONTHS[tonumber(m)]) or m
  if L.CHR_DATE_ORDER == "md" then return mois .. " " .. tonumber(d) end
  return tonumber(d) .. " " .. mois
end

-- « 2 h 05 », « 45 min ».
function C.dureeLongue(minutes)
  minutes = math.max(0, math.floor(minutes or 0))
  if minutes < 60 then return string.format(L.CHR_DUR_M, minutes) end
  return string.format(L.CHR_DUR_H, math.floor(minutes / 60), minutes % 60)
end

-- Chapitre d'une journée : liste de paragraphes.
-- j : S.journee(...) ; infos : nom, feminin, niv1 (niveau en fin de journée), xp1 (ou nil).
function C.chapitre(j, infos)
  local f = infos.feminin
  local v = {
    nom = infos.nom or "?", date = C.dateLongue(j.jour),
    il = f and L.CHR_SHE or L.CHR_HE, le = f and L.CHR_HER or L.CHR_HIM,
    lui = f and L.CHR_HER_STRESSED or L.CHR_HIM_STRESSED,
    his = f and L.CHR_HER_POSS or L.CHR_HIS, e = f and L.CHR_FEM_E or "",
    delui = f and L.CHR_OF_HER or L.CHR_OF_HIM, -- « d'elle » : l'élision ne se fait pas seule
  }
  v.Il, v.His = majuscule(v.il), majuscule(v.his)
  local graine = tostring(j.jour) .. tostring(infos.nom)
  -- Une phrase : modèle CHR_<cle>, champs en plus, et un sel pour varier les répétitions.
  local function phrase(cle, champs, sel)
    for k, x in pairs(champs or {}) do v[k] = x end
    return majuscule(remplir(choisir(L["CHR_" .. cle], graine .. cle, sel), v))
  end
  local nettoyer = ns.souvenirs.nettoyerZone

  -- 1. Le départ, puis le voyage et les premières fois.
  local p1 = { phrase("OPEN_" .. C.moment(j.heure), { zone = lieu(nettoyer(j.zoneDepart)) or "?" }) }
  if #j.zones == 1 then
    table.insert(p1, phrase("ZONE_ONE", { zones = lieu(j.zones[1]) }))
  elseif #j.zones > 1 then
    local noms = {}
    for i, z in ipairs(j.zones) do noms[i] = lieu(z) end
    table.insert(p1, phrase("ZONE_MANY", { zones = listeNaturelle(noms) }))
  end
  local dejaPremiere = false -- « Pour la première fois » ne se répète pas mot pour mot
  for i, p in ipairs(j.premieres) do
    if existe("CHR_FIRST_" .. p.cle) then
      local texte = phrase("FIRST_" .. p.cle, { detail = lieu(p.detail) or "" }, i)
      local debut = L.CHR_FIRST_PREFIX
      if texte:sub(1, #debut) == debut then
        if dejaPremiere then texte = L.CHR_FIRST_PREFIX_AGAIN .. texte:sub(#debut + 1) end
        dejaPremiere = true
      end
      table.insert(p1, texte)
    end
  end

  -- 2. Les quêtes et les épreuves.
  local p2 = {}
  if j.q == 0 then
    table.insert(p2, phrase("QUESTS_NONE"))
  elseif j.q == 1 then
    table.insert(p2, phrase("QUESTS_ONE"))
  else
    local cle = (j.q < 5 and "QUESTS_FEW") or (j.q < 15 and "QUESTS_SOME") or "QUESTS_MANY"
    table.insert(p2, phrase(cle, { q = j.q }))
  end
  for i, d in ipairs(j.morts) do
    if i > 3 then break end
    table.insert(p2, phrase(d.tueur and "DEATH_BY" or "DEATH", { lieu = lieu(d.zone) or "?", tueur = d.tueur }, i))
  end
  if #j.morts > 3 then
    local reste = #j.morts - 3
    table.insert(p2, reste == 1 and phrase("DEATH_MORE_ONE") or phrase("DEATH_MORE", { n = reste }))
  end
  if #j.morts == 1 then
    table.insert(p2, phrase("RISE_ONE"))
  elseif #j.morts > 1 then
    table.insert(p2, phrase("RISE_MANY"))
  end

  -- L'album : les légendes écrites par le joueur sur ses captures (3 au plus).
  local pAlbum = {}
  for i, im in ipairs(j.images) do
    if i > 3 then break end
    table.insert(pAlbum, phrase("ALBUM", { lieu = lieu(im.zone), legende = im.legende }, i))
  end

  -- 3. Ce que la journée a apporté, et la fin.
  local p3 = {}
  local niv1 = infos.niv1
  if j.niveaux == 1 and niv1 then
    table.insert(p3, phrase("LEVEL_ONE", { niv = niv1 }))
  elseif j.niveaux > 1 and niv1 then
    table.insert(p3, phrase("LEVEL_MANY", { k = j.niveaux, niv = niv1 }))
  elseif niv1 and infos.xp1 and j.xp0 and infos.xp1 > j.xp0 then
    table.insert(p3, phrase("LEVEL_PROGRESS", { suivant = niv1 + 1 }))
  end
  if j.pieces == 1 then
    table.insert(p3, phrase("GEAR_ONE"))
  elseif j.pieces > 1 then
    table.insert(p3, phrase("GEAR", { k = j.pieces }))
  end
  if j.cuivre > 0 then
    table.insert(p3, phrase("GOLD_UP", { ["or"] = ns.orAffiche(j.cuivre) }))
  elseif j.cuivre < 0 then
    table.insert(p3, phrase("GOLD_DOWN", { ["or"] = ns.orAffiche(-j.cuivre) }))
  end
  table.insert(p3, phrase("CLOSE", { duree = C.dureeLongue(j.minutes) }))

  local paragraphes = {}
  for _, p in ipairs({ p1, p2, pAlbum, p3 }) do
    if #p > 0 then table.insert(paragraphes, table.concat(p, " ")) end
  end
  return paragraphes
end
