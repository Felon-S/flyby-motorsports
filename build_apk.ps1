param(
    [string]$Godot = "$env:LOCALAPPDATA\Temp\opencode\godot\Godot_v4.8-stable_win64_console.exe",
    [string]$Out = "build\FlybyMotorsports.apk",
    [switch]$Release
)

$ErrorActionPreference = "Stop"
$proj = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $proj

# Android build-tools (apksigner/zipalign) need a JDK on PATH.
$jdk = "$env:LOCALAPPDATA\Temp\opencode\android\jdk\jdk-17.0.21.1+2"
if (Test-Path $jdk) {
    $env:JAVA_HOME = $jdk
    $env:PATH = "$jdk\bin;$env:PATH"
}

New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
$preset = if ($Release) { "--export-release" } else { "--export-debug" }
& $Godot --headless --path $proj $preset "Android" $Out
if (Test-Path $Out) {
    $mb = [math]::Round((Get-Item $Out).Length / 1MB, 1)
    Write-Host "APK hazir: $Out ($mb MB)"
} else {
    Write-Error "APK olusmadi."
}
