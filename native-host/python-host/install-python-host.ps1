# Installs the Python-based native host (no .NET SDK required).
# Run: powershell -ExecutionPolicy Bypass -File install-python-host.ps1
param(
  [string]$ExtensionId = "lgdfehfacdnpknkphkfmmollklciaaal",
  [string]$PublishDir = (Join-Path (Split-Path $PSScriptRoot -Parent) "publish"),
  [string]$YtDlpPath = "",
  [string]$FfmpegPath = ""
)

$ErrorActionPreference = "Stop"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$pythonHostDir = $PSScriptRoot
if (-not (Test-Path -LiteralPath $PublishDir)) {
  New-Item -ItemType Directory -Path $PublishDir -Force | Out-Null
}

function Resolve-PythonExe {
  param([string]$Command, [string[]]$Prefix = @())

  $cmd = Get-Command $Command -All -ErrorAction SilentlyContinue
  foreach ($entry in $cmd) {
    $candidate = $entry.Source
    # Skip the Microsoft Store alias: it opens the Store instead of running Python.
    if ($candidate -match '\\WindowsApps\\') { continue }
    if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
    $output = & $candidate @Prefix -c "import sys; assert sys.version_info >= (3, 8); print(sys.executable)" 2>$null
    if ($LASTEXITCODE -eq 0 -and $output) {
      $realExe = @($output)[-1].Trim()
      if ($realExe -and (Test-Path -LiteralPath $realExe -PathType Leaf)) {
        return $realExe
      }
    }
  }
  return $null
}

# 1. Locate a working Python 3.8+ (prefer the one explicitly configured).
$pythonExe = $null
$envPython = [Environment]::GetEnvironmentVariable("YTDLP_HOST_PYTHON", "User")
if (-not [string]::IsNullOrWhiteSpace($envPython) -and
    (Test-Path -LiteralPath $envPython -PathType Leaf) -and
    $envPython -notmatch '\\WindowsApps\\') {
  $pythonExe = $envPython
}
if (-not $pythonExe) { $pythonExe = Resolve-PythonExe "python" }
if (-not $pythonExe) { $pythonExe = Resolve-PythonExe "python3" }
if (-not $pythonExe) { $pythonExe = Resolve-PythonExe "py" @("-3") }
if (-not $pythonExe) {
  throw "No working Python 3.8+ found in PATH. Install Python 3.8+ from https://www.python.org/downloads/ (tick 'Add python.exe to PATH'), then run this file again."
}

# Prefer pythonw.exe so no console window appears when Chrome starts the host.
$pythonw = Join-Path (Split-Path $pythonExe -Parent) "pythonw.exe"
if (Test-Path -LiteralPath $pythonw -PathType Leaf) {
  $launcherPython = $pythonw
} else {
  $launcherPython = $pythonExe
}
[Environment]::SetEnvironmentVariable("YTDLP_HOST_PYTHON", $launcherPython, "User")

Write-Host "Using Python: $pythonExe"

