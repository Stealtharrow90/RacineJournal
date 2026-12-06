-- Hôtel de vente : relevé de nos enchères et ventes.
-- Limite du jeu : la liste de nos enchères n'est lisible que devant l'hôtel de vente.
-- On la photographie à chaque visite (onglet « Enchères » ouvert), puis on la complète
-- avec les messages « Un acheteur a été trouvé… » reçus pendant qu'on joue.
-- Les ventes faites hors ligne ne sont connues que par le courrier (HasNewMail).
local _, ns = ...
local L = ns.L

local E = {}
ns.encheres = E

local MAX_VENTES = 50
local DUREE_MAX = { 30 * 60, 2 * 3600, 8 * 3600, 24 * 3600 } -- catégories 1 à 4 de l'API classique

local function nomDuLien(lien)
  local nom = lien and lien:match("%[(.-)%]")
  if nom ~= "" then return nom end
end

-- Nom d'un objet par son numéro ; nil s'il n'est pas encore chargé (le jeu le charge alors).
local function nomObjet(id)
  if not id then return nil end
  local nom = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
    or (GetItemInfo and GetItemInfo(id))
  if not nom and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  return nom
end

-- Complète les noms manquants du relevé ; renvoie true s'il en manque encore.
local function completerNoms(liste)
  local manque = false
  for _, a in ipairs(liste or {}) do
    if not a.nom then
      a.nom = nomObjet(a.id)
      if not a.nom then manque = true end
    end
  end
  return manque
end

-- API moderne (C_AuctionHouse) : le lien de l'objet peut manquer, pas son numéro.
local function lireModerne()
  local liste = {}
  for _, a in ipairs(C_AuctionHouse.GetOwnedAuctions() or {}) do
    local id = a.itemKey and a.itemKey.itemID
    table.insert(liste, {
      id = id,
      nom = nomDuLien(a.itemLink) or nomObjet(id),
      quantite = a.quantity or 1,
      prix = (a.buyoutAmount and a.buyoutAmount > 0) and a.buyoutAmount or a.bidAmount or 0,
      vendu = a.status == 1,
      fin = a.timeLeftSeconds and (time() + a.timeLeftSeconds),
    })
  end
  return liste
end

-- API classique (GetAuctionItemInfo "owner").
local function lireClassique()
  local liste = {}
  for i = 1, GetNumAuctionItems("owner") or 0 do
    local nom, _, quantite, _, _, _, _, mise, _, rachat, _, _, _, _, _, statut = GetAuctionItemInfo("owner", i)
    if nom then
      local categorie = GetAuctionItemTimeLeft and GetAuctionItemTimeLeft("owner", i)
      table.insert(liste, {
        nom = nom,
        quantite = quantite or 1,
        prix = (rachat and rachat > 0) and rachat or mise or 0,
        vendu = statut == 1,
        fin = categorie and DUREE_MAX[categorie] and (time() + DUREE_MAX[categorie]),
        estimation = true, -- la fin est un maximum, pas une heure exacte
      })
    end
  end
  return liste
end

-- AUCTION_HOUSE_SHOW : demander la liste au serveur (elle arrive par un événement).
function E.ouverture()
  if C_AuctionHouse and C_AuctionHouse.QueryOwnedAuctions then
    pcall(C_AuctionHouse.QueryOwnedAuctions, {})
  elseif GetOwnerAuctionItems then
    pcall(GetOwnerAuctionItems)
  end
end

-- AUCTION_OWNED_LIST_UPDATE (classique) ou OWNED_AUCTIONS_UPDATED (moderne).
function E.miseAJour()
  local ok, liste
  if C_AuctionHouse and C_AuctionHouse.GetOwnedAuctions then
    ok, liste = pcall(lireModerne)
  elseif GetNumAuctionItems and GetAuctionItemInfo then
    ok, liste = pcall(lireClassique)
  end
  if ok and liste then
    ns.db.encheres = { quand = time(), liste = liste }
    if ns.rafraichir then ns.rafraichir() end
    -- Noms pas encore chargés : nouvel essai une seconde plus tard.
    if completerNoms(liste) and C_Timer and C_Timer.After then
      C_Timer.After(1, function()
        completerNoms(liste)
        if ns.rafraichir then ns.rafraichir() end
      end)
    end
  end
end

-- Transforme un texte du jeu (« … enchère de %s. ») en motif Lua qui capture %s.
local function motif(format)
  if type(format) ~= "string" then return nil end
  local m = format:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
  m = m:gsub("%%%%s", "(.+)")
  return "^" .. m .. "$"
end

-- Motifs des deux messages suivis, calculés une seule fois (au premier message).
local CAS
local function casSuivis()
  CAS = CAS or {
    { motif(ERR_AUCTION_SOLD_S), "vendu" },
    { motif(ERR_AUCTION_EXPIRED_S), "expire" },
  }
  return CAS
end

