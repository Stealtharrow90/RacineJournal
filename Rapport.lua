-- Signaler un bug : un rapport tout prêt à copier (Ctrl+C) puis à coller là où on
-- reçoit les retours (Discord pendant le bêta-test, plus tard GitHub).
-- L'addon note aussi ses propres erreurs Lua (pas celles des autres addons) pour les
-- joindre au rapport ; le traitement habituel des erreurs du jeu n'est pas modifié.
local NOM_ADDON, ns = ...
local L = ns.L

local R = {}
ns.rapport = R

local MAX_ERREURS = 10
local erreursAvantChargement = {} -- erreurs survenues avant que la sauvegarde soit lue

-- Capture des erreurs ------------------------------------------------------------

local function noterErreur(message)
  local e = { quand = date("%Y-%m-%d %H:%M"), message = tostring(message):sub(1, 400) }
  local liste = RacineJournalOptions and RacineJournalOptions.erreurs
  if not liste then
    table.insert(erreursAvantChargement, e)
    return
  end
  -- Même erreur répétée : on compte au lieu d'empiler.
  local derniere = liste[#liste]
  if derniere and derniere.message == e.message then
    derniere.fois, derniere.quand = (derniere.fois or 1) + 1, e.quand
    return
  end
  table.insert(liste, e)
  while #liste > MAX_ERREURS do table.remove(liste, 1) end
end

if geterrorhandler and seterrorhandler then
  local precedent = geterrorhandler()
  seterrorhandler(function(message, ...)
    -- Seules les erreurs qui viennent de nos fichiers (chemin AddOns\RacineJournal\).
    if type(message) == "string" and message:find("RacineJournal[\\/]") then pcall(noterErreur, message) end
    if precedent then return precedent(message, ...) end
  end)
end

-- Appelé au chargement de la sauvegarde.
function R.charger()
  RacineJournalOptions.erreurs = RacineJournalOptions.erreurs or {}
  for _, e in ipairs(erreursAvantChargement) do noterErreur(e.message) end
  erreursAvantChargement = {}
end

-- Rapport -----------------------------------------------------------------------------

local function versionAddon()
  local lire = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local v = lire and lire(NOM_ADDON, "Version")
  if not v or v == "" or v:find("@") then v = "dev" end
  return v
end

-- BugGrabber (addon BugSack) s'installe avant tous les autres et empêche ensuite de
-- remplacer le gestionnaire d'erreurs : notre capture ne reçoit alors rien. On lit donc
-- aussi ses erreurs à lui, en ne gardant que celles de nos fichiers. Lecture prudente
-- (pcall, champs vérifiés) : le format interne de BugGrabber peut changer.
local function erreursBugGrabber()
  local liste = {}
  local bg = _G.BugGrabber
  if type(bg) ~= "table" or type(bg.GetDB) ~= "function" then return liste end
  local ok, db = pcall(bg.GetDB, bg)
  if not ok or type(db) ~= "table" then return liste end
  for _, e in ipairs(db) do
    local message = type(e) == "table" and e.message
    local trace = type(e) == "table" and e.stack
    local nous = (type(message) == "string" and message:find("RacineJournal[\\/]"))
      or (type(trace) == "string" and trace:find("RacineJournal[\\/]"))
    if nous and type(message) == "string" then
      local n = tonumber(e.counter)
      table.insert(liste, { quand = tostring(e.time or "?"), message = message:sub(1, 400),
        fois = (n and n > 1) and n or nil })
    end
  end
  -- Les 5 plus récentes suffisent (le rapport n'en montre pas plus).
  while #liste > 5 do table.remove(liste, 1) end
  return liste
end

function R.texte()
  local l = {}
  table.insert(l, "**" .. L.ADDON_NAME .. " " .. versionAddon() .. "**")
  local versionJeu, build, _, interface = "", "", nil, ""
  if GetBuildInfo then versionJeu, build, _, interface = GetBuildInfo() end
  table.insert(l, string.format(L.BUG_GAME, tostring(versionJeu), tostring(build),
    tostring(interface), GetLocale and GetLocale() or "?"))
  local classe = UnitClass and UnitClass("player") or "?"
  table.insert(l, string.format(L.BUG_CHARACTER, tostring(classe),
    tostring(UnitLevel and UnitLevel("player") or "?"), select(2, ns.theme())))
  local manquantes = ns.verif and ns.verif.manquantes() or {}
  if #manquantes > 0 then table.insert(l, string.format(L.BUG_MISSING, table.concat(manquantes, ", "))) end
  table.insert(l, L.BUG_WHAT)
  table.insert(l, "")
  local erreurs = {}
  for _, e in ipairs(RacineJournalOptions and RacineJournalOptions.erreurs or {}) do table.insert(erreurs, e) end
  for _, e in ipairs(erreursBugGrabber()) do table.insert(erreurs, e) end
  if #erreurs == 0 then
    table.insert(l, L.BUG_NO_ERROR)
  else
    table.insert(l, L.BUG_ERRORS)
    for i = #erreurs, math.max(1, #erreurs - 4), -1 do
      local e = erreurs[i]
      table.insert(l, string.format("- %s%s : %s", e.quand, e.fois and (" (x" .. e.fois .. ")") or "",
        (e.message:gsub("Interface[\\/]AddOns[\\/]", ""))))
    end
  end
  -- Dernières lignes du journal : le contexte de ce qui venait de se passer.
  local log = ns.db and ns.db.log or {}
  if #log > 0 then
    table.insert(l, "")
    table.insert(l, L.BUG_LOG)
    for i = math.max(1, #log - 4), #log do
      -- Légende de capture (ligne I) : texte personnel, jamais dans un rapport public.
      local ligne = tostring(log[i])
      if ligne:find("^%S+ %S+ I ") then ligne = ligne:match("^%S+ %S+ I") .. " (…)" end
      table.insert(l, "- " .. ligne)
    end
  end
  return table.concat(l, "\n")
end

-- Vide la liste des erreurs (après envoi du rapport).
function R.effacerErreurs()
  if RacineJournalOptions then RacineJournalOptions.erreurs = {} end
end

-- Fenêtre -------------------------------------------------------------------------------

local fenetre

local function creer()
  local f = ns.creerCadre("RacineJournalRapport")
  f:SetSize(560, 400)
  f:SetPoint("CENTER", 0, 40)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if UISpecialFrames then table.insert(UISpecialFrames, "RacineJournalRapport") end
  f.titre:SetText(L.BUG_TITLE)
  local marge = ns.theme().marge or 0

  local aide = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  aide:SetPoint("TOPLEFT", 20 + marge, -36 - marge / 2)
  aide:SetPoint("RIGHT", -20 - marge, 0)
  aide:SetJustifyH("LEFT")
  aide:SetText(ns.recolorer(L.BUG_HELP))
  ns.teinterTexte(aide)

  local defil = CreateFrame("ScrollFrame", "RacineJournalRapportDefil", f, "UIPanelScrollFrameTemplate")
  defil:SetPoint("TOPLEFT", 22 + marge, -98 - marge / 2)
  defil:SetPoint("BOTTOMRIGHT", -42 - marge, 50 + marge / 2)
  local fond = f:CreateTexture(nil, "ARTWORK")
  fond:SetPoint("TOPLEFT", defil, "TOPLEFT", -4, 4)
  fond:SetPoint("BOTTOMRIGHT", defil, "BOTTOMRIGHT", 4, -4)
  local c = ns.theme().trait
  fond:SetColorTexture(c[1], c[2], c[3], 0.15)
  f.saisie = CreateFrame("EditBox", nil, defil)
  f.saisie:SetMultiLine(true)
  f.saisie:SetAutoFocus(false)
  f.saisie:SetFontObject(ChatFontNormal or "GameFontHighlight")
  f.saisie:SetWidth(470 - 2 * marge)
  ns.teinterTexte(f.saisie)
  f.saisie:SetScript("OnEscapePressed", function() f:Hide() end)
  -- Le texte se recopie à l'identique s'il est modifié par mégarde.
  f.saisie:SetScript("OnTextChanged", function(self, parUtilisateur)
    if parUtilisateur then self:SetText(f.contenu or ""); self:HighlightText() end
  end)
  defil:SetScrollChild(f.saisie)

  local function bouton(texte, ancre, x, action)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(170, 24)
    b:SetPoint(ancre, x, 14 + marge / 2)
    b:SetText(texte)
    b:SetScript("OnClick", action)
    return b
  end
  bouton(L.BUG_CLEAR, "BOTTOMLEFT", 16 + marge, function()
    R.effacerErreurs()
    R.ouvrir()
  end)
  bouton(L.CLOSE, "BOTTOMRIGHT", -16 - marge, function() f:Hide() end)
  f:Hide()
  return f
end

function R.ouvrir()
  fenetre = fenetre or creer()
  fenetre.contenu = R.texte()
  fenetre.saisie:SetText(fenetre.contenu)
  fenetre:Show()
  fenetre.saisie:SetFocus()
  fenetre.saisie:HighlightText() -- tout est sélectionné : il ne reste qu'à faire Ctrl+C
end
