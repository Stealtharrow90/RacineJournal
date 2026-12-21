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

-- Filtre de suivi « points d'intérêt de quêtes » : repères d'objectif sur la mini-carte.
-- Caché dans le menu de la loupe ; son numéro change selon la classe, d'où la
-- recherche par nom (français ou anglais).
function D.filtrePOI()
  if not (C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo) then return end
  for i = 1, C_Minimap.GetNumTrackingTypes() do
    local info = C_Minimap.GetTrackingInfo(i)
    local nom = type(info) == "table" and type(info.name) == "string" and info.name:lower() or ""
    if (nom:find("quête", 1, true) and nom:find("intérêt", 1, true))
      or (nom:find("quest", 1, true) and (nom:find("poi", 1, true) or nom:find("point", 1, true))) then
      return i, info.active
    end
  end
end

-- Applique la case « mini-carte » : décochée, le filtre retrouve l'état d'avant.
function D.appliquerCarte()
  local i, actifJeu = D.filtrePOI()
  if not i or not C_Minimap.SetTracking then return false end
  local o = ns.options.decouverte or {}
  if actif("minicarte") then
    if actifJeu then o.poiAvant = true; C_Minimap.SetTracking(i, false) end
  elseif o.poiAvant then
    o.poiAvant = nil
    C_Minimap.SetTracking(i, true)
  end
  return true
end

function D.regler(cle, valeur)
  ns.options.decouverte = ns.options.decouverte or {}
  ns.options.decouverte[cle] = valeur and true or false
  if cle == "minicarte" then D.appliquerCarte() end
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

-- À la connexion, la case « mini-carte » est réappliquée (le jeu peut la réactiver).
if CreateFrame then
  local cadre = CreateFrame("Frame")
  cadre:RegisterEvent("PLAYER_ENTERING_WORLD")
  cadre:SetScript("OnEvent", function() if ns.options then pcall(D.appliquerCarte) end end)
end
