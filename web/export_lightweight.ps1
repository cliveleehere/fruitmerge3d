# Run from Windows PowerShell after building the template with build_template.sh.
param([string]$Godot = 'C:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe')
$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
    $template = '.export/templates/cartful-4.7.2-web-release.zip'
    if (!(Test-Path -LiteralPath $template)) {
        throw 'Build the template first with wsl.exe --exec bash web/build_template.sh'
    }
    $version = & $Godot --version
    if ($version -notmatch '^4\.7\.2\.stable\.') {
        throw "This Web template requires Godot 4.7.2 stable. Found $version"
    }
    $dir = '.export/web-light'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    & $Godot --headless --path . --export-release 'Web Lightweight' "$dir/index.html" --quiet
    if ($LASTEXITCODE -ne 0) { throw 'Web export failed.' }

    # Verify Godot used the custom template before packaging a new upload.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $template).Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $stream = $archive.GetEntry('godot.wasm').Open()
        try { $hash = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '') }
        finally { $stream.Dispose() }
        if ((Get-FileHash "$dir/index.wasm").Hash -ne $hash) {
            throw 'Exported WebAssembly does not match the custom template.'
        }
    } finally {
        $sha.Dispose()
        $archive.Dispose()
    }
    $files = 'index.html','index.js','index.wasm','index.pck','index.png','index.icon.png',
        'index.apple-touch-icon.png','index.audio.worklet.js','index.audio.position.worklet.js','music.mp3'
    $paths = foreach ($file in $files) {
        $item = Get-Item -LiteralPath (Join-Path $dir $file)
        if (!$item.Length) { throw "Empty export file $file" }
        $item.FullName
    }
    $zip = '.export/Cartful-itch-web-lightweight.zip'
    Compress-Archive -LiteralPath $paths -DestinationPath $zip -Force
    Get-Item $zip | Select-Object FullName, Length
} finally {
    Pop-Location
}
