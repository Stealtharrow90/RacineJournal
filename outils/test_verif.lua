-- Test de Verif.lua hors du jeu.
-- Usage, depuis outils/ : lua5.1 test_verif.lua ..
local dossier = arg[1] or ".."
local echecs = 0
local function verifier(condition, message)
  print((condition and "OK    " or "ÉCHEC ") .. message)
  if not condition then echecs = echecs + 1 end
end

GetLocale = function() return "frFR" end
local imprime = {}
print = (function(p) return function(t)
  if tostring(t):find("mise à jour du jeu") then table.insert(imprime, t) end
  p(t)
end end)(print)
local build = "71309"
GetBuildInfo = function() return "1.60.1", build, "", 16001 end
RacineJournalOptions = {}

local ns = {}
for _, f in ipairs({ "Locales.lua", "Verif.lua" }) do
  assert(loadfile(dossier .. "/" .. f))("RacineJournal", ns)
end
local V = ns.verif

-- Fournit toutes les fonctions de la première alternative de chaque besoin.
local function f() end
local function fournir(alternative)
  for nom in alternative:gmatch("[^+]+") do
    local table_, cle = _G, nom
    local ns_, fn = nom:match("^([^%.]+)%.(.+)$")
    if ns_ then _G[ns_] = _G[ns_] or {}; table_, cle = _G[ns_], fn end
    table_[cle] = f
  end
end
for _, b in ipairs(V.BESOINS) do fournir(b.alternatives[1]) end

-- 1. Tout est là
verifier(#V.manquantes() == 0, "aucune fonctionnalité manquante quand tout existe")
verifier(V.texte():find(tostring(#V.BESOINS)), "message OK : " .. V.texte())

-- 2. Une alternative disparaît mais l'autre existe : pas d'alerte
C_Spell.GetSpellName = nil
GetSpellInfo = f
verifier(#V.manquantes() == 0, "sorts : l'ancienne fonction suffit")

-- 3. Les deux disparaissent : alerte sur cette fonctionnalité seulement
GetSpellInfo = nil
local m = V.manquantes()
verifier(#m == 1 and m[1] == ns.L.VERIF_SPELLS, "sorts manquants détectés : " .. table.concat(m, ", "))

-- 4. Une seule fonction d'un ensemble manque : l'ensemble est incomplet
C_Traits.GetEntryInfo = nil
m = V.manquantes()
verifier(#m == 3, "talents, planificateur et sorts manquants : " .. table.concat(m, ", "))

-- 5. Avertissement au chargement : une seule fois par version du jeu
imprime = {}
V.auChargement(); V.auChargement()
verifier(#imprime == 1, "un seul avertissement pour la même version")
build = "71400"
V.auChargement()
verifier(#imprime == 2, "nouvel avertissement après un nouveau patch")

print(echecs == 0 and "TOUT EST BON" or (echecs .. " ÉCHEC(S)"))
