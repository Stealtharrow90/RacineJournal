-- Panneau d'options, dans le menu des addons du jeu (et par /rj options).
-- Nouvelle API (Settings) si elle existe, sinon l'ancienne (InterfaceOptions).
local _, ns = ...
local L = ns.L

local categorie, panneau

local function caseACocher(parent, texte, y, lire, ecrire)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetPoint("TOPLEFT", 16, y)
  local etiquette = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  etiquette:SetPoint("LEFT", c, "RIGHT", 4, 0)
  etiquette:SetText(texte)
  c:SetScript("OnShow", function(self) self:SetChecked(lire()) end)
  c:SetScript("OnClick", function(self) ecrire(self:GetChecked() and true or false) end)
  c:SetChecked(lire())
  c.etiquette = etiquette
  return c
end
ns.caseACocher = caseACocher -- réutilisée par l'assistant de bienvenue

-- Trois cases qui se comportent comme des boutons radio : une seule cochée à la fois.
-- choisir(cle) est appelé au clic.
function ns.choixStyle(parent, y, choisir, teinter)
  local cases = {}
  for i, cle in ipairs(ns.THEMES_ORDRE) do
    local t = ns.THEMES[cle]
    local c = caseACocher(parent, t.nom, y - (i - 1) * 30,
      function() return select(2, ns.theme()) == cle end,
      function() end)
    -- Aperçu : un petit carré de la couleur du fond du style.
    local apercu = parent:CreateTexture(nil, "ARTWORK")
    apercu:SetSize(14, 14)
    apercu:SetPoint("LEFT", c.etiquette, "RIGHT", 8, 0)
    apercu:SetColorTexture(t.apercu[1], t.apercu[2], t.apercu[3], 1)
    local description = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    description:SetPoint("LEFT", apercu, "RIGHT", 8, 0)
    description:SetText(t.description)
    -- Sur une page au style de l'addon (assistant), textes dans la couleur du style.
    if teinter then ns.teinterTexte(c.etiquette); ns.teinterTexte(description) end
    c:SetScript("OnClick", function()
      choisir(cle)
      for _, autre in ipairs(cases) do autre:SetChecked(autre.cle == cle) end
    end)
    c.cle = cle
    cases[i] = c
  end
  return cases
end

function ns.creerOptions()
  if panneau then return end
  panneau = CreateFrame("Frame")
  panneau.name = L.ADDON_NAME

  local titre = panneau:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  titre:SetPoint("TOPLEFT", 16, -16)
  titre:SetText(L.ADDON_NAME)

  caseACocher(panneau, L.OPT_LOGIN, -50,
    function() return ns.options.accueil end,
    function(v) ns.options.accueil = v end)
  caseACocher(panneau, L.OPT_MINIMAP, -80,
    function() return ns.options.boutonCarte end,
    function(v) ns.options.boutonCarte = v; ns.majBoutonCarte() end)
  caseACocher(panneau, L.OPT_NOTIFS, -110,
    function() return ns.options.notifs end,
    function(v) ns.options.notifs = v end)
  caseACocher(panneau, L.OPT_SOUND, -140,
    function() return ns.options.son end,
    function(v) ns.options.son = v end)
  caseACocher(panneau, L.OPT_ALBUM, -170,
    function() return ns.options.album end,
    function(v) ns.options.album = v end)
  caseACocher(panneau, L.OPT_CAMP, -200,
    function() return ns.options.veillee end,
    function(v) ns.options.veillee = v end)

  -- Style des fenêtres (un /reload est proposé : le style est lu à la création).
  local titreStyle = panneau:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  titreStyle:SetPoint("TOPLEFT", 16, -245)
  titreStyle:SetText(L.OPT_STYLE)
  ns.choixStyle(panneau, -265, function(cle) ns.choisirTheme(cle) end)

  -- Revoir l'assistant de bienvenue.
  local revoir = CreateFrame("Button", nil, panneau, "UIPanelButtonTemplate")
  revoir:SetSize(220, 24)
  revoir:SetPoint("TOPLEFT", 16, -370)
  revoir:SetText(L.OPT_WELCOME)
  revoir:SetScript("OnClick", function() if ns.bienvenue then ns.bienvenue.ouvrir() end end)

  -- Signaler un bug : rapport tout prêt à copier.
  local bug = CreateFrame("Button", nil, panneau, "UIPanelButtonTemplate")
  bug:SetSize(220, 24)
  bug:SetPoint("LEFT", revoir, "RIGHT", 10, 0)
  bug:SetText(L.BUG_BUTTON)
  bug:SetScript("OnClick", function() ns.rapport.ouvrir() end)

  -- Mode découverte : cacher ce qui gâche la découverte (tout est réversible).
  local titreDecouverte = panneau:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  titreDecouverte:SetPoint("TOPLEFT", 16, -415)
  titreDecouverte:SetText(L.OPT_DISCOVERY)
  local aideDecouverte = panneau:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  aideDecouverte:SetPoint("TOPLEFT", 16, -433)
  aideDecouverte:SetWidth(560)
  aideDecouverte:SetJustifyH("LEFT")
  aideDecouverte:SetText(L.OPT_DISCOVERY_HELP)
  caseACocher(panneau, L.OPT_DISC_TOOLTIPS, -455,
    function() return ns.decouverte.actif("infobulles") end,
    function(v) ns.decouverte.regler("infobulles", v) end)
  caseACocher(panneau, L.OPT_DISC_MINIMAP, -485,
    function() return ns.decouverte.actif("minicarte") end,
    function(v) ns.decouverte.regler("minicarte", v) end)

  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    categorie = Settings.RegisterCanvasLayoutCategory(panneau, panneau.name)
    Settings.RegisterAddOnCategory(categorie)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panneau)
  end
end

function ns.ouvrirOptions()
  if categorie and Settings and Settings.OpenToCategory then
    Settings.OpenToCategory(categorie.GetID and categorie:GetID() or categorie.ID)
  elseif InterfaceOptionsFrame_OpenToCategory and panneau then
    -- Ancienne API : le premier appel n'ouvre parfois que le menu, d'où le doublon.
    InterfaceOptionsFrame_OpenToCategory(panneau)
    InterfaceOptionsFrame_OpenToCategory(panneau)
  end
end
