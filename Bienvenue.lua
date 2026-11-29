-- Assistant de bienvenue : s'ouvre à la toute première connexion (pour tout le compte),
-- puis à la demande (/rj bienvenue, ou bouton des options). Cinq pages : présentation,
-- style, réglages, talents, commandes.
local _, ns = ...
local L = ns.L

local B = {}
ns.bienvenue = B

local LARGEUR, HAUTEUR = 580, 440
local f, pages, page = nil, {}, 1

local function texte(parent, contenu, y, police)
  local t = parent:CreateFontString(nil, "OVERLAY", police or "GameFontHighlight")
  t:SetPoint("TOPLEFT", 0, y)
  t:SetWidth(LARGEUR - 60)
  t:SetJustifyH("LEFT")
  t:SetSpacing(3)
  ns.policeContenu(t)
  ns.teinterTexte(t)
  t:SetText(ns.recolorer(contenu))
  return t
end

local function titrePage(parent, contenu)
  local t = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  t:SetPoint("TOPLEFT", 0, 0)
  local c = ns.theme().titre
  t:SetTextColor(c[1], c[2], c[3])
  t:SetText(contenu)
  return t
end

-- Pages ------------------------------------------------------------------------------

local function pagePresentation(p)
  titrePage(p, L.WELCOME_TITLE)
  texte(p, L.WELCOME_INTRO, -34)
end

local function pageStyle(p)
  titrePage(p, L.WELCOME_STYLE_TITLE)
  texte(p, L.WELCOME_STYLE_TEXT, -34)
  ns.choixStyle(p, -90, function(cle)
    -- Première ouverture : la fenêtre principale n'existe pas encore, le style
    -- s'appliquera sans /reload. Sinon, l'addon propose de recharger.
    ns.choisirTheme(cle, _G.RacineJournalFenetre == nil)
  end, true) -- textes dans la couleur du style
  texte(p, "|cff999999" .. L.WELCOME_STYLE_NOTE .. "|r", -200, "GameFontHighlightSmall")
end

local function pageReglages(p)
  titrePage(p, L.WELCOME_SETTINGS_TITLE)
  texte(p, L.WELCOME_SETTINGS_TEXT, -34)
  local cases = {
    { L.OPT_LOGIN, "accueil" }, { L.OPT_MINIMAP, "boutonCarte" },
    { L.OPT_NOTIFS, "notifs" }, { L.OPT_SOUND, "son" },
  }
  for i, c in ipairs(cases) do
    local cle = c[2]
    local caseOption = ns.caseACocher(p, c[1], -70 - (i - 1) * 32,
      function() return ns.options[cle] end,
      function(v)
        ns.options[cle] = v
        if cle == "boutonCarte" then ns.majBoutonCarte() end
      end)
    caseOption:ClearAllPoints()
    caseOption:SetPoint("TOPLEFT", -4, -70 - (i - 1) * 32)
    ns.teinterTexte(caseOption.etiquette)
  end
  texte(p, "|cff999999" .. L.WELCOME_SETTINGS_NOTE .. "|r", -210, "GameFontHighlightSmall")
end

local function pageTalents(p)
  titrePage(p, L.WELCOME_TALENTS_TITLE)
  texte(p, L.WELCOME_TALENTS_TEXT, -34)
end

local function pageFin(p)
  titrePage(p, L.WELCOME_END_TITLE)
  texte(p, L.WELCOME_END_TEXT, -34)
end

local CONSTRUCTEURS = { pagePresentation, pageStyle, pageReglages, pageTalents, pageFin }

-- Navigation -------------------------------------------------------------------------

local function afficherPage(n)
  page = n
  for i, p in ipairs(pages) do if i == n then p:Show() else p:Hide() end end
  f.etape:SetText(string.format(L.WELCOME_STEP, n, #pages))
  if n == 1 then f.precedent:Disable() else f.precedent:Enable() end
  f.suivant:SetText(n == #pages and L.WELCOME_START or L.WELCOME_NEXT)
end

local function terminer()
  ns.options.bienvenueFaite = true
  f:Hide()
  ns.afficherAccueil("accueil")
end

local function creer()
  f = ns.creerCadre("RacineJournalBienvenue")
  f:SetSize(LARGEUR, HAUTEUR)
  f:SetPoint("CENTER", 0, 40)
  f:SetFrameStrata("DIALOG")
  f:SetFrameLevel(50)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f.titre:SetText(L.ADDON_NAME)
  -- Fermer l'assistant (croix ou Échap) vaut « je l'ai vu » : il ne revient pas seul.
  f:SetScript("OnHide", function() ns.options.bienvenueFaite = true end)
  if UISpecialFrames then table.insert(UISpecialFrames, "RacineJournalBienvenue") end

  for i, construire in ipairs(CONSTRUCTEURS) do
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", 28, -40)
    p:SetPoint("BOTTOMRIGHT", -28, 50)
    construire(p)
    pages[i] = p
  end

  f.etape = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.etape:SetPoint("BOTTOM", 0, 20)
  ns.teinterTexte(f.etape)

  local function bouton(texteBouton, ancre, x, action)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(120, 24)
    b:SetPoint(ancre, x, 14)
    b:SetText(texteBouton)
    b:SetScript("OnClick", action)
    return b
  end
  f.passer = bouton(L.WELCOME_SKIP, "BOTTOMLEFT", 16, terminer)
  f.precedent = bouton(L.WELCOME_PREVIOUS, "BOTTOMRIGHT", -142, function() afficherPage(math.max(1, page - 1)) end)
  f.suivant = bouton(L.WELCOME_NEXT, "BOTTOMRIGHT", -16, function()
    if page == #pages then terminer() else afficherPage(page + 1) end
  end)
end

function B.ouvrir()
  if not f then creer() end
  afficherPage(1)
  f:Show()
end
