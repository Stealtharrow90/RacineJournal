-- Notes et pense-bêtes : texte libre (objets cliquables par Maj+clic, position actuelle),
-- case à cocher pour les pense-bêtes, et rappel facultatif au bon moment (connexion,
-- zone, niveau, hôtel de vente, boîte aux lettres, marchand, maître de classe), qui
-- passe par les nouveautés (fenêtre surgissante, halo, accueil).
-- Notes du personnage dans db.notes ; notes communes dans RacineJournalCompte.notes.
local _, ns = ...
local L = ns.L

local N = {}
ns.notes = N

local ICONE = "Interface\\Icons\\INV_Misc_Note_01"
local RAPPELS = { "aucun", "connexion", "zone", "niveau", "encheres", "courrier", "marchand", "maitre" }
local declenchesSession = {} -- un rappel de lieu ne sonne qu'une fois par session

-- Données ------------------------------------------------------------------------

local function listePerso()
  ns.db.notes = ns.db.notes or {}
  return ns.db.notes
end

local function listeCompte()
  if type(RacineJournalCompte) ~= "table" then return {} end
  RacineJournalCompte.notes = RacineJournalCompte.notes or {}
  return RacineJournalCompte.notes
end

-- Toutes les notes visibles par ce personnage, pense-bêtes à faire d'abord, puis les
-- plus récentes.
function N.toutes()
  local l = {}
  for _, n in ipairs(listePerso()) do table.insert(l, n) end
  for _, n in ipairs(listeCompte()) do n.commune = true; table.insert(l, n) end
  table.sort(l, function(a, b)
    local fa, fb = a.pensebete and a.coche, b.pensebete and b.coche
    if fa ~= fb then return not fa end
    return (a.cree or 0) > (b.cree or 0)
  end)
  return l
end

local function retirer(note)
  for _, liste in ipairs({ listePerso(), listeCompte() }) do
    for i = #liste, 1, -1 do
      if liste[i] == note then table.remove(liste, i) end
    end
  end
end

-- Enregistre une note (nouvelle ou modifiée) dans la bonne liste.
function N.enregistrer(note, champs)
  if not note then
    note = { id = tostring(time()) .. tostring(math.random(1000, 9999)), cree = time() }
  else
    retirer(note)
  end
  note.texte = champs.texte
  note.pensebete = champs.pensebete or nil
  if not note.pensebete then note.coche = nil end
  note.rappel = (champs.rappel and champs.rappel ~= "aucun")
    and { type = champs.rappel, valeur = champs.valeur } or nil
  note.commune = nil
  table.insert(champs.commune and listeCompte() or listePerso(), note)
  return note
end

function N.supprimer(note) retirer(note) end

function N.cocher(note, coche)
  note.coche = coche or nil
end

function N.effacerCochees()
  local n = 0
  for _, liste in ipairs({ listePerso(), listeCompte() }) do
    for i = #liste, 1, -1 do
      if liste[i].pensebete and liste[i].coche then table.remove(liste, i); n = n + 1 end
    end
  end
  return n
end

-- Liens d'objets (ou de sorts…) contenus dans un texte, dans l'ordre.
-- Trois formes : couleur classique (|cff1eff00…), couleur de qualité des versions
-- récentes (|cnIQ2:…), ou lien sans couleur (|Hitem:…|h[Nom]|h).
function N.liensDe(texte)
  local liens = {}
  texte = tostring(texte or "")
  -- Parcours dans l'ordre du texte : à chaque pas, le lien (coloré ou nu) qui vient en premier.
  local i = 1
  while i <= #texte do
    local debut, fin = texte:find("|c[^|]*|H.-|h.-|h|r", i)
    local debutNu, finNu = texte:find("|H.-|h.-|h", i)
    if debutNu and (not debut or debutNu < debut) then
      table.insert(liens, texte:sub(debutNu, finNu))
      i = finNu + 1
    elseif debut then
      table.insert(liens, texte:sub(debut, fin))
      i = fin + 1
    else
      break
    end
  end
  return liens
