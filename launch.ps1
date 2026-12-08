#Requires -Version 5.1
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$PassThruArgs
)

$ErrorActionPreference = 'Stop'

$configPath = Join-Path $PSScriptRoot 'proxy.config.json'
if (-not (Test-Path -LiteralPath $configPath)) {
    throw "Missing config file: $configPath"
}

$cfg = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
$proxyHost = if ($cfg.host) { [string]$cfg.host } else { '127.0.0.1' }
$proxyPort = if ($cfg.port) { [int]$cfg.port } else { 7897 }
$noProxy = if ($cfg.noProxy) { [string]$cfg.noProxy } else { 'localhost,127.0.0.1,::1' }
$exeRaw = if ($cfg.antigravityExe) { [string]$cfg.antigravityExe } else { '%LOCALAPPDATA%\Programs\Antigravity\Antigravity.exe' }
$exePath = [Environment]::ExpandEnvironmentVariables($exeRaw)
$warnIfOffline = if ($null -ne $cfg.warnIfOffline) { [bool]$cfg.warnIfOffline } else { $true }

if (-not (Test-Path -LiteralPath $exePath)) {
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.MessageBox]::Show(
        "Antigravity executable not found:`n$exePath",
        'Antigravity Lite Proxy',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
    exit 1
}

function Test-ProxyPort {
    param([string]$TargetHost, [int]$TargetPort, [int]$TimeoutMs = 150)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect($TargetHost, $TargetPort, $null, $null)
        if ($iar.AsyncWaitHandle.WaitOne($TimeoutMs, $false) -and $client.Connected) {
            $client.EndConnect($iar)
            return $true
        }
        return $false
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

$proxyUrl = "http://${proxyHost}:${proxyPort}"
$bypassItems = $noProxy -split ',' | ForEach-Object {
    $item = $_.Trim()
    if ($item -eq '::1') { '[::1]' } elseif ($item) { $item }
}
$bypassList = ($bypassItems -join ';')

$isProxyOnline = Test-ProxyPort -TargetHost $proxyHost -TargetPort $proxyPort -TimeoutMs 150

# Launch Antigravity with proxy env vars (inherited by language_server, gdrive CLI, MCP, etc.)
# and Chromium proxy flags (for Electron renderer/auth/webview).
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exePath
$psi.WorkingDirectory = Split-Path -Parent $exePath
$psi.UseShellExecute = $false

$psi.EnvironmentVariables['HTTP_PROXY'] = $proxyUrl
$psi.EnvironmentVariables['HTTPS_PROXY'] = $proxyUrl
$psi.EnvironmentVariables['NO_PROXY'] = $noProxy
$psi.EnvironmentVariables['NODE_USE_ENV_PROXY'] = '1'

$argList = New-Object System.Collections.Generic.List[string]
$argList.Add("--proxy-server=$proxyUrl")
if ($bypassList) {
    $argList.Add("--proxy-bypass-list=`"$bypassList`"")
}
if ($cfg.extraArgs) {
    foreach ($ea in $cfg.extraArgs) {
        $s = [string]$ea
        if ($s -match '[\s"]') {
            $argList.Add('"' + ($s -replace '"', '\"') + '"')
        } elseif ($s) {
            $argList.Add($s)
        }
    }
}
if ($PassThruArgs) {
    foreach ($a in $PassThruArgs) {
        if ($a -match '[\s"]') {
            $argList.Add('"' + ($a -replace '"', '\"') + '"')
        } else {
            $argList.Add($a)
        }
    }
}
$psi.Arguments = ($argList -join ' ')

[System.Diagnostics.Process]::Start($psi) | Out-Null

# Show a non-blocking tray balloon AFTER launching Antigravity if Clash port is not listening
if (-not $isProxyOnline -and $warnIfOffline) {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        $notify = New-Object System.Windows.Forms.NotifyIcon
        $notify.Icon = [System.Drawing.SystemIcons]::Warning
        $notify.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Warning
        $notify.BalloonTipTitle = 'Antigravity Lite Proxy'
        $notify.BalloonTipText = "Clash port ${proxyHost}:${proxyPort} is not listening. Antigravity started with proxy enabled; start Clash to connect."
        $notify.Visible = $true
        $notify.ShowBalloonTip(4000)
        Start-Sleep -Milliseconds 4200
        $notify.Dispose()
    } catch {
        # Best-effort notification only
    }
}
