param(
    [string]$Avd,
    [string]$Serial,
    [string]$Sdk = $env:ANDROID_HOME,
    [string]$Godot = 'C:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe',
    [switch]$SkipExport,
    [switch]$KeepEmulator,
    [switch]$ShowEmulator,
    [switch]$AdaptiveScaling,
    [int]$CdpTimeoutSeconds = 30,
    [switch]$BenchmarkReplay
)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
if (!$Sdk) { $Sdk = if ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA 'Android/Sdk' } }
$work = Join-Path $project '.export/android-web'
$site = Join-Path $work 'site'
$output = Join-Path $work ('runs/' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
$archive = Join-Path $output 'test-site.zip'
$adb = Join-Path $Sdk 'platform-tools/adb.exe'
$emulator = Join-Path $Sdk 'emulator/emulator.exe'
$checks = [Collections.Generic.List[string]]::new()
$browserErrors = [Collections.Generic.List[string]]::new()
$script:commandId = 0
$socket = $null
$server = $null
$startedEmulator = $null
$forwardPort = $null
$reversePort = $null
$failure = $null

function Get-Emulators {
    foreach ($line in (& $adb devices)) {
        if ($line -match '^(emulator-\d+)\s+(device|offline|unauthorized)\s*$') {
            [pscustomobject]@{ Serial = $Matches[1]; State = $Matches[2] }
        }
    }
}

function Invoke-Device([string[]]$Arguments) {
    $result = & $adb -s $Serial @Arguments
    if ($LASTEXITCODE -ne 0) { throw "ADB failed: $($Arguments -join ' ')" }
    return $result
}

function Wait-For([string]$Description, [scriptblock]$Condition, [int]$Seconds = 30) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        $result = & $Condition
        if ($result) { return $result }
        Start-Sleep -Milliseconds 250
    } while ($timer.Elapsed.TotalSeconds -lt $Seconds)
    throw "Timed out waiting for $Description."
}

function Assert-Check([bool]$Condition, [string]$Description) {
    if (!$Condition) { throw "FAILED: $Description" }
    $checks.Add($Description)
    Write-Host "PASS $Description"
}

function Invoke-Cdp([string]$Method, [hashtable]$Parameters = @{}) {
    $id = ++$script:commandId
    $json = @{ id = $id; method = $Method; params = $Parameters } | ConvertTo-Json -Depth 20 -Compress
    $bytes = [Text.Encoding]::UTF8.GetBytes($json)
    $timeout = [Threading.CancellationTokenSource]::new([TimeSpan]::FromSeconds($CdpTimeoutSeconds))
    try {
        [void]$socket.SendAsync([ArraySegment[byte]]::new($bytes), [Net.WebSockets.WebSocketMessageType]::Text, $true, $timeout.Token).GetAwaiter().GetResult()
        $buffer = New-Object byte[] 65536
        do {
            $message = [IO.MemoryStream]::new()
            try {
                do {
                    $chunk = $socket.ReceiveAsync([ArraySegment[byte]]::new($buffer), $timeout.Token).GetAwaiter().GetResult()
                    if ($chunk.MessageType -eq [Net.WebSockets.WebSocketMessageType]::Close) {
                        throw 'Chrome closed the debugging connection.'
                    }
                    $message.Write($buffer, 0, $chunk.Count)
                } while (!$chunk.EndOfMessage)
                $response = [Text.Encoding]::UTF8.GetString($message.ToArray()) | ConvertFrom-Json
            } finally { $message.Dispose() }
            if ($response.method) {
                $response | ConvertTo-Json -Depth 20 -Compress | Add-Content -LiteralPath (Join-Path $output 'browser-events.jsonl') -Encoding UTF8
                if ($response.method -eq 'Runtime.exceptionThrown') {
                    $browserErrors.Add(($response.params.exceptionDetails | ConvertTo-Json -Depth 10 -Compress))
                } elseif ($response.method -eq 'Runtime.consoleAPICalled' -and $response.params.type -eq 'error') {
                    $browserErrors.Add((($response.params.args | ForEach-Object { if ($null -ne $_.value) { $_.value } else { $_.description } }) -join ' '))
                }
            }
        } until ($response.id -eq $id)
        if ($response.error) { throw "$Method failed: $($response.error.message)" }
        return $response.result
    } finally { $timeout.Dispose() }
}

