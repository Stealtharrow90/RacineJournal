# Veille des patchs de WoW Forever pour l'addon Racine : Carnet de route.
#
# Lancé chaque jour par une tâche planifiée Windows. Ne modifie jamais l'addon et ne
# publie rien : il prévient et prépare un rapport.
#   1. Lit la version du jeu installée (.build.info, mise à jour par le launcher).
#   2. Si elle a changé : télécharge la doc des fonctions du jeu publiée par
#      Gethe/wow-ui-source (branche forever), et cherche les fonctions utilisées par
#      l'addon (liste lue dans Verif.lua) qui existaient avant et ont disparu.
#   3. Lance les tests hors jeu (outils/test_*.lua).
#   4. Regarde aussi le serveur de test (branche forever_ptr) : si une version plus
#      récente que le jeu y apparaît, fait la même comparaison, en avance.
#   5. Écrit un rapport et affiche une notification si quelque chose a bougé.
#
# Usage manuel : powershell -File surveiller-patch.ps1 [-Forcer]
#   -Forcer : refait l'analyse même si la version du jeu n'a pas changé.

param([switch]$Forcer)
$ErrorActionPreference = 'Stop'

$Jeu      = 'C:\Program Files (x86)\World of Warcraft'
$Addon    = Join-Path $Jeu '_forever_\Interface\AddOns\RacineJournal'
$Dossier  = Join-Path $env:LOCALAPPDATA 'RacineJournal-veille'
$Lua      = Join-Path $env:LOCALAPPDATA 'Programs\lua51\lua5.1.exe'
$Depot    = 'https://github.com/Gethe/wow-ui-source.git'
$Doc      = 'Interface/AddOns/Blizzard_APIDocumentationGenerated'
$Produit  = 'wowf'

New-Item -ItemType Directory -Force $Dossier | Out-Null
$FichierEtat    = Join-Path $Dossier 'etat.json'
$FichierJournal = Join-Path $Dossier 'journal.txt'
$FichierRapport = Join-Path $Dossier 'rapport.txt'

function Write-Journal([string]$texte) {
  Add-Content -Path $FichierJournal -Encoding UTF8 -Value ("{0:yyyy-MM-dd HH:mm} {1}" -f (Get-Date), $texte)
}

# Bulle de notification Windows (visible seulement si la session est ouverte).
function Show-Notification([string]$titre, [string]$texte) {
  try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $icone = New-Object System.Windows.Forms.NotifyIcon
    $icone.Icon = [System.Drawing.SystemIcons]::Information
    $icone.Visible = $true
    $icone.ShowBalloonTip(15000, $titre, $texte, 'Info')
    Start-Sleep -Seconds 16
    $icone.Dispose()
  } catch { Write-Journal "notification impossible : $_" }
}

# Version installée, ex. 1.60.1.71309 : ligne du produit wowf dans .build.info.
function Get-VersionJeu {
  $lignes = Get-Content (Join-Path $Jeu '.build.info')
  $colonnes = $lignes[0].Split('|') | ForEach-Object { $_.Split('!')[0] }
  foreach ($ligne in $lignes | Select-Object -Skip 1) {
    $valeurs = $ligne.Split('|')
    $champs = @{}
    for ($i = 0; $i -lt $colonnes.Count; $i++) { $champs[$colonnes[$i]] = $valeurs[$i] }
    if ($champs['Product'] -eq $Produit) { return $champs['Version'] }
  }
  throw "Produit $Produit introuvable dans .build.info"
}

