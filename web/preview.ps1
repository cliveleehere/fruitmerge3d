param([switch]$NoBrowser, [int]$Port = 0, [string]$ArchivePath)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$folder = Join-Path $PSScriptRoot '..\.export'
$file = if ($ArchivePath) {
    Get-Item -LiteralPath $ArchivePath
} else {
    Get-ChildItem -LiteralPath $folder -File -Filter 'Cartful-itch-web*.zip' |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
}
if (!$file) { throw "No Cartful-itch-web*.zip found in $folder" }
# Keep this session consistent and let the next export replace the ZIP.
$path = $file.FullName
Add-Type -AssemblyName System.IO.Compression
$snapshot = [IO.MemoryStream]::new([IO.File]::ReadAllBytes($path), $false)
$archive = [IO.Compression.ZipArchive]::new($snapshot, [IO.Compression.ZipArchiveMode]::Read)
$types = @{
    '.html' = 'text/html; charset=utf-8'
    '.js' = 'application/javascript'
    '.wasm' = 'application/wasm'
    '.pck' = 'application/octet-stream'
    '.png' = 'image/png'
    '.mp3' = 'audio/mpeg'
}
$server = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $Port)
try {
    foreach ($required in 'index.html','index.js','index.wasm','index.pck','music.mp3') {
        if (!$archive.GetEntry($required)) { throw "Missing $required in $path" }
    }
    $server.Start()
    $url = "http://127.0.0.1:$($server.LocalEndpoint.Port)/"
    Write-Host "$($file.Name) at $url"
    Write-Host 'Keep this window open while playing. Press Ctrl+C to stop.'
    if (!$NoBrowser) { Start-Process $url }
    while ($true) {
        if (!$server.Pending()) { Start-Sleep -Milliseconds 20; continue }
        $client = $server.AcceptTcpClient()
        try {
            $stream = $client.GetStream()
            $stream.ReadTimeout = 1000
            $reader = [IO.StreamReader]::new($stream)
            $request = $reader.ReadLine()
            if ($request -notmatch '^(GET|HEAD) /([a-zA-Z0-9._-]*)(?:\?\S*)? HTTP/') { continue }
            $method = $Matches[1]
            $name = $Matches[2]
            if (!$name) { $name = 'index.html' }
            while ($reader.ReadLine()) {}
            $entry = $archive.GetEntry($name)
            $type = $types[[IO.Path]::GetExtension($name)]
            $header = "HTTP/1.1 404 Not Found`r`nContent-Length: 0"
            if ($entry -and $type) {
                $header = "HTTP/1.1 200 OK`r`nContent-Type: $type`r`nContent-Length: $($entry.Length)"
            }
            $bytes = [Text.Encoding]::ASCII.GetBytes("$header`r`nCache-Control: no-store`r`nConnection: close`r`n`r`n")
            $stream.Write($bytes, 0, $bytes.Length)
            if ($entry -and $type -and $method -eq 'GET') {
                $data = $entry.Open()
                try { $data.CopyTo($stream) } finally { $data.Dispose() }
                Write-Host "Served $name"
            }
        } catch [IO.IOException] {
            # Browsers may abandon speculative connections or cancel a download.
        } finally { $client.Dispose() }
    }
} finally {
    $server.Stop()
    $archive.Dispose()
}
