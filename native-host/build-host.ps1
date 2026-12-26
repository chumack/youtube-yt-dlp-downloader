param(
  [string]$PublishDir = (Join-Path $PSScriptRoot "publish")
)

$ErrorActionPreference = "Stop"

$pythonHint = 'or use the Python host instead: powershell -ExecutionPolicy Bypass -File .\native-host\python-host\install-python-host.ps1'

if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
  throw "dotnet (.NET 8 SDK) not found in PATH. Install it from https://dotnet.microsoft.com/download, $pythonHint"
}

$sdkList = @(dotnet --list-sdks 2>$null | Where-Object { $_ -match '^\d' })
if ($sdkList.Count -eq 0) {
  throw "Only the .NET runtime is installed - no .NET SDK was found. Install the .NET 8 SDK from https://dotnet.microsoft.com/download, $pythonHint"
}

dotnet publish (Join-Path $PSScriptRoot "native-host.csproj") -c Release -o $PublishDir
if ($LASTEXITCODE -ne 0) {
  throw "dotnet publish failed (exit code $LASTEXITCODE). Install the .NET 8 SDK $pythonHint"
}

if (-not (Test-Path -LiteralPath (Join-Path $PublishDir "YouTubeYtDlpHost.exe"))) {
  throw "dotnet publish did not produce YouTubeYtDlpHost.exe in $PublishDir. $pythonHint"
}

Write-Host "Published host to $PublishDir"
