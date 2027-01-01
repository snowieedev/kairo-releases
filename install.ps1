$ErrorActionPreference = "Stop"

$Repo = "snowieedev/kairo-releases"
$InstallDir = if ($env:KAIRO_INSTALL_DIR) { $env:KAIRO_INSTALL_DIR } else { Join-Path $env:LOCALAPPDATA "Kairo\bin" }
$BinPath = Join-Path $InstallDir "kairo.exe"

function Get-TargetAsset {
  $arch = ($env:PROCESSOR_ARCHITECTURE | ForEach-Object { $_.ToLowerInvariant() })
  switch ($arch) {
    "amd64" { return "kairo-windows-x64.exe" }
    "x64"   { return "kairo-windows-x64.exe" }
    "arm64" { return "kairo-windows-x64.exe" }
    default { return "kairo-windows-x64.exe" }
  }
}

function Ensure-UserPath([string]$Dir) {
  $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
  $parts = @()
  if ($userPath) {
    $parts = $userPath -split ";" | Where-Object { $_ -and $_.Trim() -ne "" }
  }
  $already = $parts | Where-Object { $_.TrimEnd("\") -ieq $Dir.TrimEnd("\") }
  if (-not $already) {
    $newUserPath = if ($userPath -and $userPath.Trim() -ne "") { "$userPath;$Dir" } else { $Dir }
    [Environment]::SetEnvironmentVariable("Path", $newUserPath, "User")
    Write-Host "Added $Dir to your User PATH."
  }
  if (-not (($env:Path -split ";") | Where-Object { $_.TrimEnd("\") -ieq $Dir.TrimEnd("\") })) {
    $env:Path = "$Dir;$env:Path"
  }
}

New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

$asset = Get-TargetAsset
$baseUrl = "https://github.com/$Repo/releases/latest/download"
$assetUrl = "$baseUrl/$asset"
$sumsUrl = "$baseUrl/SHA256SUMS"

$tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("kairo-bin-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

try {
  Write-Host "Installing Kairo into $InstallDir..."
  $tmpAsset = Join-Path $tmpDir $asset
  try {
    Invoke-WebRequest -Uri $assetUrl -OutFile $tmpAsset -UseBasicParsing
  } catch {
    throw "Failed to download $asset from $assetUrl. Check your internet connection or download manually at https://github.com/$Repo/releases."
  }

  try {
    $tmpSums = Join-Path $tmpDir "SHA256SUMS"
    Invoke-WebRequest -Uri $sumsUrl -OutFile $tmpSums -UseBasicParsing
    $line = Get-Content $tmpSums | Where-Object { $_ -match ("\s" + [regex]::Escape($asset) + "$") } | Select-Object -First 1
    if ($line) {
      $expected = ($line -split "\s+")[0].Trim().ToLowerInvariant()
      $actual = (Get-FileHash -Path $tmpAsset -Algorithm SHA256).Hash.ToLowerInvariant()
      if ($expected -and ($actual -ne $expected)) {
        throw "Checksum mismatch for $asset (expected $expected, got $actual)."
      }
      Write-Host "Verified SHA256 checksum for $asset."
    }
  } catch {
    if ($_.Exception.Message -like "Checksum mismatch*") { throw }
  }
  Move-Item -Path $tmpAsset -Destination $BinPath -Force
} finally {
  Remove-Item -Path $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
}

Ensure-UserPath $InstallDir

Write-Host ""
Write-Host "Installed Kairo to $BinPath"
& $BinPath --version
Write-Host "If 'kairo' is not recognized in an existing terminal, open a new PowerShell window."
