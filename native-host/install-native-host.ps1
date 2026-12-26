param(
  [string]$ExtensionId = "lgdfehfacdnpknkphkfmmollklciaaal",
  [string]$PublishDir = (Join-Path $PSScriptRoot "publish"),
  [string]$YtDlpPath = ""
)

$ErrorActionPreference = "Stop"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

if (-not (Test-Path -LiteralPath $PublishDir)) {
  throw "Publish directory not found: $PublishDir. Run build-host.ps1 first."
}

$exe = Get-ChildItem -LiteralPath $PublishDir -Filter "YouTubeYtDlpHost.exe" -File | Select-Object -First 1
if (-not $exe) {
  throw "YouTubeYtDlpHost.exe not found in $PublishDir. Build the host first, or install the Python host instead: .\python-host\install-python-host.ps1"
}

if ([string]::IsNullOrWhiteSpace($YtDlpPath)) {
  $cmd = Get-Command yt-dlp -ErrorAction SilentlyContinue
  if ($cmd) {
    $YtDlpPath = $cmd.Source
  }
}

$manifestPath = Join-Path $PublishDir "com.fengj.youtube_ytdlp.json"
$manifest = [ordered]@{
  name = "com.fengj.youtube_ytdlp"
  description = "Native host for downloading YouTube videos with yt-dlp"
  path = $exe.FullName
  type = "stdio"
  allowed_origins = @("chrome-extension://$ExtensionId/")
} | ConvertTo-Json -Depth 4
# Chrome rejects a native host manifest with a UTF-8 BOM; write without one.
[IO.File]::WriteAllText($manifestPath, $manifest + "`n", $utf8NoBom)

# Register for Chromium browsers under HKCU (no admin needed).
# Using the registry provider (not reg.exe) handles paths with spaces or '&'.
# Opera also reads the Chrome key; Yandex uses both variants since its
# exact lookup is undocumented; the rest use their vendor keys.
$browserKeys = @(
  "Google\Chrome",
  "Chromium",
  "Microsoft\Edge",
  "BraveSoftware\Brave-Browser",
  "Vivaldi",
  "Opera Software\Opera Stable",
  "Opera Software",
  "Yandex\YandexBrowser",
  "Yandex"
)
foreach ($browser in $browserKeys) {
  $key = "HKCU:\Software\$browser\NativeMessagingHosts\com.fengj.youtube_ytdlp"
  New-Item -Path $key -Force | Out-Null
  Set-ItemProperty -Path $key -Name '(Default)' -Value $manifestPath
}

if (-not [string]::IsNullOrWhiteSpace($YtDlpPath)) {
  [Environment]::SetEnvironmentVariable("YTDLP_PATH", $YtDlpPath, "User")
} else {
  Write-Warning "yt-dlp was not found in PATH. Install yt-dlp or set YTDLP_PATH before downloading."
}
if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue) -and
    -not [Environment]::GetEnvironmentVariable("FFMPEG_PATH", "User")) {
  Write-Warning "ffmpeg was not found in PATH. Merging video+audio will fail; install ffmpeg or set FFMPEG_PATH."
}

Write-Host "Installed native host manifest:"
Write-Host $manifestPath
Write-Host "Extension ID:"
Write-Host $ExtensionId
if (-not [string]::IsNullOrWhiteSpace($YtDlpPath)) {
  Write-Host "yt-dlp path:"
  Write-Host $YtDlpPath
}
Write-Host "Restart the browser, then reload the extension."
