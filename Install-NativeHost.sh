#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Like Install-NativeHost.bat: prefer the C# host when an actual .NET SDK is
# present, otherwise fall back to the Python host (no compilation needed).
has_dotnet_sdk() {
  command -v dotnet >/dev/null 2>&1 &&
    dotnet --list-sdks 2>/dev/null | grep -Eq '^[0-9]'
}

has_python() {
  local bin
  for bin in python3 python; do
    if command -v "$bin" >/dev/null 2>&1 &&
       "$bin" -c 'import sys; assert sys.version_info >= (3, 8)' >/dev/null 2>&1; then
      return 0
    fi
  done
  return 1
}

if has_dotnet_sdk; then
  echo "Found .NET SDK - building the C# host."
  if "$ROOT_DIR/native-host/build-host.sh"; then
    "$ROOT_DIR/native-host/install-native-host.sh"
    exit 0
  fi
  echo "C# host build failed - falling back to the Python host." >&2
fi

if has_python; then
  echo ".NET SDK not found - using the Python host instead."
  "$ROOT_DIR/native-host/python-host/install-python-host.sh"
else
  echo "ERROR: neither a .NET SDK nor Python 3.8+ was found in PATH." >&2
  echo "Install Python 3.8+ with your package manager, then run this file again." >&2
  echo "Downloads also require yt-dlp and ffmpeg in PATH." >&2
  exit 1
fi