end

-- Rappels -------------------------------------------------------------------------

local function normaliser(zone)
  return (tostring(zone or ""):gsub("%s*%b()$", ""):lower():match("^%s*(.-)%s*$"))
end

-- Premier bout de texte d'une note, sans retour à la ligne, pour un titre court.
-- longueur = nombre de caractères visibles. On avance morceau par morceau : un lien
-- d'objet compte pour son nom et ne se coupe jamais ; un code de couleur ne compte pas ;
-- une lettre accentuée (2 octets ou plus en UTF-8) reste entière.
local function apercu(texte, longueur)
  texte = tostring(texte or ""):gsub("\n", " ")
  longueur = longueur or 60
  local i, visibles, morceaux = 1, 0, {}
  while i <= #texte do
    local _, fin, nom = texte:find("^|c[^|]*|H.-|h%[(.-)%]|h|r", i)
    if not fin then _, fin, nom = texte:find("^|H.-|h%[(.-)%]|h", i) end
    local largeur
    if fin then
      largeur = #nom:gsub("[\128-\191]", "") -- caractères du nom, pas ses octets
    else
      _, fin = texte:find("^|c%x%x%x%x%x%x%x%x", i)
      if not fin then _, fin = texte:find("^|cn[^:|]*:", i) end
      if not fin then _, fin = texte:find("^|r", i) end
      if fin then
        largeur = 0
      else
        -- Une lettre : l'octet de tête, suivi de ses octets de continuation.
        _, fin = texte:find("^[%z\1-\127\192-\255][\128-\191]*", i)
        fin = fin or i
        largeur = 1
      end
    end
    if visibles + largeur > longueur then
      return table.concat(morceaux) .. "|r…"
    end
    table.insert(morceaux, texte:sub(i, fin))
    visibles = visibles + largeur
    i = fin + 1
  end
  return texte
end
N.apercu = apercu -- pour les tests

-- Rappels déjà sonnés pendant la session de jeu. Gardés dans db.session, qui survit à
-- un /reload (sinon chaque /reload refait sonner les rappels de zone) et repart de zéro
-- à chaque connexion.
local function dejaSonnes()
  if ns.db and ns.db.session then
    ns.db.session.rappels = ns.db.session.rappels or {}
    return ns.db.session.rappels
  end
  return declenchesSession
end

-- Personnage connecté, pour les rappels de niveau des notes communes au compte.
local function clePerso()
  return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
end

-- Un événement du jeu (type de rappel, valeur) : sonne les notes concernées.
function N.declencher(typeRappel, valeur)
  if not ns.db then return end
  local sonnes = dejaSonnes()
  for _, note in ipairs(N.toutes()) do
    local r = note.rappel
    if r and r.type == typeRappel and not (note.pensebete and note.coche) then
      local sonne
      if typeRappel == "zone" then
        sonne = normaliser(valeur) ~= "" and normaliser(valeur) == normaliser(r.valeur)
      elseif typeRappel == "niveau" then
        -- Une fois par personnage : une note commune doit sonner sur chacun d'eux.
        -- (r.fait = ancien format, une seule fois pour tout le compte.)
        r.faits = r.faits or {}
        local dejaFait = r.fait or r.faits[clePerso()]
        sonne = tonumber(valeur) and tonumber(r.valeur) and tonumber(valeur) >= tonumber(r.valeur) and not dejaFait
        if sonne then r.faits[clePerso()] = true end
      else
        sonne = true
      end
      local cle = note.id .. ":" .. typeRappel
      if sonne and (typeRappel == "niveau" or not sonnes[cle]) then
        sonnes[cle] = true
        ns.notifs.ajouter(L.NOTE_REMINDER .. " " .. apercu(note.texte, 80), ICONE, "note" .. note.id)
      end
    end
  end
end