# Version publiée sur une branche de wow-ui-source : le message du dernier commit est
# de la forme « 1.60.1 (71309) ». Renvoie « 1.60.1.71309 », ou $null.
function Get-VersionBranche([string]$branche) {
  $commit = Invoke-RestMethod -UseBasicParsing -Headers @{ 'User-Agent' = 'veille-addon' } `
    -Uri "https://api.github.com/repos/Gethe/wow-ui-source/commits/$branche"
  if ($commit.commit.message -match '^(\d+\.\d+\.\d+) \((\d+)\)') { return "$($Matches[1]).$($Matches[2])" }
  return $null
}

# Met à jour la copie locale (doc seulement) d'une branche et renvoie ses fonctions,
# sous la forme « Fonction » ou « C_Espace.Fonction ».
function Get-FonctionsDoc([string]$branche) {
  $copie = Join-Path $Dossier "docs-$branche"
  if (-not (Test-Path (Join-Path $copie '.git'))) {
    git clone -q --depth 1 --filter=blob:none --sparse --branch $branche $Depot $copie
    if ($LASTEXITCODE -ne 0) { throw "clonage de $branche impossible" }
    git -C $copie sparse-checkout set $Doc
  } else {
    git -C $copie fetch -q --depth 1 origin $branche
    if ($LASTEXITCODE -ne 0) { throw "mise à jour de $branche impossible" }
    git -C $copie reset -q --hard FETCH_HEAD
  }
  $fonctions = New-Object 'System.Collections.Generic.HashSet[string]'
  foreach ($fichier in Get-ChildItem (Join-Path $copie $Doc) -Filter *.lua) {
    $lignes = Get-Content $fichier.FullName
    $espace = ''
    foreach ($l in $lignes) { if ($l -match '^\s*Namespace = "([^"]+)"') { $espace = $Matches[1]; break } }
    for ($i = 0; $i -lt $lignes.Count - 1; $i++) {
      # Un nom suivi de Type = "Function" ; les autres noms sont des arguments ou des champs.
      # (Le nom est lu avant le second -match, qui remplacerait $Matches.)
      if ($lignes[$i] -match '^\s*Name = "([^"]+)"') {
        $nom = $Matches[1]
        if ($lignes[$i + 1] -notmatch 'Type = "Function"') { continue }
        if ($espace) { $nom = "$espace.$nom" }
        [void]$fonctions.Add($nom)
      }
    }
  }
  return ,$fonctions
}

# Fonctions du jeu dont l'addon a besoin : les chaînes de V.BESOINS dans Verif.lua.
function Get-FonctionsAddon {
  $texte = Get-Content -Raw -Encoding UTF8 (Join-Path $Addon 'Verif.lua')
  # Seulement le tableau V.BESOINS (jusqu'à l'accolade fermante en début de ligne).
  if ($texte -notmatch '(?s)V\.BESOINS = \{(.*?)\n\}') { throw "V.BESOINS introuvable dans Verif.lua" }
  $texte = $Matches[1]
  $noms = [regex]::Matches($texte, '"([A-Za-z_][\w\.\+]*)"') | ForEach-Object { $_.Groups[1].Value } |
    Where-Object { $_ -notmatch '^VERIF_' } | ForEach-Object { $_.Split('+') }
  return $noms | Sort-Object -Unique
}

function Read-Liste([string]$nom) {
  $chemin = Join-Path $Dossier $nom
  $liste = New-Object 'System.Collections.Generic.HashSet[string]'
  if (Test-Path $chemin) { foreach ($l in Get-Content $chemin) { [void]$liste.Add($l) } }
  return ,$liste
}

function Save-Liste([string]$nom, $liste) {
  $liste | Sort-Object | Set-Content -Encoding UTF8 (Join-Path $Dossier $nom)
}

# Compare deux versions de la doc pour les fonctions de l'addon.
function Compare-Fonctions($avant, $apres, $utilisees) {
  [pscustomobject]@{
    Disparues      = @($utilisees | Where-Object { $avant.Contains($_) -and -not $apres.Contains($_) })
    NonVerifiables = @($utilisees | Where-Object { -not $apres.Contains($_) -and -not $avant.Contains($_) })
  }
}

# Lance chaque test hors jeu ; renvoie des lignes « fichier : résultat ».
function Invoke-Tests {
  $resultats = @()
  Push-Location (Join-Path $Addon 'outils')
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8  # les tests écrivent en UTF-8
  try {
    foreach ($test in Get-ChildItem -Filter 'test_*.lua') {
      $sortie = & $Lua $test.Name '..' 2>&1 | Select-Object -Last 1
      $resultats += "{0} : {1}" -f $test.Name, $sortie
    }
  } finally { Pop-Location }
  return $resultats
}

# 1.60.1 -> 16001 (même règle que pour les autres versions classiques du jeu).
function Get-InterfaceAttendue([string]$version) {
  $p = $version.Split('.')
  return [int]$p[0] * 10000 + [int]$p[1] * 100 + [int]$p[2]
}

# --- Programme -------------------------------------------------------------------

try {
  $etat = if (Test-Path $FichierEtat) { Get-Content -Raw $FichierEtat | ConvertFrom-Json } else { $null }
  if (-not $etat) { $etat = [pscustomobject]@{ version = ''; ptr = ''; enAttente = $false } }

  $version = Get-VersionJeu
  $utilisees = Get-FonctionsAddon

  # Serveur de test : une version plus récente que le jeu = patch en approche.
  $ptr = Get-VersionBranche 'forever_ptr'
  if ($ptr -and $ptr -ne $etat.ptr) {
    if ([version]$ptr -gt [version]$version) {
      $comparaison = Compare-Fonctions (Get-FonctionsDoc 'forever') (Get-FonctionsDoc 'forever_ptr') $utilisees
      $resume = if ($comparaison.Disparues.Count) { "Fonctions qui disparaîtraient : " + ($comparaison.Disparues -join ', ') } else { "Aucune fonction utilisée par l'addon ne disparaît." }
      Write-Journal "serveur de test en $ptr (jeu en $version). $resume"
      Show-Notification "Racine : patch en approche ($ptr)" $resume
    } else {
      Write-Journal "serveur de test en $ptr, pas plus récent que le jeu ($version)"
    }
    $etat.ptr = $ptr
  }

  $premiere = -not $etat.version
  if ($Forcer -or $etat.enAttente -or $etat.version -ne $version) {
    $ancienne = $etat.version
    $docVersion = Get-VersionBranche 'forever'
    if ($docVersion -ne $version) {
      # Le jeu est patché mais la doc pas encore publiée : on réessaie au prochain passage.
      if (-not $etat.enAttente) {
        Show-Notification "Racine : patch détecté ($version)" "Analyse dès que la doc des fonctions sera publiée (actuellement $docVersion)."
      }
      Write-Journal "jeu en $version, doc encore en $docVersion : analyse reportée"
      $etat.enAttente = $true
    } else {
      $avant = Read-Liste 'fonctions-forever.txt'
      $apres = Get-FonctionsDoc 'forever'
      $comparaison = Compare-Fonctions $avant $apres $utilisees
      $tests = Invoke-Tests
      $testsOk = -not ($tests | Where-Object { $_ -notmatch 'TOUT EST BON' })
      $tocLigne = Select-String -Path (Join-Path $Addon 'RacineJournal.toc') -Pattern '^## Interface: (\d+)' | Select-Object -First 1
      $toc = [int]$tocLigne.Matches[0].Groups[1].Value
      $attendue = Get-InterfaceAttendue $version

      $r = @()
      $r += "Veille des patchs WoW Forever — {0:yyyy-MM-dd HH:mm}" -f (Get-Date)
      $r += ""
      $r += "Version du jeu : " + $(if ($ancienne) { "$ancienne -> $version" } else { $version })
      $r += "Doc des fonctions (Gethe/wow-ui-source, forever) : $docVersion"
      if ($premiere -or $avant.Count -eq 0) {
        $r += "Première analyse : la liste des fonctions est enregistrée, la comparaison se fera au prochain patch."
      }
      $r += ""
      $r += "Fonctions du jeu utilisées par l'addon : $(@($utilisees).Count)"
      $r += "Disparues depuis la version précédente : " + $(if ($comparaison.Disparues.Count) { $comparaison.Disparues -join ', ' } else { 'aucune' })
      $r += "Non vérifiables hors jeu (interface écrite en Lua, vérifiées en jeu par /rj verif) : " + ($comparaison.NonVerifiables -join ', ')
      $r += ""
      $r += "Tests hors jeu :"
      $r += $tests | ForEach-Object { "  $_" }
      $r += ""
      $r += "Numéro d'interface : TOC $toc, attendu $attendue" + $(if ($toc -ne $attendue) { " -> à mettre à jour (à confirmer dans /rj bug, ligne Jeu)" } else { " -> OK" })
      $r += ""
      $r += "Prochaine étape : lancer le jeu, taper /rj verif, ouvrir /rj et parcourir les onglets."
      $r | Set-Content -Encoding UTF8 $FichierRapport

      Save-Liste 'fonctions-forever.txt' $apres
      $etat.version = $version
      $etat.enAttente = $false

      $alerte = $comparaison.Disparues.Count -or -not $testsOk -or $toc -ne $attendue
      Write-Journal ("analyse $version : {0} disparue(s), tests {1}, interface {2}/{3}" -f $comparaison.Disparues.Count, $(if ($testsOk) { 'OK' } else { 'KO' }), $toc, $attendue)
      if (-not $premiere) {
        $texte = if ($alerte) { "À vérifier : voir le rapport ($FichierRapport)." } else { "Rien de cassé repéré hors jeu. Vérifie en jeu avec /rj verif." }
        Show-Notification "Racine : patch $version analysé" $texte
      }
    }
  } else {
    Write-Journal "jeu en $version, rien de nouveau"
  }

  $etat | ConvertTo-Json | Set-Content -Encoding UTF8 $FichierEtat
} catch {
  Write-Journal "ERREUR : $_"
  Show-Notification 'Racine : veille des patchs en erreur' "$_"
  exit 1
}
