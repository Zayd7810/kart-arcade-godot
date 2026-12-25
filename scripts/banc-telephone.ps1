$ErrorActionPreference = 'Stop'
$adb = 'M:\Outils\Android\Sdk\platform-tools\adb.exe'
$paquet = 'org.projetkart.prototype'
$activite = "$paquet/com.godot.game.GodotAppLauncher"
$sortie = Join-Path (Split-Path -Parent $PSScriptRoot) 'build\banc'
$id = 'adb_' + [Guid]::NewGuid().ToString('N')
$invariant = [Globalization.CultureInfo]::InvariantCulture
$journal = $copie = $temporaire = $null

function Ouvrir-Adb([string]$arguments) {
    $info = [Diagnostics.ProcessStartInfo]::new($adb, $arguments)
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    return [Diagnostics.Process]::Start($info)
}

try {
    if (-not (Test-Path -LiteralPath $adb -PathType Leaf)) {
        throw "adb introuvable : $adb"
    }
    foreach ($option in $args) {
        if ($option -cnotmatch '^(circuit|karts|qualite|style|duree|chauffe)=[a-z0-9.+-]+$') {
            throw "Option invalide : $option. Exemple : circuit=limites karts=12 qualite=moyenne duree=60 chauffe=3"
        }
    }
    $payload = (@('banc', "id=$id") + $args) -join ' '

    & $adb shell run-as $paquet id
    if ($LASTEXITCODE -ne 0) {
        throw 'Connecter et autoriser le telephone USB, puis installer le nouvel APK de debug.'
    }

    $journal = Ouvrir-Adb 'logcat -v raw -T 1 -s godot:V'
    $erreursJournal = $journal.StandardError.ReadToEndAsync()
    & $adb shell "am start -S -W -n $activite --es banc '$payload'"
    if ($LASTEXITCODE -ne 0) { throw "Echec du lancement de $activite" }
    Write-Host 'Banc en cours. Laisser le jeu au premier plan.'

    $prefixe = "BANC $id "
    $delai = [TimeSpan]::FromSeconds(90)
    $chronometre = [Diagnostics.Stopwatch]::StartNew()
    $attendus = $resultats = 0
    $fichier = $null
    $lecture = $journal.StandardOutput.ReadLineAsync()
    while ($null -eq $fichier) {
        if ($chronometre.Elapsed -ge $delai) {
            throw 'Aucune reponse du banc dans le delai prevu. Verifier le nouvel APK et adb logcat -s godot.'
        }
        if (-not $lecture.Wait(500)) { continue }
        $ligne = $lecture.Result
        if ($null -eq $ligne) { throw "Journal adb ferme. $($erreursJournal.Result)" }
        $lecture = $journal.StandardOutput.ReadLineAsync()
        if (-not $ligne.StartsWith($prefixe, [StringComparison]::Ordinal)) { continue }
        Write-Host $ligne
        $message = $ligne.Substring($prefixe.Length)
        switch -Regex ($message) {
            '^DEBUT (\d+) (\d+\.\d+) (\d+\.\d+)$' {
                $attendus = [int]$Matches[1]
                $secondes = [double]::Parse($Matches[2], $invariant) + [double]::Parse($Matches[3], $invariant)
                # Includes the countdown, scene loading and room for a very slow phone.
                $delai = [TimeSpan]::FromSeconds($secondes + 90)
                $chronometre.Restart()
            }
            '^RESULTAT ' {
                $resultats++
                $chronometre.Restart()
            }
            '^FIN (\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}_\d+_\d+\.csv)$' {
                $fichier = $Matches[1]
            }
            '^ERREUR (.*)$' { throw $Matches[1] }
        }
    }
    if ($attendus -eq 0 -or $resultats -ne $attendus) {
        throw "$resultats scenarios recus sur $attendus attendus."
    }

    New-Item -ItemType Directory -Force -Path $sortie | Out-Null
    $destination = Join-Path $sortie $fichier
    $temporaire = Join-Path $sortie "$fichier.$id.part"
    $copie = Ouvrir-Adb "exec-out run-as $paquet cat files/banc/$fichier"
    $erreursCopie = $copie.StandardError.ReadToEndAsync()
    $flux = [IO.File]::Create($temporaire)
    try {
        $transfert = $copie.StandardOutput.BaseStream.CopyToAsync($flux)
        if (-not $transfert.Wait(30000) -or -not $copie.WaitForExit(5000)) {
            throw 'Delai depasse pendant la copie du CSV.'
        }
    } finally {
        $flux.Dispose()
    }
    if ($copie.ExitCode -ne 0 -or (Get-Item -LiteralPath $temporaire).Length -eq 0) {
        throw "Echec de la copie du CSV. $($erreursCopie.Result)"
    }
    $lignes = @(Import-Csv -LiteralPath $temporaire -Encoding UTF8)
    if ($lignes.Count -ne $attendus -or -not $lignes[0].circuit -or -not $lignes[0].ips) {
        throw 'Le CSV recu ne correspond pas aux resultats du banc.'
    }
    Move-Item -LiteralPath $temporaire -Destination $destination
    Write-Host "CSV : $destination"
    exit 0
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
} finally {
    foreach ($processus in @($journal, $copie)) {
        if ($null -ne $processus) {
            if (-not $processus.HasExited) {
                try { $processus.Kill() } catch { if (-not $processus.HasExited) { throw } }
            }
            $processus.Dispose()
        }
    }
    if ($null -ne $temporaire -and (Test-Path -LiteralPath $temporaire)) {
        Remove-Item -LiteralPath $temporaire
    }
}
