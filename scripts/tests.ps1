param(
    [ValidateRange(1, 2147483647)]
    [int]$Groupes = 4,
    [switch]$Mesurer
)

$ErrorActionPreference = 'Stop'
$chronometre = [Diagnostics.Stopwatch]::StartNew()
$racine = Split-Path -Parent $PSScriptRoot
$projet = Join-Path $racine 'game'
$dossier = Join-Path $racine "build/tests-$(Get-Date -Format yyyyMMdd-HHmmss)-$PID"
$profil = Join-Path $PSScriptRoot 'durees-tests.txt'
$godot = if ($env:GODOT) { $env:GODOT } else { 'M:\Outils\Godot\Godot_v4.7.2-stable_win64.exe' }
$invariant = [Globalization.CultureInfo]::InvariantCulture
$silenceMaximal = [TimeSpan]::FromMinutes(5)
$processus = [Collections.Generic.List[object]]::new()
$gut = @('-s', 'res://addons/gut/gut_cmdln.gd')

# Ces tests mesurent des millisecondes par tick et passent ensemble, seuls.
$aPart = @(
    'res://tests/kart/test_kart_performance.gd'
    'res://tests/race/test_race_performance.gd'
)

function Demarrer-Godot($nom, [string[]]$options) {
    $journal = Join-Path $dossier "$nom.log"
    $arguments = @('--headless', '--path', $projet, '--log-file', $journal, '--disable-crash-handler') + $options
    $ligne = ($arguments | ForEach-Object { '"' + $_ + '"' }) -join ' '
    $processusGodot = Start-Process -FilePath $godot -ArgumentList $ligne -WindowStyle Hidden -PassThru
    $travail = [pscustomobject]@{
        Nom = $nom
        Processus = $processusGodot
        Journal = $journal
        Taille = 0
        Silence = [Diagnostics.Stopwatch]::StartNew()
        Code = $null
    }
    $processus.Add($travail)
    return $travail
}

