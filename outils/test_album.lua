-- Test de Album.lua (captures légendées) hors du jeu.
-- Usage, depuis outils/ : lua5.1 test_album.lua ..
local dossier = arg[1] or ".."
local echecs = 0
local function verifier(condition, message)
  print((condition and "OK    " or "ÉCHEC ") .. message)
  if not condition then echecs = echecs + 1 end
end

local maintenant, combat, carteVisible, zone = 1000, false, false, "Orneval (Ashenvale)"
time = function() return maintenant end
InCombatLockdown = function() return combat end
GetZoneText = function() return zone end
local minuteurs = {}
C_Timer = { After = function(_, f) table.insert(minuteurs, f) end }
local function ecouler() local l = minuteurs; minuteurs = {}; for _, f in ipairs(l) do f() end end

-- Faux cadres : texte, visibilité, clavier et événements suffisent.
local cadres = {}
local function faux()
  local o = { scripts = {}, texte = "", vu = true }
  function o:Show() self.vu = true end
  function o:Hide() local avant = self.vu; self.vu = false; if avant and self.scripts.OnHide then self.scripts.OnHide(self) end end
  function o:IsShown() return self.vu end
  function o:SetText(t) self.texte = t end
  function o:GetText() return self.texte end
  function o:HasFocus() return self.clavier end
  function o:IsMouseOver() return false end
  function o:ClearFocus() self.clavier = false end
  function o:SetFocus() self.clavier = true end
  function o:SetAlpha(a) self.alpha = a end
  function o:SetScript(n, f) self.scripts[n] = f end
  function o:CreateFontString() return faux() end
  table.insert(cadres, o)
  return setmetatable(o, { __index = function(_, k) if k == "jeton" or k == "zone" or k == "clavier" then return nil end return function() end end })
end
CreateFrame = function() return faux() end

for _, langue in ipairs({ "frFR", "enUS" }) do
  GetLocale = function() return langue end
  minuteurs, combat, carteVisible = {}, false, false
  local ns = { options = { album = true }, db = { log = {} } }
  for _, f in ipairs({ "Locales.lua", "Bilan.lua", "Souvenirs.lua", "Chronique.lua" }) do
    assert(loadfile(dossier .. "/" .. f))("RacineJournal", ns)
  end
  local fenetre
  ns.theme = function() return {} end
  ns.teinterTexte = function() end
  ns.creerCadre = function() fenetre = faux(); fenetre.titre = faux(); return fenetre end
  ns.carte = { visible = function() return carteVisible end }
  ns.noter = function(code, t) table.insert(ns.db.log, "2026-12-24 20:30 " .. code .. " " .. t) end
  assert(loadfile(dossier .. "/Album.lua"))("RacineJournal", ns)
  local ecouteur
  for _, c in ipairs(cadres) do if c.scripts.OnEvent then ecouteur = c end end
  local function jeu(e) ecouteur.scripts.OnEvent(ecouteur, e) end
  local A, S, log = ns.album, ns.souvenirs, ns.db.log

  verifier(A.nettoyer("  Enfin |cffff0000  là.\n") == "Enfin cffff0000 là" and A.nettoyer(" . ") == nil, langue .. " : légende nettoyée")
  verifier(A.nettoyer("Et puis...") == "Et puis...", langue .. " : points de suspension gardés")

  jeu("SCREENSHOT_SUCCEEDED")
  verifier(fenetre and fenetre:IsShown() and not fenetre.saisie.clavier, langue .. " : proposée sans prendre le clavier")
  ecouler()
  verifier(not fenetre:IsShown() and #log == 0, langue .. " : ignorée, elle disparaît et rien n'est noté")

  jeu("SCREENSHOT_SUCCEEDED")
  fenetre.saisie:SetText("100 % {nom} · la montée")
  zone = "Les Tarides"
  jeu("SCREENSHOT_STARTED")
  verifier(fenetre.alpha == 0, langue .. " : effacée pendant une autre capture")
  jeu("SCREENSHOT_SUCCEEDED")
  ecouler()
  verifier(fenetre.alpha == 1 and fenetre:IsShown() and fenetre.saisie:GetText() ~= "", langue .. " : texte commencé jamais perdu")
  fenetre.saisie.scripts.OnEnterPressed(fenetre.saisie)
  verifier(log[1] == "2026-12-24 20:30 I Orneval · 100 % {nom} · la montée", langue .. " : ligne I avec la zone de la capture")
  verifier(not fenetre:IsShown() and fenetre.saisie:GetText() == "", langue .. " : fenêtre fermée et vidée")

  combat = true
  jeu("SCREENSHOT_SUCCEEDED")
  verifier(not fenetre:IsShown(), langue .. " : rien pendant le combat")
  combat = false
  jeu("PLAYER_REGEN_ENABLED")
  verifier(fenetre:IsShown() and fenetre.zone == "Les Tarides", langue .. " : proposée après le combat")
  fenetre:Hide()
  carteVisible = true
  jeu("SCREENSHOT_SUCCEEDED")
  verifier(not fenetre:IsShown(), langue .. " : rien pour une capture de la carte")
  carteVisible, ns.options.album = false, false
  jeu("SCREENSHOT_SUCCEEDED")
  verifier(not fenetre:IsShown(), langue .. " : option décochée")
  zone = "Orneval (Ashenvale)"

  -- Reprise par la carte et la chronique.
  table.insert(log, 1, "2026-12-24 20:00 S niv23 xp10% ilvl30 3po0pa0pc Orneval")
  table.insert(log, "2026-12-24 21:00 I Les Tarides · Enfin !")
  table.insert(log, "2026-12-24 21:30 F 1h30 q2 m0 +0po3pa0pc ilvl30")
  local j = S.journee(log, "2026-12-24")
  verifier(#j.images == 2 and j.images[1].legende == "100 % {nom} · la montée", langue .. " : images du jour relues")
  local p = ns.chronique.chapitre(j, { nom = "Marek", niv1 = 23 })
  local tout = table.concat(p, "\n\n")
  print(tout)
  verifier(#p == 4 and tout:find("100 % {nom} · la montée", 1, true) and tout:find("Enfin !", 1, true), langue .. " : la chronique cite les légendes telles quelles")
  verifier(langue ~= "frFR" or tout:find("ans les Tarides", 1, true), langue .. " : article en minuscule")
  local carte = table.concat(S.lignesCarte(j, { niv1 = 23 }), "\n")
  verifier(carte:find("Enfin !", 1, true) and S.texteLigne("I", "Orneval · Oui"):find("Oui", 1, true), langue .. " : résumé et onglet Journal")
end

print(echecs == 0 and "Tout est bon." or (echecs .. " échec(s)."))
os.exit(echecs == 0 and 0 or 1)
