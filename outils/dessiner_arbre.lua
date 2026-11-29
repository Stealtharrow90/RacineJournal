-- Dessine l'icône « arbre avec racines » (64x64) pour Racine Journal.
-- Sortie 1 : TGA 32 bits avec transparence (pour WoW).
-- Sortie 2 : BMP agrandi x4 sur fond sombre (aperçu).
local TAILLE, SUR = 64, 4 -- 4x4 sous-échantillons par pixel (anticrénelage)
local sortieTga, sortieBmp = arg[1], arg[2]

local function distSegment(px, py, ax, ay, bx, by)
  local dx, dy = bx - ax, by - ay
  local t = ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)
  t = math.max(0, math.min(1, t))
  local qx, qy = ax + t * dx, ay + t * dy
  return math.sqrt((px - qx) ^ 2 + (py - qy) ^ 2), t
end

-- Racines : lignes brisées partant du pied du tronc, de plus en plus fines.
local racines = {
  { { 32, 45 }, { 23, 51 }, { 11, 57 } },
  { { 32, 45 }, { 27, 54 }, { 21, 62 } },
  { { 32, 46 }, { 32, 54 }, { 31, 62 } },
  { { 32, 45 }, { 37, 54 }, { 43, 62 } },
  { { 32, 45 }, { 41, 51 }, { 53, 57 } },
}
local function dansRacine(x, y)
  for _, r in ipairs(racines) do
    local total, cumul = 0, {}
    for i = 1, #r - 1 do
      cumul[i] = total
      total = total + math.sqrt((r[i + 1][1] - r[i][1]) ^ 2 + (r[i + 1][2] - r[i][2]) ^ 2)
    end
    for i = 1, #r - 1 do
      local longueur = math.sqrt((r[i + 1][1] - r[i][1]) ^ 2 + (r[i + 1][2] - r[i][2]) ^ 2)
      local d, t = distSegment(x, y, r[i][1], r[i][2], r[i + 1][1], r[i + 1][2])
      local avancement = (cumul[i] + t * longueur) / total
      local epaisseur = 3.4 - 2.2 * avancement
      if d <= epaisseur / 2 then return true end
    end
  end
  return false
end

local feuillage = { { 32, 20, 15 }, { 19, 27, 10 }, { 45, 27, 10 }, { 24, 14, 9 }, { 40, 14, 9 } }

-- Couleur (r, g, b, a entre 0 et 1) du point (x, y), y vers le bas. Du dessus vers le dessous.
local function couleur(x, y)
  -- Feuillage : union de cercles, avec contour sombre, reflet et ombre.
  local sdf = math.huge
  for _, c in ipairs(feuillage) do
    sdf = math.min(sdf, math.sqrt((x - c[1]) ^ 2 + (y - c[2]) ^ 2) - c[3])
  end
  if sdf <= 0 then
    if sdf > -1.6 then return 0.10, 0.32, 0.12, 1 end              -- contour
    if (x - 27) ^ 2 + (y - 13) ^ 2 < 40 then return 0.47, 0.80, 0.33, 1 end -- reflet
    if y > 28 then return 0.18, 0.48, 0.18, 1 end                  -- ombre du bas
    return 0.28, 0.64, 0.24, 1
  end
  -- Tronc : trapèze qui s'élargit vers le bas.
  if y >= 27 and y <= 47 then
    local f = (y - 27) / 20
    local gauche, droite = 29 - 2 * f, 35 + 2 * f
    if x >= gauche and x <= droite then
      if x < gauche + 0.9 or x > droite - 0.9 then return 0.25, 0.15, 0.07, 1 end
      if x > (gauche + droite) / 2 + 0.5 then return 0.36, 0.23, 0.11, 1 end
      return 0.48, 0.31, 0.16, 1
    end
  end
  -- Racines, plus claires que la terre pour bien se voir.
  if y >= 44 and dansRacine(x, y) then return 0.80, 0.62, 0.40, 1 end
  -- Terre : demi-ellipse sous la ligne du sol.
  if y >= 46 and ((x - 32) / 25) ^ 2 + ((y - 46) / 17) ^ 2 <= 1 then
    if y < 47.2 then return 0.30, 0.20, 0.10, 1 end                -- ligne du sol
    return 0.27, 0.17, 0.09, 0.85
  end
  return 0, 0, 0, 0
end

-- Calcul des pixels (couleurs prémultipliées puis moyennées).
local pixels = {}
for py = 0, TAILLE - 1 do
  for px = 0, TAILLE - 1 do
    local r, g, b, a = 0, 0, 0, 0
    for sy = 0, SUR - 1 do
      for sx = 0, SUR - 1 do
        local cr, cg, cb, ca = couleur(px + (sx + 0.5) / SUR, py + (sy + 0.5) / SUR)
        r, g, b, a = r + cr * ca, g + cg * ca, b + cb * ca, a + ca
      end
    end
    local n = SUR * SUR
    a = a / n
    if a > 0 then r, g, b = r / n / a, g / n / a, b / n / a end
    pixels[py * TAILLE + px] = { r, g, b, a }
  end
end

local function octet(v) return string.char(math.max(0, math.min(255, math.floor(v * 255 + 0.5)))) end
local function le16(v) return string.char(v % 256, math.floor(v / 256) % 256) end
local function le32(v) return le16(v % 65536) .. le16(math.floor(v / 65536)) end

-- TGA non compressé, 32 bits, origine en haut à gauche (descripteur 0x28).
local morceaux = { string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0), le16(TAILLE), le16(TAILLE), string.char(32, 0x28) }
for i = 0, TAILLE * TAILLE - 1 do
  local p = pixels[i]
  morceaux[#morceaux + 1] = octet(p[3]) .. octet(p[2]) .. octet(p[1]) .. octet(p[4])
end
local f = assert(io.open(sortieTga, "wb")); f:write(table.concat(morceaux)); f:close()

-- Aperçu BMP 24 bits, agrandi x4, sur un fond façon mini-carte.
local ECH = 4
local L = TAILLE * ECH
local lignes = {}
for y = L - 1, 0, -1 do -- BMP : de bas en haut
  local ligne = {}
  for x = 0, L - 1 do
    local p = pixels[math.floor(y / ECH) * TAILLE + math.floor(x / ECH)]
    local fr, fg, fb = 0.16, 0.18, 0.14
    local r = p[1] * p[4] + fr * (1 - p[4])
    local g = p[2] * p[4] + fg * (1 - p[4])
    local b = p[3] * p[4] + fb * (1 - p[4])
    ligne[#ligne + 1] = octet(b) .. octet(g) .. octet(r)
  end
  lignes[#lignes + 1] = table.concat(ligne)
end
local donnees = table.concat(lignes)
local entete = "BM" .. le32(54 + #donnees) .. le32(0) .. le32(54)
  .. le32(40) .. le32(L) .. le32(L) .. le16(1) .. le16(24) .. le32(0) .. le32(#donnees)
  .. le32(2835) .. le32(2835) .. le32(0) .. le32(0)
f = assert(io.open(sortieBmp, "wb")); f:write(entete .. donnees); f:close()
print("icône écrite")