function Invoke-JavaScript([string]$Expression) {
    $result = Invoke-Cdp 'Runtime.evaluate' @{ expression = $Expression; returnByValue = $true; awaitPromise = $true }
    if ($result.exceptionDetails) { throw "JavaScript evaluation failed: $($result.exceptionDetails.text)" }
    return $result.result.value
}

function Get-GameState {
    Invoke-JavaScript '(() => { if (typeof window.cartfulTestSnapshot !== "function") return null; window.cartfulTestSnapshot(); return JSON.parse(window.cartfulTestState); })()'
}

function Wait-GameState([string]$Description, [scriptblock]$Condition, [int]$Seconds = 30) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        $state = Get-GameState
        if ($browserErrors.Count) { throw "Browser error: $($browserErrors[0])" }
        if ($state -and (& $Condition $state)) { return $state }
        Start-Sleep -Milliseconds 200
    } while ($timer.Elapsed.TotalSeconds -lt $Seconds)
    throw "Timed out waiting for $Description. Last state: $($state | ConvertTo-Json -Depth 6 -Compress)"
}

function Get-Canvas {
    Invoke-JavaScript '(() => { const r = document.querySelector("canvas").getBoundingClientRect(); return { x: r.x, y: r.y, width: r.width, height: r.height }; })()'
}

function New-Touch([double]$X, [double]$Y, [int]$Id = 0) {
    return @{ x = $X; y = $Y; id = $Id }
}

function Send-Touch([string]$Type, [array]$Points = @()) {
    $null = Invoke-Cdp 'Input.dispatchTouchEvent' @{ type = $Type; touchPoints = $Points }
}

function Tap([array]$Point) {
    if ($Point.Count -ne 2) { throw 'The requested game control is not visible.' }
    $canvas = Get-Canvas
    $touch = New-Touch ($canvas.x + $canvas.width * $Point[0]) ($canvas.y + $canvas.height * $Point[1])
    Send-Touch 'touchStart' @($touch)
    Start-Sleep -Milliseconds 100
    Send-Touch 'touchEnd'
}

function Save-Screenshot([string]$Name) {
    $image = Invoke-Cdp 'Page.captureScreenshot' @{ format = 'png' }
    [IO.File]::WriteAllBytes((Join-Path $output "$Name.png"), [Convert]::FromBase64String($image.data))
}

