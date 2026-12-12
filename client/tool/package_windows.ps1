[CmdletBinding()]
param(
  [Parameter(Mandatory)][string] $BuildDirectory,
  [Parameter(Mandatory)][ValidatePattern('^[1-9][0-9]*\.[0-9]{2}\.[0-9]{6}\z')][string] $Tag,
  [Parameter(Mandatory)][string] $OutputDirectory
)
$ErrorActionPreference = 'Stop'
$build = (Resolve-Path -LiteralPath $BuildDirectory).Path
$exe = Join-Path $build 'reader_app.exe'
$required = @('reader_app.exe', 'flutter_windows.dll', 'data/icudtl.dat', 'data/app.so')
foreach ($name in $required) {
  $file = Get-Item -LiteralPath (Join-Path $build $name)
  if ($file.PSIsContainer -or $file.Length -eq 0) { throw "Missing or empty $name" }
}
if (!(Test-Path -LiteralPath (Join-Path $build 'data/flutter_assets') -PathType Container)) {
  throw 'Missing Flutter assets directory'
}

$reader = [System.IO.BinaryReader]::new([System.IO.File]::OpenRead($exe))
try {
  if ($reader.ReadUInt16() -ne 0x5a4d) { throw 'Not a Windows executable' }
  $reader.BaseStream.Position = 0x3c
  $offset = $reader.ReadInt32()
  if ($offset -lt 0 -or $offset -gt $reader.BaseStream.Length - 6) {
    throw 'Invalid PE header'
  }
  $reader.BaseStream.Position = $offset
  if ($reader.ReadUInt32() -ne 0x00004550 -or $reader.ReadUInt16() -ne 0x8664) {
    throw 'Expected an x64 Windows executable'
  }
} finally {
  $reader.Dispose()
}

$version = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($exe)
if ($version.ProductVersion -cne $Tag -or $version.FileVersion -cne $Tag) {
  throw "Runner version does not match tag $Tag"
}
$major, $year, $date = $Tag.Split('.')
$actual = @($version.FileMajorPart, $version.FileMinorPart, $version.FileBuildPart, $version.FilePrivatePart) -join '.'
$expected = @([int]$major, [int]$year, [int]$date.Substring(0,4), [int]$date.Substring(4,2)) -join '.'
if ($actual -ne $expected) { throw "Fixed PE version mismatch: $actual vs $expected" }

# Use official app-local x64 CRT redistributables from the build toolchain.
$vswhere = Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or !$vs) { throw 'Visual Studio x64 C++ toolchain not found' }
$redistRoot = Join-Path $vs 'VC/Redist/MSVC'
$crtDirectory = Get-ChildItem -LiteralPath $redistRoot -Directory |
  Where-Object Name -Match '^\d+\.\d+\.\d+(?:\.\d+)?$' |
  Sort-Object { [version]$_.Name } -Descending |
  ForEach-Object {
    Join-Path $_.FullName 'x64/Microsoft.VC143.CRT'
    Join-Path $_.FullName 'x64/Microsoft.VC145.CRT'
  } |
  Where-Object { Test-Path -LiteralPath $_ -PathType Container } |
  Select-Object -First 1
if (!$crtDirectory) { throw 'Visual Studio x64 redistributable CRT not found' }

$stage = Join-Path ([System.IO.Path]::GetTempPath()) ('reading-re-windows-' + [guid]::NewGuid().ToString('N'))
[System.IO.Directory]::CreateDirectory($stage) | Out-Null
Get-ChildItem -LiteralPath $build -File |
  Where-Object Extension -In @('.exe', '.dll') |
  ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $stage }
Copy-Item -LiteralPath (Join-Path $build 'data') -Destination $stage -Recurse
Get-ChildItem -LiteralPath $crtDirectory -File -Filter '*.dll' |
  ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $stage }
$required += @('msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll')
foreach ($name in $required) {
  if (!(Test-Path -LiteralPath (Join-Path $stage $name) -PathType Leaf)) { throw "Incomplete bundle: $name" }
}

[System.IO.Directory]::CreateDirectory([System.IO.Path]::GetFullPath($OutputDirectory)) | Out-Null
$output = Join-Path ([System.IO.Path]::GetFullPath($OutputDirectory)) "Reading-Re-$Tag-windows-x64.zip"
if (Test-Path -LiteralPath $output) { throw "Refusing to overwrite $output" }
[System.IO.Compression.ZipFile]::CreateFromDirectory(
  $stage, $output, [System.IO.Compression.CompressionLevel]::Optimal, $false
)
$zip = [System.IO.Compression.ZipFile]::OpenRead($output)
try {
  $entries = @($zip.Entries | Where-Object Length -GT 0 | ForEach-Object { $_.FullName.Replace('\', '/') })
  foreach ($name in $required) {
    if ($entries -notcontains $name) { throw "ZIP is missing $name" }
  }
  if (!($entries -like 'data/flutter_assets/*')) { throw 'ZIP is missing Flutter assets' }
} finally {
  $zip.Dispose()
}
Write-Host "Verified Windows x64 bundle: $output"