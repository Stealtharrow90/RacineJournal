-- Bilan de la dernière journée de jeu, calculé à la connexion à partir du journal.
-- Fonctions pures (aucun appel au jeu) : testables hors de WoW.
local _, ns = ...
local L = ns.L

-- Outils partagés ------------------------------------------------------------

local function decomposer(cuivre, avecSigne)
  local signe = (cuivre < 0 and "-") or (avecSigne and "+") or ""
  cuivre = math.abs(cuivre)
  return signe, math.floor(cuivre / 10000), math.floor(cuivre % 10000 / 100), cuivre % 100
end

-- Monnaie dans le journal : « +1po19pa5pc », format fixe quelle que soit la langue.
-- (Avant le 2026-11-28 : « +1,19po », sans le cuivre ; ns.lireOr lit les deux.)
function ns.orJournal(cuivre, avecSigne)
  local signe, po, pa, pc = decomposer(cuivre, avecSigne)
  return string.format("%s%dpo%dpa%dpc", signe, po, pa, pc)
end

-- Renvoie le montant en cuivre trouvé dans un texte du journal, ou nil.
function ns.lireOr(texte)
  local signe, po, pa, pc = texte:match("([+-]?)(%d+)po(%d+)pa(%d+)pc")
  if not po then
    signe, po, pa = texte:match("([+-]?)(%d+),(%d+)po")
    pc = 0
  end
  if not po then return nil end
  local total = tonumber(po) * 10000 + tonumber(pa) * 100 + tonumber(pc)
  return signe == "-" and -total or total
end

-- Monnaie pour l'affichage : « +1 po 19 pa 5 pc », sans virgule ni partie vide.
-- Symboles de Locales.lua (po/pa/pc, g/s/c) : ceux du client WoW Forever (« o/a/c »)
-- ne sont pas les abréviations d'usage. Zéro s'affiche sans signe : « 0 pc ».
function ns.orAffiche(cuivre, avecSigne)
  local signe, po, pa, pc = decomposer(cuivre, avecSigne and cuivre ~= 0)
  local morceaux = {}
  if po > 0 then table.insert(morceaux, po .. " " .. L.GOLD_SYMBOL) end
  if pa > 0 then table.insert(morceaux, pa .. " " .. L.SILVER_SYMBOL) end
  if pc > 0 or #morceaux == 0 then table.insert(morceaux, pc .. " " .. L.COPPER_SYMBOL) end
  return signe .. table.concat(morceaux, " ")
end

-- « il y a » : 12 min, 3 h, 2 j.
function ns.duree(secondes)
  secondes = math.max(0, secondes)
  if secondes < 3600 then return math.floor(secondes / 60) .. " min" end
  if secondes < 86400 then return math.floor(secondes / 3600) .. " h" end
  return math.floor(secondes / 86400) .. " " .. L.DAY_SYMBOL
end

-- Le journal garde AAAA-MM-JJ (seul ordre qui se trie comme du texte).
-- Affichage : JJ/MM/AAAA en français, AAAA-MM-JJ sinon (sans ambiguïté).
function ns.dateAffichee(iso)
  if GetLocale and GetLocale() ~= "frFR" then return tostring(iso) end
  local annee, mois, jour, reste = tostring(iso):match("^(%d+)-(%d+)-(%d+)(.*)$")
  if not annee then return tostring(iso) end
  return jour .. "/" .. mois .. "/" .. annee .. reste
end

local function duree(minutes)
  return string.format("%dh%02d", math.floor(minutes / 60), minutes % 60)
end