-- Texte court d'un rappel, pour la liste.
local function libelleRappel(r)
  if not r then return nil end
  if r.type == "zone" then return string.format(L.NOTE_WHEN_ZONE, r.valeur or "?") end
  if r.type == "niveau" then return string.format(L.NOTE_WHEN_LEVEL, r.valeur or "?") end
  return L["NOTE_WHEN_" .. r.type:upper()]
end

-- Ligne de l'accueil : pense-bêtes à faire.
function N.resumeAccueil()
  local afaire = {}
  for _, note in ipairs(N.toutes()) do
    if note.pensebete and not note.coche then table.insert(afaire, apercu(note.texte, 30)) end
  end
  if #afaire == 0 then return nil end
  local premiers = {}
  for i = 1, math.min(3, #afaire) do premiers[i] = afaire[i] end
  local texte = table.concat(premiers, " · ")
  if #afaire > 3 then texte = string.format(L.RECAP_MORE, texte, #afaire - 3) end
  return "|T" .. ICONE .. ":16:16:0:0|t " .. string.format(L.NOTE_HOME, #afaire, texte)
end

-- Position actuelle : « Zone (45.2, 67.8) », ou la zone seule si les coordonnées manquent.
function N.position()
  local zone = (GetZoneText and GetZoneText() or ""):gsub("%s*%b()$", "")
  if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
    local carte = C_Map.GetBestMapForUnit("player")
    local pos = carte and C_Map.GetPlayerMapPosition(carte, "player")
    if pos and pos.GetXY then
      local x, y = pos:GetXY()
      if x and y and (x > 0 or y > 0) then
        return string.format("%s (%.1f, %.1f)", zone, x * 100, y * 100)
      end
    end
  end
  return zone
end

-- Éditeur ---------------------------------------------------------------------------

local editeur

local function creerEditeur()
  local e = ns.creerCadre("RacineJournalNoteEditeur")
  -- Hauteur : contenu jusqu'à la 4e rangée de rappels (~390) + boutons (~50) + marge du
  -- cadre (Parchemin), sinon la dernière rangée touche les boutons.
  e:SetSize(480, 450 + (ns.theme().marge or 0))
  e:SetPoint("CENTER", 0, 60)
  e:SetFrameStrata("FULLSCREEN_DIALOG")
  e:SetClampedToScreen(true)
  e:SetMovable(true)
  e:EnableMouse(true)
  e:RegisterForDrag("LeftButton")
  e:SetScript("OnDragStart", e.StartMoving)
  e:SetScript("OnDragStop", e.StopMovingOrSizing)
  if UISpecialFrames then table.insert(UISpecialFrames, "RacineJournalNoteEditeur") end
  local marge = ns.theme().marge or 0

  local aide = e:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  aide:SetPoint("TOPLEFT", 20 + marge, -34 - marge / 2)
  aide:SetText(L.NOTE_EDIT_HELP)
  ns.teinterTexte(aide)

  -- Zone de texte sur plusieurs lignes, avec un fond léger pour la repérer.
  local defil = CreateFrame("ScrollFrame", "RacineJournalNoteDefil", e, "UIPanelScrollFrameTemplate")
  defil:SetPoint("TOPLEFT", 22 + marge, -52 - marge / 2)
  defil:SetSize(410 - 2 * marge, 110)
  local fond = e:CreateTexture(nil, "ARTWORK")
  fond:SetPoint("TOPLEFT", defil, "TOPLEFT", -4, 4)
  fond:SetPoint("BOTTOMRIGHT", defil, "BOTTOMRIGHT", 4, -4)
  local c = ns.theme().trait
  fond:SetColorTexture(c[1], c[2], c[3], 0.15)
  e.saisie = CreateFrame("EditBox", nil, defil)
  e.saisie:SetMultiLine(true)
  e.saisie:SetAutoFocus(false)
  e.saisie:SetFontObject(ChatFontNormal or "GameFontHighlight")
  e.saisie:SetWidth(400 - 2 * marge)
  e.saisie:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e.saisie:SetScript("OnTextChanged", function(self)
    if not e.objets then return end
    local liens = N.liensDe(self:GetText())
    e.objets.texte:SetText(#liens > 0 and (L.NOTE_ITEMS .. " " .. table.concat(liens, " ")) or "")
  end)
  ns.teinterTexte(e.saisie)
  defil:SetScrollChild(e.saisie)
  defil:EnableMouse(true)
  defil:SetScript("OnMouseDown", function() e.saisie:SetFocus() end)

  local position = CreateFrame("Button", nil, e, "UIPanelButtonTemplate")
  position:SetSize(130, 22)
  position:SetPoint("TOPLEFT", 20 + marge, -172 - marge / 2)
  position:SetText(L.NOTE_POSITION)
  position:SetScript("OnClick", function()
    e.saisie:SetFocus()
    e.saisie:Insert((e.saisie:GetText() ~= "" and " " or "") .. N.position())
  end)

  -- « Objets : [Cuir léger] … » : les objets de la note, mis à jour pendant la saisie.
  -- Une zone de saisie du jeu ne montre pas de bulle au survol d'un lien : cette ligne
  -- confirme que le lien est pris et montre la bulle de chaque objet.
  e.objets = CreateFrame("Frame", nil, e)
  e.objets:SetPoint("LEFT", position, "RIGHT", 10, 0)
  e.objets:SetSize(290 - 2 * marge, 20)
  e.objets.texte = e.objets:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  e.objets.texte:SetAllPoints()
  e.objets.texte:SetJustifyH("LEFT")
  if e.objets.texte.SetWordWrap then e.objets.texte:SetWordWrap(false) end
  ns.teinterTexte(e.objets.texte)
  if e.objets.SetHyperlinksEnabled then
    e.objets:SetHyperlinksEnabled(true)
    e.objets:SetScript("OnHyperlinkEnter", function(self, lien)
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
      pcall(GameTooltip.SetHyperlink, GameTooltip, lien)
      GameTooltip:Show()
    end)
    e.objets:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
  end

  local y = -202 - marge / 2
  e.casePensebete = ns.caseACocher(e, L.NOTE_CHECKLIST, y, function() return e.pensebete end,
    function(v) e.pensebete = v end)
  e.caseCommune = ns.caseACocher(e, L.NOTE_SHARED, y - 26, function() return e.commune end,
    function(v) e.commune = v end)
  for _, caseOption in ipairs({ e.casePensebete, e.caseCommune }) do
    caseOption:ClearAllPoints()
    ns.teinterTexte(caseOption.etiquette)
  end
  e.casePensebete:SetPoint("TOPLEFT", 16 + marge, y)
  e.caseCommune:SetPoint("TOPLEFT", 16 + marge, y - 26)

  -- Rappel : huit choix en deux colonnes, comme des boutons radio.
  local titreRappel = e:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  titreRappel:SetPoint("TOPLEFT", 20 + marge, y - 62)
  titreRappel:SetText(L.NOTE_REMINDER_TITLE)
  local ct = ns.theme().titre
  titreRappel:SetTextColor(ct[1], ct[2], ct[3])
  e.valeur = CreateFrame("EditBox", nil, e, "InputBoxTemplate")
  e.valeur:SetSize(170, 20)
  e.valeur:SetPoint("LEFT", titreRappel, "RIGHT", 16, 0)
  e.valeur:SetAutoFocus(false)
  e.valeur:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e.radios = {}
  for i, cle in ipairs(RAPPELS) do
    local col, ligne = (i - 1) % 2, math.floor((i - 1) / 2)
    local r = ns.caseACocher(e, L["NOTE_R_" .. cle:upper()], 0, function() return e.rappel == cle end, function() end)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 16 + marge + col * 210, y - 82 - ligne * 26)
    ns.teinterTexte(r.etiquette)
    r.cle = cle
    r:SetScript("OnClick", function()
      e.rappel = cle
      for _, autre in ipairs(e.radios) do autre:SetChecked(autre.cle == cle) end
      -- Zone : la zone actuelle par défaut ; niveau : le prochain niveau.
      if cle == "zone" and e.valeur:GetText() == "" then e.valeur:SetText((N.position():gsub("%s*%b()$", ""))) end
      if cle == "niveau" and not tonumber(e.valeur:GetText()) then e.valeur:SetText(UnitLevel("player") + 1) end
      if cle == "zone" or cle == "niveau" then e.valeur:Show() else e.valeur:Hide() end
    end)
    e.radios[i] = r
  end

  local function bouton(texte, ancre, x, action)
    local b = CreateFrame("Button", nil, e, "UIPanelButtonTemplate")
    b:SetSize(120, 24)
    b:SetPoint(ancre, x, 14 + marge / 2)
    b:SetText(texte)
    b:SetScript("OnClick", action)
    return b
  end
  e.supprimer = bouton(L.NOTE_DELETE, "BOTTOMLEFT", 16 + marge, function()
    if e.note then N.supprimer(e.note) end
    e:Hide()
    if ns.rafraichir then ns.rafraichir() end
  end)
  bouton(L.NOTE_CANCEL, "BOTTOMRIGHT", -142 - marge, function() e:Hide() end)
  bouton(L.NOTE_SAVE, "BOTTOMRIGHT", -16 - marge, function()
    local texte = tostring(e.saisie:GetText() or ""):match("^%s*(.-)%s*$")
    if texte == "" then
      if UIErrorsFrame then UIErrorsFrame:AddMessage(L.NOTE_EMPTY_ERROR, 1, 0.2, 0.2) end
      return
    end
    N.enregistrer(e.note, { texte = texte, pensebete = e.pensebete, commune = e.commune,
      rappel = e.rappel, valeur = tostring(e.valeur:GetText() or ""):match("^%s*(.-)%s*$") })
    e:Hide()
    if ns.rafraichir then ns.rafraichir() end
  end)

  -- Maj+clic sur un objet (sacs, bulle, butin…) pendant la saisie : le lien entre dans la note.
  -- Le jeu appelle une fonction qui colle le lien dans une zone de saisie active (le chat…).
  -- On ne la remplace pas (remplacer une fonction de Blizzard « contamine » son code
  -- sécurisé et peut faire bloquer des actions en combat, l'addon étant désigné coupable) :
  -- on s'accroche après elle (hooksecurefunc), sans rien changer à ce qu'elle fait.
  -- Deux noms selon la version du jeu : ChatEdit_InsertLink et ChatFrameUtil.InsertLink ;
  -- l'un peut appeler l'autre, d'où le filtre contre un double collage dans la même image.
  local dernierLien, dernierInstant
  local function noteActive() return e:IsShown() and e.saisie:HasFocus() end
  local function apresInsertion(lien)
    if type(lien) ~= "string" or not noteActive() then return end
    local instant = GetTime and GetTime() or 0
    if lien == dernierLien and instant == dernierInstant then return end
    dernierLien, dernierInstant = lien, instant
    -- Maj+clic juste après un mot : sans espace, l'objet se collerait au texte
    -- (« partir[Flèche] »). On en ajoute une si le caractère d'avant n'en est pas une.
    local curseur = e.saisie.GetCursorPosition and e.saisie:GetCursorPosition() or 0
    local avant = curseur > 0 and (e.saisie:GetText() or ""):sub(curseur, curseur) or ""
    if avant ~= "" and avant ~= " " and avant ~= "\n" then e.saisie:Insert(" ") end
    e.saisie:Insert(lien)
  end
  if hooksecurefunc then
    if type(_G.ChatEdit_InsertLink) == "function" then hooksecurefunc("ChatEdit_InsertLink", apresInsertion) end
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil.InsertLink) == "function" then
      hooksecurefunc(ChatFrameUtil, "InsertLink", apresInsertion)
    end
    -- La fonction du jeu répond « non collé » (aucun chat ouvert) : pour une pile, le jeu
    -- ouvre alors « scinder la pile ». Pendant la saisie d'une note, on la referme aussitôt.
    local function fermerScinder()
      if noteActive() and StackSplitFrame and StackSplitFrame.Hide then StackSplitFrame:Hide() end
    end
    if StackSplitFrame and type(StackSplitFrame.OpenStackSplitFrame) == "function" then
      hooksecurefunc(StackSplitFrame, "OpenStackSplitFrame", fermerScinder)
    elseif type(_G.OpenStackSplitFrame) == "function" then
      hooksecurefunc("OpenStackSplitFrame", fermerScinder)
    end
  end
  e:Hide()
  return e
end

-- Ouvre l'éditeur sur une note existante, ou vide pour une nouvelle.
function N.editer(note)
  editeur = editeur or creerEditeur()
  editeur.note = note
  editeur.titre:SetText(note and L.NOTE_EDIT_TITLE or L.NOTE_NEW_TITLE)
  editeur.saisie:SetText(note and note.texte or "")
  editeur.pensebete = note and note.pensebete or false
  editeur.commune = note and note.commune or false
  editeur.rappel = note and note.rappel and note.rappel.type or "aucun"
  editeur.valeur:SetText(note and note.rappel and note.rappel.valeur or "")
  editeur.casePensebete:SetChecked(editeur.pensebete)
  editeur.caseCommune:SetChecked(editeur.commune)
  for _, r in ipairs(editeur.radios) do r:SetChecked(r.cle == editeur.rappel) end
  if editeur.rappel == "zone" or editeur.rappel == "niveau" then editeur.valeur:Show() else editeur.valeur:Hide() end
  if note then editeur.supprimer:Show() else editeur.supprimer:Hide() end
  editeur:Show()
  editeur.saisie:SetFocus()
end

-- Vue de l'onglet --------------------------------------------------------------------

local vue
local lignes = {} -- lignes réutilisées d'un affichage à l'autre

local function ligne(i)
  local l = lignes[i]
  if l then return l end
  l = CreateFrame("Button", nil, vue.enfant)
  l.case = CreateFrame("CheckButton", nil, l, "UICheckButtonTemplate")
  l.case:SetSize(22, 22)
  l.case:SetPoint("TOPLEFT", 0, 0)
  l.texte = l:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  l.texte:SetJustifyH("LEFT")
  l.detail = l:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  l.detail:SetJustifyH("LEFT")
  l.trait = l:CreateTexture(nil, "ARTWORK")
  l.trait:SetHeight(1)
  l.trait:SetPoint("BOTTOMLEFT", 0, 0)
  l.trait:SetPoint("BOTTOMRIGHT", 0, 0)
  local c = ns.theme().trait
  l.trait:SetColorTexture(c[1], c[2], c[3], 0.4)
  l:SetHighlightTexture("Interface\\Buttons\\WHITE8X8", "ADD")
  local h = l:GetHighlightTexture()
  if h then h:SetVertexColor(1, 1, 1, 0.05) end
  -- Liens d'objets : bulle d'aide au survol.
  if l.SetHyperlinksEnabled then
    l:SetHyperlinksEnabled(true)
    l:SetScript("OnHyperlinkEnter", function(self, lien)
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
      pcall(GameTooltip.SetHyperlink, GameTooltip, lien)
      GameTooltip:Show()
    end)
    l:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
  end
  lignes[i] = l
  return l
end

function N.afficher()
  if not vue then return end
  vue:Show()
  ns.policeContenu(vue.vide)
  local largeur = (vue.defil:GetWidth() or 500) - 4
  vue.enfant:SetWidth(largeur)
  for _, l in ipairs(lignes) do l:Hide() end
  local notes, y = N.toutes(), 0
  if #notes == 0 then vue.vide:Show() else vue.vide:Hide() end
  for i, note in ipairs(notes) do
    local l = ligne(i)
    l:ClearAllPoints()
    l:SetPoint("TOPLEFT", 0, -y)
    l:SetWidth(largeur)
    local decalage = note.pensebete and 26 or 4
    if note.pensebete then
      l.case:Show()
      l.case:SetChecked(note.coche and true or false)
      l.case:SetScript("OnClick", function(self)
        N.cocher(note, self:GetChecked())
        N.afficher()
      end)
    else
      l.case:Hide()
    end
    ns.policeContenu(l.texte)
    ns.teinterTexte(l.texte)
    ns.teinterTexte(l.detail)
    l.texte:ClearAllPoints()
    l.texte:SetPoint("TOPLEFT", decalage, -4)
    l.texte:SetWidth(largeur - decalage - 4)
    local texte = note.texte or ""
    if note.pensebete and note.coche then texte = "|cff999999" .. texte .. "|r" end
    l.texte:SetText(ns.recolorer(texte))
    -- Détail : rappel, note commune, date.
    local details = {}
    local rappel = libelleRappel(note.rappel)
    if rappel then table.insert(details, rappel) end
    if note.commune then table.insert(details, L.NOTE_SHARED_TAG) end
    if note.cree then table.insert(details, ns.dateAffichee(date("%Y-%m-%d", note.cree))) end
    l.detail:ClearAllPoints()
    l.detail:SetPoint("TOPLEFT", l.texte, "BOTTOMLEFT", 0, -2)
    l.detail:SetWidth(largeur - decalage - 4)
    l.detail:SetText(ns.recolorer("|cff999999" .. table.concat(details, " · ") .. "|r"))
    local hauteur = (l.texte:GetStringHeight() or 14) + (l.detail:GetStringHeight() or 10) + 12
    hauteur = math.max(28, hauteur)
    l:SetHeight(hauteur)
    l:SetScript("OnClick", function() N.editer(note) end)
    l:Show()
    y = y + hauteur + 2
  end
  vue.enfant:SetHeight(math.max(10, y))
end

-- Crée la vue de l'onglet Notes dans la fenêtre principale.
function N.creerVue(parent)
  vue = CreateFrame("Frame", nil, parent)
  local nouvelle = CreateFrame("Button", nil, vue, "UIPanelButtonTemplate")
  nouvelle:SetSize(130, 20)
  nouvelle:SetPoint("TOPLEFT", 0, 0)
  nouvelle:SetText(L.NOTE_NEW)
  if nouvelle.SetNormalFontObject then pcall(nouvelle.SetNormalFontObject, nouvelle, "GameFontNormalSmall") end
  nouvelle:SetScript("OnClick", function() N.editer(nil) end)
  local effacer = CreateFrame("Button", nil, vue, "UIPanelButtonTemplate")
  effacer:SetSize(150, 20)
  effacer:SetPoint("LEFT", nouvelle, "RIGHT", 4, 0)
  effacer:SetText(L.NOTE_CLEAR_DONE)
  if effacer.SetNormalFontObject then pcall(effacer.SetNormalFontObject, effacer, "GameFontNormalSmall") end
  effacer:SetScript("OnClick", function() N.effacerCochees(); N.afficher() end)
  local aide = vue:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  aide:SetPoint("LEFT", effacer, "RIGHT", 10, 0)
  aide:SetText(L.NOTE_CLICK_TO_EDIT)
  ns.teinterTexte(aide)

  vue.defil = CreateFrame("ScrollFrame", "RacineJournalNotesDefil", vue, "UIPanelScrollFrameTemplate")
  vue.defil:SetPoint("TOPLEFT", 0, -28)
  vue.defil:SetPoint("BOTTOMRIGHT", -22, 0)
  vue.enfant = CreateFrame("Frame", nil, vue.defil)
  vue.enfant:SetSize(400, 10)
  vue.defil:SetScrollChild(vue.enfant)
  vue.vide = vue:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  vue.vide:SetPoint("TOPLEFT", 0, -36)
  vue.vide:SetPoint("RIGHT", -24, 0)
  vue.vide:SetJustifyH("LEFT")
  vue.vide:SetSpacing(3)
  vue.vide:SetText(L.NOTES_EMPTY)
  ns.teinterTexte(vue.vide)
  vue:Hide()
  return vue
end