-- CHAT_MSG_SYSTEM : vente ou expiration pendant qu'on joue.
-- En donjon, en raid, en PvP ou en combat, le jeu peut transmettre le message comme
-- « valeur secrète » (règles de Midnight, reprises par WoW Forever) : un addon ne peut
-- alors ni le lire ni le comparer, sous peine d'erreur. On l'ignore : le relevé fait à
-- la prochaine visite de l'hôtel de vente rattrapera la vente.
function E.messageSysteme(message)
  if issecretvalue and issecretvalue(message) then return end
  if type(message) ~= "string" or message == "" then return end
  local db = ns.db
  for _, cas in ipairs(casSuivis()) do
    local m = cas[1]
    local nom = m and message:match(m)
    if nom then
      db.ventes = db.ventes or {}
      table.insert(db.ventes, { quand = time(), nom = nom, etat = cas[2] })
      while #db.ventes > MAX_VENTES do table.remove(db.ventes, 1) end
      -- Mettre le relevé à jour : vendu → argent au courrier ; expiré → retiré.
      local releve, prix = db.encheres, nil
      for i, a in ipairs(releve and releve.liste or {}) do
        if a.nom == nom and not a.vendu then
          if cas[2] == "vendu" then
            a.vendu, prix = true, a.prix
          else
            table.remove(releve.liste, i)
          end
          break
        end
      end
      if cas[2] == "vendu" then
        local texte = string.format(L.N_SOLD, nom)
        if prix and prix > 0 then texte = texte .. " (" .. ns.orAffiche(prix) .. ")" end
        ns.notifs.ajouter(texte, ns.notifs.ICONES.vente)
      else
        ns.notifs.ajouter(string.format(L.N_EXPIRED, nom), ns.notifs.ICONES.expire)
      end
      if ns.rafraichir then ns.rafraichir() end
      return
    end
  end
end

-- Enchères encore actives d'après le dernier relevé.
-- Renvoie aussi les objets déjà vendus dont l'argent n'est pas encore au courrier.
function E.actives()
  local releve = ns.db.encheres
  local liste, valeur, vendus = {}, 0, {}
  completerNoms(releve and releve.liste)
  for _, a in ipairs(releve and releve.liste or {}) do
    if a.vendu then
      table.insert(vendus, a)
    elseif not a.fin or a.fin > time() then
      table.insert(liste, a)
      valeur = valeur + (a.prix or 0)
    end
  end
  return liste, valeur, releve and releve.quand, vendus
end

local function nomEtQuantite(a)
  local texte = a.nom or "?"
  if a.quantite and a.quantite > 1 then texte = texte .. " ×" .. a.quantite end
  return texte
end

-- Ligne courte pour l'accueil, ou nil si l'hôtel de vente n'a jamais été visité.
function E.resume()
  local liste, valeur, quand, vendus = E.actives()
  if not quand then return nil end
  local texte = string.format(L.AH_SUMMARY, #liste, ns.orAffiche(valeur), ns.duree(time() - quand))
  if #vendus > 0 then
    local gain = 0
    for _, a in ipairs(vendus) do gain = gain + (a.prix or 0) end
    texte = texte .. string.format(L.AH_SUMMARY_SOLD, #vendus, ns.orAffiche(gain))
  end
  return texte
end

-- Contenu de l'onglet « Hôtel de vente ».
function E.texte()
  local l = {}
  local liste, valeur, quand, vendus = E.actives()
  if not quand then
    table.insert(l, L.AH_NEVER)
  else
    table.insert(l, "|cff80c0ff" .. string.format(L.AH_SNAPSHOT, ns.duree(time() - quand)) .. "|r")
    table.insert(l, string.format(L.AH_ACTIVE, #liste, ns.orAffiche(valeur)))
    table.insert(l, " ")
    table.sort(liste, function(a, b) return (a.fin or 0) < (b.fin or 0) end)
    for _, a in ipairs(vendus) do
      local ligne = "• |cff40ff40" .. L.AH_SOLD_MAIL .. "|r " .. nomEtQuantite(a)
      if a.prix and a.prix > 0 then ligne = ligne .. " — " .. ns.orAffiche(a.prix) end
      table.insert(l, ligne)
    end
    for _, a in ipairs(liste) do
      local ligne = "• " .. nomEtQuantite(a) .. " — " .. ns.orAffiche(a.prix or 0)
      if a.fin then
        ligne = ligne .. " |cff999999(" .. string.format(a.estimation and L.AH_LEFT_MAX or L.AH_LEFT,
          ns.duree(a.fin - time())) .. ")|r"
      end
      table.insert(l, ligne)
    end
  end

  local ventes = ns.db.ventes or {}
  if #ventes > 0 then
    table.insert(l, " ")
    table.insert(l, "|cff80c0ff" .. L.AH_RECENT .. "|r")
    for i = #ventes, math.max(1, #ventes - 14), -1 do
      local v = ventes[i]
      local couleur = v.etat == "vendu" and "|cff40ff40" or "|cffff8040"
      table.insert(l, string.format("• %s%s|r %s |cff999999(%s)|r", couleur,
        v.etat == "vendu" and L.AH_SOLD or L.AH_EXPIRED, v.nom, ns.duree(time() - v.quand)))
    end
  end
  table.insert(l, " ")
  table.insert(l, "|cff999999" .. L.AH_NOTE .. "|r")
  return table.concat(l, "\n")
end
