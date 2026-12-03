param(
    [string]$Executable = (Join-Path $PSScriptRoot '../dist/WheekKeys.exe'),
    [string]$OutputPath = (Join-Path $PSScriptRoot '../assets/pixel/panel-coats.png')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationCore, WindowsBase
$app = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Executable)))
$skins = $app.GetType('WheekKeys.PetSkin').GetField('All').GetValue($null)
$portrait = $app.GetType('WheekKeys.PixelPetScene').GetMethod('Portrait', [Reflection.BindingFlags]'Static, Public, NonPublic')
$width = 72
$height = 64
$columns = 8
$visual = [Windows.Media.DrawingVisual]::new()
[Windows.Media.RenderOptions]::SetBitmapScalingMode($visual, 'NearestNeighbor')
$drawing = $visual.RenderOpen()
try {
    for ($i = 0; $i -lt $skins.Length; $i++) {
        $image = $portrait.Invoke($null, @($skins[$i]))
        $scale = [Math]::Min(($width - 2) / $image.Width, ($height - 2) / $image.Height)
        $w = [Math]::Round($image.Width * $scale)
        $h = [Math]::Round($image.Height * $scale)
        $x = ($i % $columns) * $width + [Math]::Floor(($width - $w) / 2)
        $y = [Math]::Floor($i / $columns) * $height + [Math]::Floor(($height - $h) / 2)
        $drawing.DrawImage($image, [Windows.Rect]::new($x, $y, $w, $h))
    }
} finally { $drawing.Close() }
$sheet = [Windows.Media.Imaging.RenderTargetBitmap]::new($columns * $width,
    [Math]::Ceiling($skins.Length / $columns) * $height, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
$sheet.Render($visual)
$png = [Windows.Media.Imaging.PngBitmapEncoder]::new()
$png.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($sheet))
$stream = [IO.File]::Create($OutputPath)
try { $png.Save($stream) } finally { $stream.Dispose() }
