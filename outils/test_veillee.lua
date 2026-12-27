-- Test de Veillee.lua (chapitre proposé près d'un feu de camp) hors du jeu.
-- Usage, depuis outils/ : lua5.1 test_veillee.lua ..
local dossier = arg[1] or ".."
local echecs = 0
local function verifier(condition, message)
  print((condition and "OK    " or "ÉCHEC ") .. message)
  if not condition then echecs = echecs + 1 end
end

GetLocale = function() return "frFR" end
local assis = true
local maintenant, feu, combat, vitesse, carte, album = 100000, false, false, 0, false, false
time = function() return maintenant end
InCombatLockdown = function() return combat end
GetUnitSpeed = function() return vitesse end
C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return feu and (id == 1283391 or (id == 1229739 and assis)) and {} or nil end }
local minuteurs = {}
C_Timer = { After = function(s, f) table.insert(minuteurs, { quand = maintenant + s, f = f }) end }
local function avancer(secondes)
  local fin = maintenant + secondes
  while true do
    table.sort(minuteurs, function(a, b) return a.quand < b.quand end)
    if not minuteurs[1] or minuteurs[1].quand > fin then break end
    local m = table.remove(minuteurs, 1)
    maintenant = m.quand
    m.f()
  end
  maintenant = fin
end

local ecouteur, boutonLire
local function faux()
  local o = { scripts = {}, vu = true }
  function o:Show() self.vu = true end
  function o:Hide() self.vu = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
  function o:IsShown() return self.vu end
  function o:IsMouseOver() return false end
  function o:SetScript(n, f) self.scripts[n] = f; if n == "OnEvent" then ecouteur = f elseif n == "OnClick" then boutonLire = f end end
  function o:CreateFontString() return faux() end
  return setmetatable(o, { __index = function(_, k) if k == "jeton" then return nil end return function() end end })
end
CreateFrame = function() return faux() end

local ns = { options = { veillee = true }, db = { log = { "x" }, session = {} } }
assert(loadfile(dossier .. "/Locales.lua"))("RacineJournal", ns)
local journee = { minutes = 60, q = 3, niveaux = 0, zones = {}, morts = {}, premieres = {}, images = {} }
ns.souvenirs = { dernierJour = function() return "2026-12-24" end, journee = function() return journee end }
local fenetre, ouvertures = nil, 0
ns.theme = function() return {} end
ns.teinterTexte = function() end
ns.creerCadre = function() fenetre = faux(); fenetre.titre = faux(); return fenetre end
ns.carte = { visible = function() return carte end, ouvrirChronique = function() ouvertures = ouvertures + 1 end }
ns.album = { visible = function() return album end }
assert(loadfile(dossier .. "/Veillee.lua"))("RacineJournal", ns)
local function montree() return fenetre ~= nil and fenetre:IsShown() end
local function arriver() feu = true; ecouteur() end
local function partir() feu = false; ecouteur() end

verifier(not ns.veillee.aRaconter({ minutes = 5, q = 3 }), "session trop courte : rien à raconter")
arriver(); avancer(3); partir(); avancer(60)
verifier(not montree(), "simple passage près du feu : rien")
assis = false; arriver(); avancer(120)
verifier(not montree(), "debout près du feu : rien")
partir(); assis = true
vitesse = 7; arriver(); avancer(60)
verifier(not montree(), "en mouvement : rien")
vitesse, combat = 0, true; avancer(60)
verifier(not montree(), "en combat : rien")
combat, album = false, true; avancer(60)
verifier(not montree(), "légende en cours : la veillée attend")
album = false; ecouteur(); avancer(11)
verifier(montree(), "posé près du feu : proposée")
avancer(25)
verifier(not montree(), "ignorée : elle disparaît")
avancer(3600)
verifier(not montree(), "même feu : pas de seconde proposition")
partir(); arriver(); avancer(11)
verifier(montree(), "nouveau feu, plus de 30 minutes après : proposée")
partir()
verifier(not montree(), "on s'éloigne : elle se ferme")
arriver(); avancer(60)
verifier(not montree(), "retour juste après : rien")
partir(); avancer(1900); arriver(); avancer(11)
boutonLire()
verifier(ouvertures == 1 and not montree(), "bouton : la chronique s'ouvre")
partir(); avancer(1900); ns.options.veillee = false; arriver(); avancer(60)
verifier(not montree(), "option décochée : rien")
partir(); ns.options.veillee = true; journee.q = 0; arriver(); avancer(60)
verifier(not montree(), "journée vide : rien")
journee.q = 1; avancer(6)
verifier(montree(), "la journée se remplit près du feu : proposée")

print(echecs == 0 and "Tout est bon." or (echecs .. " échec(s)."))
os.exit(echecs == 0 and 0 or 1)
