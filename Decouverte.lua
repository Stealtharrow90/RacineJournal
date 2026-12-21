-- Mode découverte : cacher ce que le jeu lui-même affiche et qui gâche la découverte.
-- Chaque réglage est désactivé par défaut et réversible : le décocher rend l'affichage
-- habituel. Racine ne touche jamais à un autre addon.
local _, ns = ...

local D = {}
ns.decouverte = D

-- Types de lignes d'infobulle liées aux quêtes (« Quête : … », « 0/5 », joueurs du groupe).
local LIGNES_QUETE = { "QuestObjective", "QuestTitle", "QuestPlayer" }

local function actif(cle)
  local o = ns.options and ns.options.decouverte
  return type(o) == "table" and o[cle] == true
end

function D.regler(cle, valeur)
  ns.options.decouverte = ns.options.decouverte or {}
  ns.options.decouverte[cle] = valeur and true or false
end

D.actif = actif

-- Infobulles : la ligne n'est pas ajoutée quand le réglage est coché. Le filtre est
-- posé une seule fois, au chargement ; il ne lit rien de la ligne (valeurs secrètes).
local filtrePose = false
function D.demarrer()
  if filtrePose then return true end
  if not (TooltipDataProcessor and TooltipDataProcessor.AddLinePreCall and Enum and Enum.TooltipDataLineType) then
    return false
  end
  for _, nom in ipairs(LIGNES_QUETE) do
    local typeLigne = Enum.TooltipDataLineType[nom]
    if typeLigne then
      TooltipDataProcessor.AddLinePreCall(typeLigne, function()
        if actif("infobulles") then return true end -- true : la ligne est sautée
      end)
    end
  end
  filtrePose = true
  return true
end

-- Le filtre est posé dès le chargement de Racine (il ne fait rien tant que rien n'est coché).
pcall(D.demarrer)