# 2. host.py next to the launcher exe
Copy-Item -LiteralPath (Join-Path $pythonHostDir "host.py") `
  -Destination (Join-Path $PublishDir "host.py") -Force

# 3. build launcher if missing (uses the .NET Framework csc.exe that ships
# with Windows). Skip rebuild when present: overwriting a running host fails
# while Chrome/Edge has it open, and Launcher.cs does not change between releases.
$exe = Join-Path $PublishDir "YouTubeYtDlpHost.exe"
if (-not (Test-Path -LiteralPath $exe)) {
  $csc = @(
    (Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"),
    (Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe")
  ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $csc) {
    throw "csc.exe (.NET Framework) not found and $exe does not exist. Install .NET Framework 4.x or the .NET 8 SDK."
  }
  $tmpExe = Join-Path $PublishDir "YouTubeYtDlpHost.tmp.exe"
  if (Test-Path -LiteralPath $tmpExe) { Remove-Item -LiteralPath $tmpExe -Force }
  & $csc /nologo /target:winexe /out:$tmpExe (Join-Path $pythonHostDir "Launcher.cs")
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $tmpExe)) {
    throw "csc build failed ($csc)."
  }
  Move-Item -LiteralPath $tmpExe -Destination $exe -Force
}

# 4. locate yt-dlp
if ([string]::IsNullOrWhiteSpace($YtDlpPath)) {
  $envYt = [Environment]::GetEnvironmentVariable("YTDLP_PATH", "User")
  if (-not [string]::IsNullOrWhiteSpace($envYt) -and (Test-Path -LiteralPath $envYt)) {
    $YtDlpPath = $envYt
  } else {
    $cmd = Get-Command yt-dlp -ErrorAction SilentlyContinue
    if ($cmd) { $YtDlpPath = $cmd.Source }
  }
}
if ([string]::IsNullOrWhiteSpace($YtDlpPath)) {
  Write-Warning "yt-dlp was not found in PATH. Install yt-dlp (e.g. 'winget install yt-dlp.yt-dlp') or set YTDLP_PATH before downloading."
}

# 5. locate ffmpeg (needed for merging video+audio)
if ([string]::IsNullOrWhiteSpace($FfmpegPath)) {
  $envFf = [Environment]::GetEnvironmentVariable("FFMPEG_PATH", "User")
  if (-not [string]::IsNullOrWhiteSpace($envFf) -and (Test-Path -LiteralPath $envFf)) {
    $FfmpegPath = $envFf
  } else {
    $cmd = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($cmd) { $FfmpegPath = $cmd.Source }
  }
}
if ([string]::IsNullOrWhiteSpace($FfmpegPath)) {
  Write-Warning "ffmpeg was not found in PATH. Merging video+audio will fail. Install ffmpeg (e.g. 'winget install Gyan.FFmpeg') or pass -FfmpegPath <path>."
}

# 6. manifest (no UTF-8 BOM - Chrome rejects a BOM in native host manifests)
$manifestPath = Join-Path $PublishDir "com.fengj.youtube_ytdlp.json"
$manifest = [ordered]@{
  name = "com.fengj.youtube_ytdlp"
  description = "Native host for downloading YouTube videos with yt-dlp"
  path = (Get-Item -LiteralPath $exe).FullName
  type = "stdio"
  allowed_origins = @("chrome-extension://$ExtensionId/")
} | ConvertTo-Json -Depth 4
[IO.File]::WriteAllText($manifestPath, $manifest + "`n", $utf8NoBom)

# 7. register for Chrome, Edge, Brave, Vivaldi, Opera, Yandex and Chromium fallback
# (HKCU, no admin needed). Vivaldi key verified against prior working setup;
# Opera also reads the Chrome key, its own keys are added as well;
# Yandex uses both variants since its exact lookup is undocumented;
# Chromium/Chrome keys serve as fallback for all Chromium forks.
$browserKeys = @(
  "Google\Chrome",
  "Microsoft\Edge",
  "BraveSoftware\Brave-Browser",
  "Vivaldi",
  "Opera Software\Opera Stable",
  "Opera Software",
  "Chromium",
  "Yandex\YandexBrowser",
  "Yandex"
)
foreach ($browser in $browserKeys) {
  $key = "HKCU:\Software\$browser\NativeMessagingHosts\com.fengj.youtube_ytdlp"
  New-Item -Path $key -Force | Out-Null
  Set-ItemProperty -Path $key -Name '(Default)' -Value $manifestPath
}

# 8. persist YTDLP_PATH / FFMPEG_PATH / YTDLP_HOST_PYTHON
if (-not [string]::IsNullOrWhiteSpace($YtDlpPath)) {
  [Environment]::SetEnvironmentVariable("YTDLP_PATH", $YtDlpPath, "User")
}
if (-not [string]::IsNullOrWhiteSpace($FfmpegPath)) {
  [Environment]::SetEnvironmentVariable("FFMPEG_PATH", $FfmpegPath, "User")
}

Write-Host "Installed native host manifest:"
Write-Host $manifestPath
Write-Host "Extension ID:"
Write-Host $ExtensionId
Write-Host "Host Python:"
Write-Host $launcherPython
if (-not [string]::IsNullOrWhiteSpace($YtDlpPath)) {
  Write-Host "yt-dlp path:"
  Write-Host $YtDlpPath
}
if (-not [string]::IsNullOrWhiteSpace($FfmpegPath)) {
  Write-Host "ffmpeg path:"
  Write-Host $FfmpegPath
}
Write-Host "Load the unpacked extension from the repository root, then restart the browser."