try {
    New-Item -ItemType Directory -Force -Path $output,$site | Out-Null
    if (!(Test-Path -LiteralPath $adb)) { throw 'Set ANDROID_HOME or pass -Sdk to the Android SDK.' }
    Set-Content -LiteralPath (Join-Path $output 'browser-events.jsonl') -Value '' -Encoding UTF8
    if (!$SkipExport) {
        Write-Host 'Exporting the Android browser test build...'
        & $Godot --headless --quiet --path $project --log-file (Join-Path $output 'export.log') --export-release 'Android Web Tests' (Join-Path $site 'index.html')
        if ($LASTEXITCODE -ne 0) { throw 'The Android Web Tests export failed.' }
    }
    foreach ($name in 'index.html','index.js','index.wasm','index.pck','music.mp3') {
        if (!(Test-Path -LiteralPath (Join-Path $site $name) -PathType Leaf)) { throw "Missing test build file $name" }
    }
    # Open a lightweight page before navigating so console and media instrumentation sees startup.
    Set-Content -LiteralPath (Join-Path $site 'test-start.html') -Value '<!doctype html><title>Cartful emulator tests</title>' -Encoding UTF8
    $files = Get-ChildItem -LiteralPath $site -File | Where-Object { $_.Name -like 'index.*' -or $_.Name -in 'music.mp3','test-start.html' }
    Compress-Archive -LiteralPath $files.FullName -DestinationPath $archive -Force

    $devices = @(Get-Emulators)
    if (!$Serial) {
        if ($devices.Count -gt 1) { throw 'Multiple emulators connected. Pass -Serial to choose one.' }
        if ($devices.Count -eq 1) { $Serial = $devices[0].Serial }
    }
    if (!$Serial) {
        if (!(Test-Path -LiteralPath $emulator)) { throw 'Install the Android emulator in the SDK.' }
        $gpu = 'auto'
        $testHome = Join-Path $work 'emulator-home'
        $testAvdHome = Join-Path $testHome 'avd'
        if ((!$Avd -or $Avd -eq 'Cartful_Test') -and (Test-Path -LiteralPath (Join-Path $testAvdHome 'Cartful_Test.ini'))) {
            # Reuse the isolated device without changing the user's installed AVDs or global SDK settings.
            $Avd = 'Cartful_Test'
            $env:ANDROID_AVD_HOME = $testAvdHome
            $env:ANDROID_EMULATOR_HOME = $testHome
            $env:ANDROID_USER_HOME = $testHome
            $env:ANDROID_SDK_HOME = $testHome
            $gpu = 'host'
        }
        if (!$Avd) {
            $avds = @(& $emulator -list-avds | Where-Object { $_ })
            if ($avds.Count -ne 1) { throw 'Pass -Avd to select an installed Android virtual device.' }
            $Avd = $avds[0]
        }
        $arguments = @('-avd', $Avd, '-no-snapshot-save', '-no-boot-anim', '-gpu', $gpu, '-port', '5554', '-no-metrics')
        if (!$ShowEmulator) { $arguments += '-no-window' }
        $style = if ($ShowEmulator) { 'Normal' } else { 'Hidden' }
        $startedEmulator = Start-Process -FilePath $emulator -WindowStyle $style -ArgumentList $arguments -PassThru `
            -RedirectStandardOutput (Join-Path $output 'emulator-run.log') -RedirectStandardError (Join-Path $output 'emulator-run.err')
        $Serial = 'emulator-5554'
    }
    if ($Serial -notmatch '^emulator-\d+$') { throw 'Choose an emulator serial from adb devices.' }
    Write-Host "Waiting for $Serial to boot..."
    $null = Wait-For 'Android boot' {
        if ($startedEmulator -and $startedEmulator.HasExited) { throw "Emulator exited; see $(Join-Path $output 'emulator-run.log')." }
        if (@(Get-Emulators | Where-Object { $_.Serial -eq $Serial -and $_.State -eq 'device' }).Count) {
            (Invoke-Device @('shell','getprop','sys.boot_completed')) -eq '1'
        }
    } 240
    if ($Avd) {
        $actualAvd = Invoke-Device @('shell','getprop','ro.boot.qemu.avd_name')
        if ($actualAvd -ne $Avd) { throw "Connected emulator is $actualAvd, expected $Avd." }
    }
    $null = Invoke-Device @('shell','pm','path','com.android.chrome')
    $null = Invoke-Device @('shell','input','keyevent','82')

    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    $reversePort = $listener.LocalEndpoint.Port
    $listener.Stop()
    $preview = Join-Path $project 'web/preview.ps1'
    $server = Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -PassThru `
        -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$preview`"",'-NoBrowser','-Port',"$reversePort",'-ArchivePath',"`"$archive`"") `
        -RedirectStandardOutput (Join-Path $output 'server.log') -RedirectStandardError (Join-Path $output 'server.err')
    $baseUrl = "http://127.0.0.1:$reversePort"
    $startUrl = "$baseUrl/test-start.html"
    $null = Wait-For 'local Web server' {
        try { (Invoke-WebRequest -Uri $startUrl -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200 } catch { $false }
    }
    $null = Invoke-Device @('reverse',"tcp:$reversePort","tcp:$reversePort")
    $forwardPort = (Invoke-Device @('forward','tcp:0','localabstract:chrome_devtools_remote') | Select-Object -Last 1).Trim()
    $null = Invoke-Device @('shell','am','start','-a','android.intent.action.VIEW','-d',$startUrl,'-p','com.android.chrome')
    $target = Wait-For 'Chrome test tab (finish Chrome first-run setup if needed)' {
        try {
            $tabs = Invoke-RestMethod -Uri "http://127.0.0.1:$forwardPort/json/list" -TimeoutSec 2
            foreach ($tab in $tabs) {
                if ($tab.type -eq 'page' -and $tab.url -eq $startUrl) { return $tab }
            }
        } catch { $null }
    } 60
    $socket = [Net.WebSockets.ClientWebSocket]::new()
    $connectTimeout = [Threading.CancellationTokenSource]::new([TimeSpan]::FromSeconds(15))
    try { [void]$socket.ConnectAsync([uri]$target.webSocketDebuggerUrl, $connectTimeout.Token).GetAwaiter().GetResult() }
    finally { $connectTimeout.Dispose() }
    $null = Invoke-Cdp 'Runtime.enable'
    $null = Invoke-Cdp 'Page.enable'
    $null = Invoke-Cdp 'Page.addScriptToEvaluateOnNewDocument' @{ source = @'
const originalPlay = HTMLMediaElement.prototype.play;
HTMLMediaElement.prototype.play = function (...args) {
    if (this instanceof HTMLAudioElement && /\/music\.mp3(?:\.pck)?$/.test(this.src)) {
        window.cartfulTestMusic = this;
    }
    return originalPlay.apply(this, args);
};
'@ }
    $null = Invoke-Cdp 'Page.navigate' @{ url = "$baseUrl/index.html" }
    $state = Wait-GameState 'first game frame' { param($s) $s.can_drop -and $s.help_button } 180
    $ready = Wait-For 'loading screen dismissal' { Invoke-JavaScript '!document.querySelector("#status")' } 60
    $state = Get-GameState
    Assert-Check ($ready -and $state.android -and $state.touch -and $state.viewport[0] -lt $state.viewport[1]) 'Android Chrome boots in portrait with touch available'
    Assert-Check ($state.horizontal_queue -and $state.icon_queue -and $state.upcoming -gt 0) 'Mobile queue uses horizontal fruit icons'
    Save-Screenshot '01-start'

    if ($AdaptiveScaling) {
        # Keep DevTools idle during measurements. The in-game probe stores
        # frame timestamps and quality changes in memory until the end.
        $null = Invoke-JavaScript 'window.cartfulTestFixture("scale_trace_start"); true'
        Write-Host 'Measuring 15 seconds of uncapped adaptive gameplay...'
        Start-Sleep -Seconds 15
        $null = Invoke-JavaScript 'window.cartfulTestFixture("scale_trace_cap_25"); true'
        Write-Host 'Measuring 38 seconds with a simulated 25 FPS limit...'
        Start-Sleep -Seconds 38
        $null = Invoke-JavaScript 'window.cartfulTestFixture("scale_trace_release"); true'
        Write-Host 'Measuring 55 seconds of adaptive recovery after releasing the limit...'
        Start-Sleep -Seconds 55
        $null = Invoke-JavaScript 'window.cartfulTestFixture("scale_trace_stop"); true'
        $trace = Invoke-JavaScript 'window.cartfulScaleTrace'
        $trace | Set-Content -LiteralPath (Join-Path $output 'scale-trace.json') -Encoding UTF8
        $data = $trace | ConvertFrom-Json
        Assert-Check ($data.frames.Count -gt 600) 'Recorded adaptive rendering frame timings'
        $emergencyFloor = $false
        $retry60 = $false
        for ($i = 0; $i -lt $data.frames.Count; $i += 6) {
            if ($data.frames[$i+5] -eq 1 -and $data.frames[$i+3] -eq 30 -and $data.frames[$i+1] -le 0.5001) { $emergencyFloor = $true }
            if ($data.frames[$i+5] -eq 2 -and $data.frames[$i+3] -eq 60 -and $data.frames[$i+1] -ge 0.6499) { $retry60 = $true }
        }
        Assert-Check $emergencyFloor 'Sustained low FPS reaches the 30 FPS target and 50% emergency quality floor'
        Assert-Check $retry60 'Removing the test limit lets quality recover and retries the 60 FPS target'
        Save-Screenshot '02-adaptive-scale'
        Assert-Check ($browserErrors.Count -eq 0) "No browser or Godot script errors ($($browserErrors.Count))"
        return
    }

    Tap $state.help_button
    $state = Wait-GameState 'help opening' { param($s) $s.help_open -and $s.paused }
    Assert-Check ($state.drops -eq 0) 'Help pauses gameplay without dropping fruit'
    Save-Screenshot '02-help'
    Tap $state.close_help_button
    $state = Wait-GameState 'help closing' { param($s) !$s.help_open -and !$s.paused }
    $canvas = Get-Canvas
    $x = $canvas.x + $canvas.width * 0.5
    $y = $canvas.y + $canvas.height * 0.55
    $initialAim = $state.aim
    Send-Touch 'touchStart' @((New-Touch $x $y))
    $null = Wait-GameState 'touch aim' { param($s) $s.aiming }
    Send-Touch 'touchMove' @((New-Touch ($x + $canvas.width * 0.09) ($y - $canvas.width * 0.03)))
    $state = Wait-GameState 'cursor movement' { param($s) [Math]::Abs($s.aim[0] - $initialAim[0]) + [Math]::Abs($s.aim[1] - $initialAim[1]) -gt 0.03 }
    Assert-Check ($state.drops -eq 0) 'Dragging moves the aim without dropping early'
    Send-Touch 'touchEnd'
    $state = Wait-GameState 'first drop and queue cooldown' { param($s) $s.drops -eq 1 -and $s.can_drop -and $s.replay_frames -gt 0 }
    Assert-Check ($state.fruit_count -ge 1 -and $state.upcoming -gt 0) 'Lifting drops exactly one fruit and records a replay frame'

    $musicPlaying = Wait-For 'music after a touch gesture' { Invoke-JavaScript '!!window.cartfulTestMusic && !window.cartfulTestMusic.paused && window.cartfulTestMusic.loop' } 60
    Assert-Check $musicPlaying 'Browser music starts from touch input'
    $null = Invoke-JavaScript 'window.cartfulTestOriginalMusic = window.cartfulTestMusic; true'

    $heading = $state.heading
    $span = $canvas.width * 0.12
    $shift = $canvas.width * 0.15
    Send-Touch 'touchStart' @((New-Touch ($x - $span) $y 0), (New-Touch ($x + $span) $y 1))
    Start-Sleep -Milliseconds 100
    for ($step = 1; $step -le 6; $step++) {
        $offset = $shift * $step / 6
        Send-Touch 'touchMove' @((New-Touch ($x - $span + $offset) $y 0), (New-Touch ($x + $span + $offset) $y 1))
        Start-Sleep -Milliseconds 50
    }
    $null = Wait-GameState 'two-finger orbit' { param($s) [Math]::Abs($s.heading - $heading) -gt 0.04 }
    Send-Touch 'touchEnd'
    Start-Sleep -Milliseconds 500
    $state = Get-GameState
    Assert-Check ($state.drops -eq 1) 'Two-finger orbit rotates the camera without dropping fruit'

    $zoom = $state.zoom
    # Choose a direction with room to zoom even if an earlier gesture reached the limit.
    $spread = if ($zoom -gt $state.min_zoom + 0.2) { 1.5 } else { 0.67 }
    $zoomDirection = if ($spread -gt 1.0) { -1.0 } else { 1.0 }
    Send-Touch 'touchStart' @((New-Touch ($x - $span) $y 0), (New-Touch ($x + $span) $y 1))
    Start-Sleep -Milliseconds 100
    for ($step = 1; $step -le 6; $step++) {
        $gap = $span * (1.0 + ($spread - 1.0) * $step / 6)
        Send-Touch 'touchMove' @((New-Touch ($x - $gap) $y 0), (New-Touch ($x + $gap) $y 1))
        Start-Sleep -Milliseconds 50
    }
    $null = Wait-GameState 'pinch zoom' { param($s) ($s.zoom - $zoom) * $zoomDirection -gt 0.05 }
    Send-Touch 'touchEnd'
    $state = Get-GameState
    Assert-Check ($state.drops -eq 1) 'Pinch zooms without dropping fruit'

    Tap @(0.5, 0.55)
    $state = Wait-GameState 'second fruit drop' { param($s) $s.drops -eq 2 }
    Assert-Check ($state.drops -eq 2) 'Single-finger drops still work after camera gestures'
    $score = $state.score
    $null = Invoke-JavaScript 'window.cartfulTestFixture("merge"); true'
    $state = Wait-GameState 'matching fruit collision and score' { param($s) $s.score -gt $score }
    Assert-Check ($state.score -gt $score -and !$state.overflowed) 'Matching fruits merge and increase the score through physics'
    Save-Screenshot '03-playing'

    $null = Invoke-JavaScript 'window.cartfulTestFixture("spill"); true'
    $state = Wait-GameState 'overflow and game-over reveal' { param($s) $s.overflowed -and $s.restart_button } 60
    $state = Wait-GameState 'Replay encoding and settled game-over card' { param($s) $s.replay_ready -and $s.download_ready -and $s.game_over_ready } 180
    Assert-Check ($state.replay_frames -ge 2 -and $state.score_caption -eq "$($state.score) fruits merged!") 'A real spill reveals game over and produces a scored replay'
    Assert-Check ($state.share_ready -and $state.saved_high_score -ge $state.score -and $state.record_text -in @("New High Score! $($state.score) Fruits Merged", "You merged $($state.score) fruits. High score is $($state.saved_high_score)")) 'Game-over sharing is available and the high score is saved on the device'
    Assert-Check ($state.share_button[1] -gt 0.65 -and $state.encoding_status[1] -lt $state.download_button[1] -and $state.download_button[1] -lt $state.share_button[1] -and $state.share_button[1] -lt $state.restart_button[1]) 'Download is above Share and Play again, with the main actions in the lower thumb zone'
    Assert-Check ($state.share_height -ge 48 -and $state.restart_height -ge 44 -and $state.download_height -ge 44) 'Game-over actions retain comfortable touch targets'
    Assert-Check ([Math]::Abs($state.share_width - $state.restart_width) -lt 1 -and [Math]::Abs($state.share_height - $state.restart_height) -lt 1) 'Share and Play again have aligned touch targets'
    Assert-Check $state.fullscreen_clear 'The main action targets are clear of the fullscreen button'
    $highScore = $state.saved_high_score
    Write-Host "Game-over replay: $($state.replay_format), $($state.replay_bytes) bytes"
    Save-Screenshot '04-game-over'
    if ($BenchmarkReplay) {
        $null = Invoke-JavaScript 'window.cartfulTestFixture("benchmark_replay"); true'
        $benchmark = Wait-For 'replay encoding benchmark' { Invoke-JavaScript 'window.cartfulReplayBenchmark' } 180
        $benchmark | Set-Content -LiteralPath (Join-Path $output 'replay-benchmark.json') -Encoding UTF8
        Write-Host $benchmark
    }

    $round = $state.round
    Tap $state.restart_button
    $state = Wait-GameState 'Play again' { param($s) $s.round -ne $round -and $s.can_drop -and !$s.overflowed }
    Assert-Check ($state.drops -eq 0 -and $state.score -eq 0 -and $state.horizontal_queue) 'Play again resets gameplay and restores the mobile queue'
    Assert-Check (Invoke-JavaScript 'window.cartfulTestOriginalMusic === window.cartfulTestMusic && !window.cartfulTestMusic.paused') 'Music continues across rounds'
    Save-Screenshot '05-restarted'
    $null = Invoke-JavaScript 'window.cartfulTestFixture("spill"); true'
    $state = Wait-GameState 'high score on a later round' { param($s) $s.overflowed -and $s.game_over_ready } 60
    Assert-Check ($state.score -eq 0 -and $state.saved_high_score -eq $highScore -and $state.record_text -eq "You merged 0 fruits. High score is $highScore") 'A lower score displays the round score and keeps the previous high score across Play again'
    Assert-Check ($browserErrors.Count -eq 0) "No browser or Godot script errors ($($browserErrors.Count))"
    Write-Host "Android Chrome checks passed: $($checks.Count)"
} catch {
    $failure = $_.Exception.Message
    Write-Warning $_.Exception.Message
    if ($socket -and $socket.State -eq [Net.WebSockets.WebSocketState]::Open) {
        try { Send-Touch 'touchCancel' } catch { }
        try { Save-Screenshot 'failure' } catch { Write-Warning $_.Exception.Message }
        try { Get-GameState | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $output 'failure-state.json') -Encoding UTF8 } catch { }
    }
    throw
} finally {
    @{ passed = $null -eq $failure; checks = $checks.ToArray(); errors = $browserErrors.ToArray(); failure = $failure } | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $output 'results.json') -Encoding UTF8
    if ($socket) { $socket.Dispose() }
    if ($forwardPort -and $target) {
        try { $null = Invoke-WebRequest -Uri "http://127.0.0.1:$forwardPort/json/close/$($target.id)" -UseBasicParsing -TimeoutSec 3 } catch { }
    }
    if ($forwardPort) { & $adb -s $Serial forward --remove "tcp:$forwardPort" | Out-Null }
    if ($reversePort) { & $adb -s $Serial reverse --remove "tcp:$reversePort" | Out-Null }
    if ($server -and !$server.HasExited) { Stop-Process -Id $server.Id }
    if ($startedEmulator -and !$KeepEmulator -and !$startedEmulator.HasExited) { & $adb -s $Serial emu kill | Out-Null }
    Write-Host "Results: $output"
}