function Demarrer-Gut($nom, [string[]]$options) {
    $rapport = (Join-Path $dossier "$nom.xml").Replace('\', '/')
    Demarrer-Godot $nom ($gut + "-gjunit_xml_file=$rapport" + $options)
}

function Arreter-Godot($travail) {
    $moteur = $travail.Processus
    if ($moteur.HasExited) { return }
    try {
        $moteur.Kill()
    } catch {
        if (-not $moteur.HasExited) { throw }
    }
    if (-not $moteur.WaitForExit(5000)) {
        throw "Impossible d'arreter $($travail.Nom) (PID $($moteur.Id))."
    }
}

function Attendre-Godot($travaux) {
    do {
        $enCours = $false
        foreach ($travail in $travaux) {
            if ($null -ne $travail.Code) { continue }
            if ($travail.Processus.HasExited) {
                $travail.Code = $travail.Processus.ExitCode
                Write-Host "$($travail.Nom) termine (code $($travail.Code))."
                continue
            }
            $taille = (Get-Item -LiteralPath $travail.Journal -ErrorAction SilentlyContinue).Length
            if ($taille -gt $travail.Taille) {
                $travail.Taille = $taille
                $travail.Silence.Restart()
            }
            if ($travail.Silence.Elapsed -ge $silenceMaximal) {
                Write-Host "$($travail.Nom) : aucune sortie depuis $($silenceMaximal.TotalMinutes) min."
                Arreter-Godot $travail
                $travail.Code = 1
                continue
            }
            $enCours = $true
        }
        if ($enCours) { Start-Sleep -Milliseconds 500 }
    } while ($enCours)
}

function Lire-Resultats($travaux, $attendus) {
    $total = $reussis = $echecs = 0
    $durees = @{}
    $comptes = @{}
    $valide = $true
    foreach ($travail in $travaux) {
        if ($travail.Code -ne 0) { $valide = $false }
        $rapport = Join-Path $dossier "$($travail.Nom).xml"
        try {
            [xml]$xml = Get-Content -Raw -Encoding UTF8 -LiteralPath $rapport
        } catch {
            Write-Host "[$($travail.Nom)] Rapport GUT absent ou illisible. Voir $($travail.Journal)."
            $valide = $false
            continue
        }
        foreach ($suite in $xml.SelectNodes('/testsuites/testsuite')) {
            # GUT ajoute .ClasseInterne apres le nom du fichier pour les classes de tests.
            $fichier = 'res://' + ($suite.GetAttribute('name') -replace '\.gd\.[^.]+$', '.gd')
            $durees[$fichier] += [double]::Parse($suite.GetAttribute('time'), $invariant)
            foreach ($test in $suite.SelectNodes('testcase')) {
                $comptes[$fichier]++
                $total++
                switch ($test.GetAttribute('status')) {
                    'pass' { $reussis++ }
                    'fail' {
                        $echecs++
                        Write-Host "[$($travail.Nom)] ECHEC $($suite.name) / $($test.name)"
                    }
                    default {
                        Write-Host "[$($travail.Nom)] $($suite.name) / $($test.name) ($($test.status))"
                    }
                }
            }
        }
    }
    $nombreAttendu = ($attendus.Values | Measure-Object -Sum).Sum
    foreach ($fichier in @($attendus.Keys) + @($comptes.Keys) | Sort-Object -Unique) {
        if ($comptes[$fichier] -ne $attendus[$fichier]) {
            Write-Host ("{0} : {1} sur {2} tests attendus." -f $fichier, [int]$comptes[$fichier], [int]$attendus[$fichier])
            $valide = $false
        }
    }
    Write-Host "$total tests sur $nombreAttendu attendus, $reussis reussis, $echecs en echec."
    return @{
        Valide = ($valide -and $total -eq $nombreAttendu -and $reussis -eq $total)
        Durees = $durees
    }
}

try {
    $godot = (Get-Command $godot -CommandType Application).Source
    # L'executable console lance un fils. Surveiller directement le moteur.
    if ($godot -like '*_console.exe') {
        $moteur = $godot -replace '_console\.exe$', '.exe'
        if (-not (Test-Path -LiteralPath $moteur -PathType Leaf)) {
            throw "Executable Godot introuvable a cote de l'executable console : $moteur"
        }
        $godot = $moteur
    }
    New-Item -ItemType Directory -Path $dossier | Out-Null
    Write-Host "Journaux : $dossier"
    # L'import ne requiert pas le plugin d'editeur GUT, qui peut chercher des mises a jour.
    $import = Demarrer-Godot 'import' @('--import', '--recovery-mode')
    Attendre-Godot @($import)
    if ($import.Code -ne 0) { throw "Echec de l'import Godot. Voir $($import.Journal)." }

    $config = Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $projet '.gutconfig.json') | ConvertFrom-Json
    $scriptInventaire = (Join-Path $PSScriptRoot 'inventaire-tests.gd').Replace('\', '/')
    $configGut = '-gconfig=res://.gutconfig.json'
    $inventaire = Demarrer-Godot 'inventaire' ($gut + $configGut + "-gpre_run_script=$scriptInventaire")
    Attendre-Godot @($inventaire)
    $ligne = Select-String -LiteralPath $inventaire.Journal -Pattern '^KART_TESTS=(.+)$'
    # GUT peut ignorer un fichier qui ne compile plus et continuer avec les autres.
    if ($inventaire.Code -ne 0 -or -not $ligne -or
        (Select-String -Quiet -LiteralPath $inventaire.Journal -Pattern '^SCRIPT ERROR:')) {
        throw "Inventaire GUT incomplet. Voir $($inventaire.Journal)."
    }
    $attendus = @{}
    ($ligne.Matches[0].Groups[1].Value | ConvertFrom-Json).PSObject.Properties | ForEach-Object {
        if ($_.Value -gt 0) { $attendus[$_.Name] = [int]$_.Value }
    }
    if ($attendus.Count -eq 0) { throw 'GUT ne trouve aucun test.' }

    if ($Mesurer) {
        $mesure = Demarrer-Gut 'mesure' @($configGut)
        Attendre-Godot @($mesure)
        $resultats = Lire-Resultats @($mesure) $attendus
        if (-not $resultats.Valide) { exit 1 }
        $lignes = @('# Secondes mesurees par fichier, avec GUT en un seul processus.')
        $lignes += foreach ($fichier in $attendus.Keys | Sort-Object) {
            '{0} {1}' -f $resultats.Durees[$fichier].ToString('F3', $invariant), $fichier
        }
        Set-Content -LiteralPath $profil -Value $lignes -Encoding ASCII
        exit 0
    }

    $durees = @{}
    if (Test-Path -LiteralPath $profil) {
        foreach ($ligne in Get-Content -LiteralPath $profil) {
            if ($ligne -match '^\s*(#|$)') { continue }
            if ($ligne -notmatch '^(\d+(?:\.\d+)?) (res://.+)$') { throw "Duree illisible : $ligne" }
            $durees[$Matches[2]] = [double]::Parse($Matches[1], $invariant)
        }
    }
    # Les tests reseau ecoutent tous le meme port UDP : ils restent ensemble dans un seul groupe,
    # sinon deux groupes paralleles se le disputent ("Couldn't create an ENet host").
    $reseau = [pscustomobject]@{ Chemins = [Collections.Generic.List[string]]::new(); Secondes = 0.0; Chemin = 'res://tests/net/' }
    $fichiers = @(foreach ($fichier in $attendus.Keys | Sort-Object) {
        if ($fichier -in $aPart) { continue }
        $secondes = if ($durees.ContainsKey($fichier)) { [Math]::Max(0.1, $durees[$fichier]) } else { 10.0 }
        if ($fichier.StartsWith('res://tests/net/')) {
            $reseau.Chemins.Add($fichier)
            $reseau.Secondes += $secondes
            continue
        }
        [pscustomobject]@{ Chemins = @($fichier); Secondes = $secondes; Chemin = $fichier }
    })
    if ($reseau.Chemins.Count) { $fichiers += $reseau }
    $nombreGroupes = [Math]::Min($Groupes, $fichiers.Count)
    $lots = @(for ($i = 1; $i -le $nombreGroupes; $i++) {
        [pscustomobject]@{ Nom = "groupe-$i"; Secondes = 0.0; Fichiers = [Collections.Generic.List[string]]::new() }
    })
    foreach ($fichier in $fichiers | Sort-Object -Property @{Expression = 'Secondes'; Descending = $true}, Chemin) {
        $lot = $lots | Sort-Object -Property Secondes, Nom | Select-Object -First 1
        foreach ($chemin in $fichier.Chemins) { $lot.Fichiers.Add($chemin) }
        $lot.Secondes += $fichier.Secondes
    }

    $options = @('-gconfig=', '-gexit', "-gprefix=$($config.prefix)", "-gsuffix=$($config.suffix)", "-glog=$($config.log_level)")
    if ($config.hide_orphans) { $options += '-ghide_orphans' }
    $travaux = @(foreach ($lot in $lots) {
        $tests = $lot.Fichiers | Sort-Object | ForEach-Object { "-gtest=$_" }
        Write-Host "$($lot.Nom) : $($lot.Fichiers.Count) fichiers."
        Demarrer-Gut $lot.Nom ($options + $tests)
    })
    Attendre-Godot $travaux
    $tests = @($aPart | Where-Object { $attendus.ContainsKey($_) } | ForEach-Object { "-gtest=$_" })
    if ($tests.Count) {
        Write-Host "a-part : $($tests.Count) fichiers."
        $serie = Demarrer-Gut 'a-part' ($options + $tests)
        Attendre-Godot @($serie)
        $travaux += $serie
    }
    $resultats = Lire-Resultats $travaux $attendus
    if (-not $resultats.Valide) { exit 1 }
    exit 0
} catch {
    Write-Host $_
    exit 1
} finally {
    foreach ($travail in $processus) {
        Arreter-Godot $travail
        $travail.Processus.Dispose()
    }
    Write-Host ('Duree totale : {0:m\:ss}.' -f $chronometre.Elapsed)
}