-- « a, b, c et 2 autre(s) » : au plus 3 éléments nommés.
local function liste(elements)
  if #elements <= 3 then return table.concat(elements, ", ") end
  local premiers = { elements[1], elements[2], elements[3] }
  return string.format(L.RECAP_MORE, table.concat(premiers, ", "), #elements - 3)
end

-- Lecture du journal ---------------------------------------------------------

-- Découpe le journal en sessions (de la ligne S à la ligne F).
-- Les lignes qui ne suivent pas le format (anciens essais) sont ignorées.
function ns.sessions(log)
  local resultat, s = {}, nil
  for _, ligne in ipairs(log) do
    local jour, code, texte = tostring(ligne):match("^(%d%d%d%d%-%d%d%-%d%d) %d%d:%d%d (%u) (.*)$")
    if code == "S" then
      s = { jour = jour, niv = tonumber(texte:match("niv(%d+)")), xp = tonumber(texte:match("xp(%d+)%%")),
            minutes = 0, q = 0, m = 0, cuivre = 0, talents = 0,
            pieces = {}, sorts = {}, metiers = {}, fini = false }
      table.insert(resultat, s)
    elseif s and code == "F" then
      local h, mn = texte:match("^(%d+)h(%d+)")
      s.minutes = h and (tonumber(h) * 60 + tonumber(mn)) or 0
      s.q = tonumber(texte:match(" q(%d+)")) or 0
      s.m = tonumber(texte:match(" m(%d+)")) or 0
      s.cuivre = ns.lireOr(texte) or 0
      s.fini = true
      s = nil
    elseif s and code == "E" then
      local nouveau = texte:match(" > (.+)$")
      if nouveau and nouveau ~= "-" then
        table.insert(s.pieces, (nouveau:gsub(" %([^()]*%)$", ""))) -- sans le niveau d'objet
      end
    elseif s and code == "T" then
      s.talents = s.talents + 1
    elseif s and code == "A" then
      table.insert(s.sorts, texte)
    elseif s and code == "M" then
      local nom, rang = texte:match("^(.-) (%d+)$")
      if nom then s.metiers[nom] = tonumber(rang) end
    end
  end
  return resultat
end

-- Bilan de la dernière journée où l'on a joué, sans la session en cours.
-- Renvoie nil s'il n'y a encore aucune session terminée.
function ns.bilan(log)
  local toutes = ns.sessions(log)
  local courante
  if #toutes > 0 and not toutes[#toutes].fini then courante = table.remove(toutes) end
  if #toutes == 0 then return nil end

  local jour = toutes[#toutes].jour
  local b = { jour = jour, sessions = 0, minutes = 0, q = 0, m = 0, cuivre = 0, talents = 0,
              pieces = {}, sorts = {}, metiers = {} }
  local premiere, suivante
  for i, s in ipairs(toutes) do
    if s.jour == jour then
      premiere = premiere or s
      suivante = toutes[i + 1] or courante
      -- Session interrompue (plantage, Alt+F4 : pas de ligne F) : ses événements
      -- comptent, mais pas elle, puisque sa durée est inconnue.
      if s.fini then b.sessions = b.sessions + 1 end
      b.minutes, b.q, b.m = b.minutes + s.minutes, b.q + s.q, b.m + s.m
      b.cuivre, b.talents = b.cuivre + s.cuivre, b.talents + s.talents
      for _, p in ipairs(s.pieces) do table.insert(b.pieces, p) end
      for _, a in ipairs(s.sorts) do table.insert(b.sorts, a) end
      for nom, rang in pairs(s.metiers) do b.metiers[nom] = rang end
    end
  end
  b.sessions = math.max(1, b.sessions)
  -- Progression : du début de la première session à celui de la suivante.
  b.niv0, b.xp0 = premiere.niv, premiere.xp
  if suivante then b.niv1, b.xp1 = suivante.niv, suivante.xp end
  return b
end

-- Texte du bilan : un titre et des lignes. aujourdhui et hier au format AAAA-MM-JJ.
function ns.texteBilan(b, aujourdhui, hier)
  local titre
  if b.jour == aujourdhui then
    titre = L.RECAP_TODAY
  elseif b.jour == hier then
    titre = L.RECAP_YESTERDAY
  else
    titre = string.format(L.RECAP_DAY, ns.dateAffichee(b.jour))
  end

  local lignes = {}
  local resume = { string.format(L.RECAP_PLAYED, duree(b.minutes), b.sessions),
                   string.format(L.RECAP_QUESTS, b.q) }
  if b.m > 0 then table.insert(resume, string.format(L.RECAP_DEATHS, b.m)) end
  table.insert(resume, ns.orAffiche(b.cuivre, true))
  table.insert(lignes, table.concat(resume, " · "))

  if b.niv0 and b.niv1 and b.xp0 and b.xp1 and (b.niv1 > b.niv0 or b.xp1 ~= b.xp0) then
    table.insert(lignes, string.format(L.RECAP_LEVELS, b.niv0, b.xp0, b.niv1, b.xp1))
  end
  if #b.pieces > 0 then table.insert(lignes, string.format(L.RECAP_GEAR, liste(b.pieces))) end
  if b.talents > 0 then table.insert(lignes, string.format(L.RECAP_TALENTS, b.talents)) end
  if #b.sorts > 0 then table.insert(lignes, string.format(L.RECAP_SPELLS, liste(b.sorts))) end

  local metiers = {}
  for nom, rang in pairs(b.metiers) do table.insert(metiers, nom .. " " .. rang) end
  table.sort(metiers)
  if #metiers > 0 then table.insert(lignes, string.format(L.RECAP_PROFS, liste(metiers))) end
  return titre, lignes
end
