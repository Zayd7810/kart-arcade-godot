param(
    [ValidateRange(1024, 65535)]
    [int]$Port = 8060
)

$ErrorActionPreference = 'Stop'
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
} catch {
}

$racine = Split-Path -Parent $PSScriptRoot
$dossierWeb = [System.IO.Path]::GetFullPath((Join-Path $racine 'build\web'))
$indexPath = Join-Path $dossierWeb 'index.html'

if (-not (Test-Path -LiteralPath $indexPath)) {
    Write-Error "Export Web introuvable ($indexPath). Lance d'abord : scripts\export-web.cmd"
    exit 1
}

function Get-LanAddresses {
    $candidates = [System.Collections.Generic.List[object]]::new()
    foreach ($iface in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($iface.OperationalStatus -ne [System.Net.NetworkInformation.OperationalStatus]::Up) {
            continue
        }
        if ($iface.NetworkInterfaceType -eq [System.Net.NetworkInformation.NetworkInterfaceType]::Loopback) {
            continue
        }
        $props = $iface.GetIPProperties()
        foreach ($unicast in $props.UnicastAddresses) {
            if ($unicast.Address.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
                continue
            }
            $ip = $unicast.Address.ToString()
            if ($ip.StartsWith('127.') -or $ip.StartsWith('169.254.')) {
                continue
            }
            $nameLower = ($iface.Name + ' ' + $iface.Description).ToLowerInvariant()
            $isVirtual = ($nameLower -match 'virtual|vbox|vmware|hyper-v|wsl|loopback|vethernet|tap|tun') -or
                $ip.StartsWith('192.168.56.') -or
                ($ip -match '^172\.(1[6-9]|2[0-9]|3[0-1])\.0\.')
            $isWifi = ($iface.NetworkInterfaceType -eq [System.Net.NetworkInformation.NetworkInterfaceType]::Wireless80211) -or
                ($nameLower -match 'wi-?fi|wireless|wlan')
            $rank = if ($isVirtual) { 2 } elseif ($isWifi) { 0 } else { 1 }
            $candidates.Add([pscustomobject]@{
                Ip = $ip
                Name = $iface.Name
                Rank = $rank
            })
        }
    }
    return $candidates | Sort-Object -Property Rank, Ip
}

function Get-MimeType([string]$filePath) {
    switch ([System.IO.Path]::GetExtension($filePath).ToLowerInvariant()) {
        '.html' { return 'text/html; charset=utf-8' }
        '.htm'  { return 'text/html; charset=utf-8' }
        '.js'   { return 'application/javascript; charset=utf-8' }
        '.mjs'  { return 'application/javascript; charset=utf-8' }
        '.wasm' { return 'application/wasm' }
        '.pck'  { return 'application/octet-stream' }
        '.png'  { return 'image/png' }
        '.jpg'  { return 'image/jpeg' }
        '.jpeg' { return 'image/jpeg' }
        '.svg'  { return 'image/svg+xml' }
        '.ico'  { return 'image/x-icon' }
        '.icon' { return 'image/x-icon' }
        '.json' { return 'application/json; charset=utf-8' }
        '.css'  { return 'text/css; charset=utf-8' }
        '.txt'  { return 'text/plain; charset=utf-8' }
        default { return 'application/octet-stream' }
    }
}

function Send-Status([System.IO.Stream]$stream, [int]$code, [string]$reason, [string]$bodyText) {
    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($bodyText)
    $headers = "HTTP/1.1 $code $reason`r`n" +
        "Content-Type: text/plain; charset=utf-8`r`n" +
        "Content-Length: $($bodyBytes.Length)`r`n" +
        "Connection: close`r`n`r`n"
    $headerBytes = [System.Text.Encoding]::ASCII.GetBytes($headers)
    $stream.Write($headerBytes, 0, $headerBytes.Length)
    $stream.Write($bodyBytes, 0, $bodyBytes.Length)
}

$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Any, $Port)
$listener.Start()

