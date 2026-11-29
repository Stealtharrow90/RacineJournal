-- Styles des fenêtres : Classique (style du jeu), Sombre épuré, Parchemin.
-- Chaque style donne le cadre (modèle du jeu ou fond et bordure), la couleur du texte,
-- et une table de correspondance des couleurs du texte (|cAARRGGBB) : sur le parchemin,
-- les couleurs pensées pour un fond sombre seraient illisibles.
-- Le style est lu à la création d'une fenêtre : en changer demande un /reload.
local _, ns = ...
local L = ns.L

local BLANC = "Interface\\Buttons\\WHITE8X8"

local THEMES = {
  classique = {
    nom = L.THEME_CLASSIC, description = L.THEME_CLASSIC_DESC,
    modele = "BasicFrameTemplateWithInset",
    fond = { bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
             edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 16,
             insets = { left = 4, right = 4, top = 4, bottom = 4 } },
    couleurFond = { 1, 1, 1, 1 }, couleurBord = { 1, 1, 1, 1 },
    texte = { 1, 1, 1 }, titre = { 1, 0.82, 0 }, trait = { 1, 0.82, 0, 0.35 },
    apercu = { 0.1, 0.1, 0.12 },
  },
  sombre = {
    nom = L.THEME_DARK, description = L.THEME_DARK_DESC,
    fond = { bgFile = BLANC, edgeFile = BLANC, edgeSize = 1,
             insets = { left = 1, right = 1, top = 1, bottom = 1 } },
    couleurFond = { 0.05, 0.05, 0.07, 0.95 }, couleurBord = { 0.28, 0.32, 0.4, 1 },
    texte = { 0.9, 0.9, 0.92 }, titre = { 0.45, 0.7, 1 }, trait = { 0.45, 0.7, 1, 0.45 },
    apercu = { 0.05, 0.05, 0.07 },
    couleurs = { ff80c0ff = "ff66aaff" },
    ongletsPlats = true, -- onglets du bas redessinés à plat (ceux du jeu jurent avec ce style)
  },
  parchemin = {
    nom = L.THEME_PARCHMENT, description = L.THEME_PARCHMENT_DESC,
    -- Choisi sur la planche d'essai : page du grimoire (F3) et bordure dorée (B1).
    -- Teinte du fond : { 1, 1, 1 } = image brute ; { 0.42, 0.32, 0.22 } = cuir sombre (C3).
    -- Le fond est une image à part (fondImage), recadrée : la bande de gauche de la page
    -- du grimoire porte un marque-page turquoise et la reliure, sous le texte sinon.
    fond = { edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 32,
             insets = { left = 11, right = 12, top = 12, bottom = 11 } },
    fondImage = "Interface\\Spellbook\\Spellbook-Page-1",
    recadrage = { 0.16, 1, 0.02, 0.8 }, -- gauche, droite, haut, bas ; le bas (ornement sombre) est coupé
    teinte = { 0.96, 0.9, 0.8 }, -- page claire et chaude, comme les textes de quêtes du jeu
    -- Sous la page, un fond plein « couverture de cuir » : la page a des bords transparents.
    dessous = { 0.24, 0.16, 0.09, 1 },
    couleurFond = { 1, 1, 1, 1 }, couleurBord = { 1, 1, 1, 1 },
    -- Modèle : les textes de quêtes et de livres du jeu (texte presque noir, police des
    -- quêtes, sans ombre) : sur un parchemin clair, c'est ce contraste qui reste lisible.
    texte = { 0.1, 0.07, 0.03 }, titre = { 0.42, 0.16, 0.02 }, trait = { 0.45, 0.3, 0.15, 0.6 },
    police = "QuestFont", -- police des textes de quêtes, un peu plus grande
    -- Couleurs claires non prévues (couleurs de classe…) : assombries automatiquement.
    assombrir = 0.42,
    -- Graphique de l'or : zone, grille et courbe du personnage adaptées au papier.
    graphique = { fond = { 0.35, 0.22, 0.08, 0.12 }, grille = { 0.3, 0.2, 0.1, 0.25 }, perso = { 0.6, 0.38, 0.02 } },
    -- Ombre des lettres : aucune (le noir du jeu salit le texte, une ombre claire gêne).
    ombre = { 0, 0, 0, 0 },
    -- Titre de la fenêtre : doré clair avec ombre sombre, sur le haut foncé de la page.
    titreFenetre = { 1, 0.86, 0.55 },
    apercu = { 0.8, 0.68, 0.48 },
    bordEpais = true, -- bordure de 32 : titre, croix et contenu décalés vers l'intérieur
    marge = 8,
    -- Couleurs pensées pour un fond sombre → versions foncées lisibles sur le papier.
    couleurs = {
      ff80c0ff = "ff7a2e00", -- titres de section (bleu clair → brun rouge)
      ffffd100 = "ff6b3a00", -- doré (brun ocre : l'ocre moyen était trop clair)
      ff999999 = "ff3d2e1d", -- gris (presque la couleur du texte, en plus brun)
      ffbbbbbb = "ff35281a", -- gris clair
      ff40ff40 = "ff1f6a1f", -- vert
      ffff4040 = "ffa01010", -- rouge
      ffff8040 = "ffa04000", -- orange
      ff4d99ff = "ff1f4f8f", -- bleu du compte
      ffc0a0ff = "ff5a2f8f", -- violet (sorts)
      ffff80ff = "ff8f2f7a", -- rose (talents)
      ffffb060 = "ff8a4a00", -- orange clair (métiers)
    },
  },
}
ns.THEMES_ORDRE = { "parchemin", "classique", "sombre" } -- le Parchemin, style de base, en premier
ns.THEMES = THEMES

-- Style actif (et sa clé).
function ns.theme()
  local cle = ns.options and ns.options.theme
  if not THEMES[cle] then cle = "parchemin" end -- style de base
  return THEMES[cle], cle
end

-- Assombrit une couleur claire (luminosité perçue au-dessus de 0,5) pour un fond clair.
-- Renvoie r, g, b (0 à 1).
function ns.assombrirCouleur(r, g, b)
  local t = ns.theme()
  if not t.assombrir then return r, g, b end
  if 0.299 * r + 0.587 * g + 0.114 * b > 0.5 then
    return r * t.assombrir, g * t.assombrir, b * t.assombrir
  end
  return r, g, b
end

-- Adapte les couleurs d'un texte au style actif : table de correspondance d'abord, puis
-- assombrissement automatique des autres couleurs claires (couleurs de classe…).
function ns.recolorer(texte)
  local t = ns.theme()
  if not t.couleurs or type(texte) ~= "string" then return texte end
  return (texte:gsub("|c(%x%x)(%x%x)(%x%x)(%x%x)", function(a, rr, gg, bb)
    local code = (a .. rr .. gg .. bb):lower()
    local nouvelle = t.couleurs[code]
    if nouvelle then return "|c" .. nouvelle end
    if t.assombrir then
      local r, g, b = ns.assombrirCouleur(tonumber(rr, 16) / 255, tonumber(gg, 16) / 255, tonumber(bb, 16) / 255)
      return string.format("|c%s%02x%02x%02x", a, math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
    end
  end))
end

-- Couleur du texte courant du style, pour un FontString.
function ns.teinterTexte(fontString)
  local t = ns.theme()
  if not (fontString and fontString.SetTextColor) then return end
  fontString:SetTextColor(t.texte[1], t.texte[2], t.texte[3])
  -- Ombre des lettres adaptée au fond (crème légère sur le parchemin).
  if t.ombre and fontString.SetShadowColor then
    fontString:SetShadowColor(t.ombre[1], t.ombre[2], t.ombre[3], t.ombre[4])
  end
end

-- Habille un cadre (BackdropTemplate) au style actif : bordure, fond plein dessous,
-- image de fond recadrée et teintée. petit = bordure fine (petites fenêtres : la bordure
-- épaisse y mangerait toute la place).
function ns.habiller(f, petit)
  local t = ns.theme()
  local fond = t.fond
  if petit and (fond.edgeSize or 0) > 16 then
    fond = { bgFile = fond.bgFile, edgeFile = fond.edgeFile, edgeSize = 16,
      insets = { left = 5, right = 5, top = 5, bottom = 5 } }
  end
  if f.SetBackdrop then
    f:SetBackdrop(fond)
    f:SetBackdropColor(t.couleurFond[1], t.couleurFond[2], t.couleurFond[3], t.couleurFond[4])
    f:SetBackdropBorderColor(t.couleurBord[1], t.couleurBord[2], t.couleurBord[3], t.couleurBord[4])
  end
  -- Fond en image séparée, recadrée et teintée, sous la bordure.
  if t.fondImage then
    local i = fond.insets
    -- Fond plein dessous : rien du monde ne doit transparaître par les bords de la page.
    if t.dessous then
      local dessous = f:CreateTexture(nil, "BACKGROUND", nil, -8)
      dessous:SetPoint("TOPLEFT", i.left, -i.top)
      dessous:SetPoint("BOTTOMRIGHT", -i.right, i.bottom)
      dessous:SetColorTexture(t.dessous[1], t.dessous[2], t.dessous[3], t.dessous[4])
    end
    local image = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    image:SetPoint("TOPLEFT", i.left, -i.top)
    image:SetPoint("BOTTOMRIGHT", -i.right, i.bottom)
    image:SetTexture(t.fondImage)
    if t.recadrage then image:SetTexCoord(t.recadrage[1], t.recadrage[2], t.recadrage[3], t.recadrage[4]) end
    if t.teinte then image:SetVertexColor(t.teinte[1], t.teinte[2], t.teinte[3]) end
    f.fondImage = image
  end
end

-- Crée une fenêtre au style actif : modèle du jeu (Classique) ou fond et bordure.
-- Renvoie le cadre, avec f.titre (FontString du titre) et un bouton de fermeture.
function ns.creerCadre(nom, parent)
  local t = ns.theme()
  local f
  if t.modele then
    local ok, cadre = pcall(CreateFrame, "Frame", nom, parent or UIParent, t.modele)
    if ok and cadre then f = cadre end
  end
  if not f then
    f = CreateFrame("Frame", nom, parent or UIParent, "BackdropTemplate")
    ns.habiller(f)
    -- Bordure épaisse (dorée, 32) : la croix et le titre passent à l'intérieur du cadre.
    local retrait = t.bordEpais and 8 or 0
    local fermer = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    fermer:SetPoint("TOPRIGHT", -retrait, -retrait)
    -- Bandeau de titre : une fine ligne de la couleur du style sous le titre.
    local bandeau = f:CreateTexture(nil, "ARTWORK")
    bandeau:SetHeight(1)
    bandeau:SetPoint("TOPLEFT", 8 + retrait, -24 - retrait / 2)
    bandeau:SetPoint("TOPRIGHT", -8 - retrait, -24 - retrait / 2)
    bandeau:SetColorTexture(t.trait[1], t.trait[2], t.trait[3], t.trait[4])
  end
  local titre = f.TitleText
  if not titre then
    titre = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titre:SetPoint("TOP", 0, t.bordEpais and -17 or -8)
    if t.ombre and not t.titreFenetre then titre:SetShadowColor(t.ombre[1], t.ombre[2], t.ombre[3], t.ombre[4]) end
    local c = t.titreFenetre or t.titre
    titre:SetTextColor(c[1], c[2], c[3])
  end
  f.titre = titre
  return f
end

-- Change de style ; propose un /reload si des fenêtres existent déjà.
function ns.choisirTheme(cle, sansRecharger)
  if not THEMES[cle] or not ns.options then return end
  local avant = ns.options.theme or "parchemin"
  ns.options.theme = cle
  if sansRecharger or avant == cle then return end
  if StaticPopupDialogs and StaticPopup_Show and ReloadUI then
    StaticPopupDialogs.RACINEJOURNAL_RECHARGER = StaticPopupDialogs.RACINEJOURNAL_RECHARGER or {
      text = L.THEME_RELOAD, button1 = L.THEME_RELOAD_NOW, button2 = L.THEME_RELOAD_LATER,
      OnAccept = function() ReloadUI() end, timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopup_Show("RACINEJOURNAL_RECHARGER")
  end
end

-- Police du contenu selon le style (Parchemin : police des textes de quêtes).
-- À appeler avant ns.teinterTexte, qui remet la couleur du style.
function ns.policeContenu(fontString)
  local t = ns.theme()
  if t.police and _G[t.police] and fontString and fontString.SetFontObject then
    fontString:SetFontObject(t.police)
  end
end

-- Onglets plats (style Sombre épuré) : on cache les images du modèle du jeu et on
-- dessine un fond uni, une bordure fine et un trait d'accent sur l'onglet actif.
-- À rappeler après chaque PanelTemplates_SetTab, qui réaffiche les images du jeu.
function ns.styliserOnglets(onglets, actif)
  local t = ns.theme()
  if not t.ongletsPlats or type(onglets) ~= "table" then return end
  for i, b in ipairs(onglets) do
    if type(b.racinePlat) ~= "table" then -- première fois : créer nos textures
      b.racinePlat = {
        bord = b:CreateTexture(nil, "BACKGROUND", nil, -2),
        fond = b:CreateTexture(nil, "BACKGROUND", nil, -1),
        accent = b:CreateTexture(nil, "ARTWORK"),
      }
      local p = b.racinePlat
      p.bord:SetPoint("TOPLEFT", 4, -2)
      p.bord:SetPoint("BOTTOMRIGHT", -4, 4)
      p.fond:SetPoint("TOPLEFT", p.bord, "TOPLEFT", 1, -1)
      p.fond:SetPoint("BOTTOMRIGHT", p.bord, "BOTTOMRIGHT", -1, 1)
      p.accent:SetHeight(2)
      p.accent:SetPoint("TOPLEFT", p.bord, "TOPLEFT", 0, 0)
      p.accent:SetPoint("TOPRIGHT", p.bord, "TOPRIGHT", 0, 0)
      p.bord.racine, p.fond.racine, p.accent.racine = true, true, true
      if b.SetHighlightTexture then b:SetHighlightTexture("Interface\Buttons\WHITE8X8", "ADD") end
      local h = b.GetHighlightTexture and b:GetHighlightTexture()
      if h then h:SetVertexColor(1, 1, 1, 0.06); h.racine = true end
    end
    -- Cacher les images du jeu (tout sauf nos textures et le texte).
    for _, r in ipairs({ b:GetRegions() }) do
      if r.GetObjectType and r:GetObjectType() == "Texture" and not r.racine then r:SetAlpha(0) end
    end
    local p, estActif = b.racinePlat, i == actif
    p.bord:SetColorTexture(t.couleurBord[1], t.couleurBord[2], t.couleurBord[3], 1)
    if estActif then
      p.fond:SetColorTexture(0.1, 0.14, 0.22, 1)
      p.accent:SetColorTexture(t.titre[1], t.titre[2], t.titre[3], 1)
      p.accent:Show()
    else
      p.fond:SetColorTexture(t.couleurFond[1], t.couleurFond[2], t.couleurFond[3], 1)
      p.accent:Hide()
    end
    local texte = b.GetFontString and b:GetFontString()
    if texte then
      if estActif then texte:SetTextColor(t.titre[1], t.titre[2], t.titre[3])
      else texte:SetTextColor(0.75, 0.75, 0.8) end
    end
  end
end
