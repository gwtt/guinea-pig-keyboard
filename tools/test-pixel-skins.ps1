param([string]$Executable)

$ErrorActionPreference = 'Stop'
if (-not $Executable) { $Executable = Join-Path $PSScriptRoot '../dist/WheekKeys.exe' }
if (-not (Test-Path -LiteralPath $Executable)) { throw 'Run build.ps1 before testing pixel skins.' }
$Executable = (Resolve-Path -LiteralPath $Executable).Path
$assetRoot = Join-Path $PSScriptRoot '../assets'
$package = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Executable))
function Assert-EmbeddedAsset($file, $resourceName) {
    $stream = $package.GetManifestResourceStream($resourceName)
    if ($null -eq $stream) { throw "Missing packaged artwork: $resourceName" }
    try {
        if ((Get-FileHash -LiteralPath $file).Hash -ne (Get-FileHash -InputStream $stream).Hash) {
            throw "Packaged artwork differs from shared source: $resourceName"
        }
    } finally { $stream.Dispose() }
}
foreach ($file in 'avatar.png', 'qq-group.png', 'keyboard-layout.txt', 'cursor-roles.txt', 'pixel/doze.txt') {
    Assert-EmbeddedAsset (Join-Path $assetRoot $file) ([IO.Path]::GetFileName($file))
}
$prefixes = @{ 'pixel' = 'pixel-'; 'pixel/coats' = 'coat-'; 'drawn' = 'drawn-' }
foreach ($dir in $prefixes.Keys) {
    foreach ($asset in Get-ChildItem -LiteralPath (Join-Path $assetRoot $dir) -Filter '*.png' -File) {
        Assert-EmbeddedAsset $asset.FullName ($prefixes[$dir] + $asset.Name)
    }
}
foreach ($asset in Get-ChildItem -LiteralPath (Join-Path $assetRoot 'cursors') -File -Recurse | Where-Object { $_.Extension -in '.png', '.ani' }) {
    Assert-EmbeddedAsset $asset.FullName ('cursor-' + $asset.Directory.Name + '-' + $asset.Name)
}
$cursorType = $package.GetType('WheekKeys.CursorTheme', $true)
$staticFlags = [Reflection.BindingFlags]'Static,NonPublic'
$instanceFlags = [Reflection.BindingFlags]'Instance,NonPublic'
$systemRoles = $cursorType.GetField('SystemRoles', $staticFlags).GetValue($null)
$artRoles = @($cursorType.GetField('PixelRoles', $staticFlags).GetValue($null) | ForEach-Object {
    $_.GetType().GetField('Role', $instanceFlags).GetValue($_)
})
foreach ($theme in Get-ChildItem -LiteralPath (Join-Path $assetRoot 'cursors') -Directory) {
    $artwork = @(Get-ChildItem -LiteralPath $theme.FullName -Filter '*.png' -File | Select-Object -ExpandProperty BaseName)
    if ((Compare-Object $artRoles $artwork) -or (Compare-Object @($systemRoles.Values) $artwork)) {
        throw "Cursor role table differs from artwork in $($theme.Name)"
    }
}
Write-Output 'PASS: packaged artwork, cursor roles and shared tables match both themes'
$frameworkDir = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319'
if (-not (Test-Path -LiteralPath (Join-Path $frameworkDir 'csc.exe'))) {
    $frameworkDir = Join-Path $env:WINDIR 'Microsoft.NET/Framework/v4.0.30319'
}
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('wheek-pixel-smoke-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $scratch
$testExe = Join-Path $scratch 'PixelSkinSmokeTest.exe'
$penTestExe = Join-Path $scratch 'PenInputSmokeTest.exe'
try {
    $arguments = @('/nologo', '/codepage:65001', "/out:$testExe", '/reference:System.Core.dll',
        '/reference:System.IO.Compression.dll', '/reference:System.Drawing.dll', '/reference:System.Windows.Forms.dll', '/reference:System.Xaml.dll')
    foreach ($assembly in 'WindowsBase', 'PresentationCore', 'PresentationFramework') {
        $arguments += '/reference:' + (Join-Path $frameworkDir "WPF/$assembly.dll")
    }
    & (Join-Path $frameworkDir 'csc.exe') @arguments (Join-Path $PSScriptRoot 'PixelSkinSmokeTest.cs')
    if ($LASTEXITCODE -ne 0) { throw 'Pixel skin test compilation failed.' }
    & $testExe $Executable
    if ($LASTEXITCODE -ne 0) { throw 'Pixel skin smoke test failed.' }
    $penArguments = @('/nologo', '/codepage:65001', "/out:$penTestExe")
    foreach ($assembly in 'WindowsBase', 'PresentationCore', 'PresentationFramework') {
        $penArguments += '/reference:' + (Join-Path $frameworkDir "WPF/$assembly.dll")
    }
    & (Join-Path $frameworkDir 'csc.exe') @penArguments (Join-Path $PSScriptRoot '../src/PenInput.cs') (Join-Path $PSScriptRoot '../src/PetReactions.cs') (Join-Path $PSScriptRoot 'PenInputSmokeTest.cs')
    if ($LASTEXITCODE -ne 0) { throw 'Pen and reaction test compilation failed.' }
    & $penTestExe
    if ($LASTEXITCODE -ne 0) { throw 'Pen and reaction smoke test failed.' }
}
finally {
    if (Test-Path -LiteralPath $penTestExe) { Remove-Item -LiteralPath $penTestExe }
    if (Test-Path -LiteralPath $testExe) { Remove-Item -LiteralPath $testExe }
    if (@(Get-ChildItem -LiteralPath $scratch -Force).Count -eq 0) { Remove-Item -LiteralPath $scratch }
}