$adresses = @(Get-LanAddresses)
Write-Host ""
Write-Host "=== Serveur Web Projet Kart (port $Port) ===" -ForegroundColor Yellow
Write-Host "Dossier servi : $dossierWeb"
if ($adresses.Count -gt 0) {
    Write-Host ""
    Write-Host "Adresse à taper dans Safari sur l'iPhone (même Wi-Fi) :" -ForegroundColor Green
    foreach ($addr in $adresses) {
        Write-Host ("  http://{0}:{1}   ({2})" -f $addr.Ip, $Port, $addr.Name) -ForegroundColor Green
    }
} else {
    Write-Host "Aucune adresse Wi-Fi/LAN détectée. Utilise l'adresse IPv4 de ce PC sur le port $Port." -ForegroundColor Red
}
Write-Host ""
Write-Host "Sur ce PC : http://127.0.0.1:$Port"
Write-Host "Note : au premier lancement, Windows peut demander d'autoriser le pare-feu sur le réseau privé."
Write-Host "Appuie sur Ctrl+C pour arrêter le serveur."
Write-Host ""

try {
    while ($true) {
        if (-not $listener.Pending()) {
            Start-Sleep -Milliseconds 15
            continue
        }
        $client = $listener.AcceptTcpClient()
        try {
            $client.ReceiveTimeout = 5000
            $client.SendTimeout = 30000
            $stream = $client.GetStream()
            $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::ASCII, $false, 4096, $true)
            $requestLine = $reader.ReadLine()
            if ([string]::IsNullOrWhiteSpace($requestLine)) {
                continue
            }
            while ($true) {
                $headerLine = $reader.ReadLine()
                if ($null -eq $headerLine -or $headerLine -eq '') {
                    break
                }
            }

            $parts = $requestLine.Split(' ')
            if ($parts.Length -lt 2) {
                Send-Status $stream 400 'Bad Request' 'Requete invalide.'
                continue
            }
            $method = $parts[0].ToUpperInvariant()
            if ($method -ne 'GET' -and $method -ne 'HEAD') {
                Send-Status $stream 405 'Method Not Allowed' 'Methode non autorisee.'
                continue
            }

            $rawTarget = $parts[1]
            $qIndex = $rawTarget.IndexOf('?')
            if ($qIndex -ge 0) {
                $rawTarget = $rawTarget.Substring(0, $qIndex)
            }
            $relPath = [System.Uri]::UnescapeDataString($rawTarget).TrimStart('/')
            if ([string]::IsNullOrEmpty($relPath)) {
                $relPath = 'index.html'
            }
            $relPath = $relPath.Replace('/', '\')
            $candidate = [System.IO.Path]::GetFullPath((Join-Path $dossierWeb $relPath))
            if (-not $candidate.StartsWith($dossierWeb, [System.StringComparison]::OrdinalIgnoreCase)) {
                Send-Status $stream 403 'Forbidden' 'Acces refuse.'
                continue
            }
            if ((Test-Path -LiteralPath $candidate -PathType Container)) {
                $candidate = Join-Path $candidate 'index.html'
            }
            if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
                Send-Status $stream 404 'Not Found' 'Fichier introuvable.'
                continue
            }

            $info = [System.IO.FileInfo]::new($candidate)
            $mime = Get-MimeType $candidate
            $headers = "HTTP/1.1 200 OK`r`n" +
                "Content-Type: $mime`r`n" +
                "Content-Length: $($info.Length)`r`n" +
                "Cache-Control: no-cache`r`n" +
                "Access-Control-Allow-Origin: *`r`n" +
                "Connection: close`r`n`r`n"
            $headerBytes = [System.Text.Encoding]::ASCII.GetBytes($headers)
            $stream.Write($headerBytes, 0, $headerBytes.Length)

            if ($method -eq 'GET') {
                $fs = [System.IO.File]::OpenRead($candidate)
                try {
                    $fs.CopyTo($stream)
                } finally {
                    $fs.Dispose()
                }
            }
            $stream.Flush()
        } catch {
            # Ignore client disconnect errors mid-transfer.
        } finally {
            $client.Dispose()
        }
    }
} finally {
    $listener.Stop()
}
