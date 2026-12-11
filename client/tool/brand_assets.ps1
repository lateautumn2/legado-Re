# Generate native icons and launch assets from the approved SVG.
# Run with Windows PowerShell (WPF): powershell -STA -File client/tool/brand_assets.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationCore, WindowsBase
$client = Split-Path -Parent $PSScriptRoot
$app = Join-Path $client 'apps/reader_app'
[xml]$svg = [IO.File]::ReadAllText((Join-Path $client 'packages/feature_settings/assets/reading_re_logo.svg'))
$group = $svg.DocumentElement.SelectSingleNode("*[local-name()='g']")
$accent = $svg.DocumentElement.SelectSingleNode("*[local-name()='path']")
$cut = $svg.SelectSingleNode("//*[local-name()='mask' and @id='joined-cutout']/*[local-name()='path']")
$view = $svg.DocumentElement.GetAttribute('viewBox').Split(' ')
$vw = [double]$view[2]
$vh = [double]$view[3]
$marks = foreach ($node in $group.ChildNodes) {
    if ($node.LocalName -ne 'path') { continue }
    $shape = [System.Windows.Media.Geometry]::Parse($node.GetAttribute('d'))
    if ($node.HasAttribute('mask')) {
        $shape = [System.Windows.Media.Geometry]::Combine(
            $shape, [System.Windows.Media.Geometry]::Parse($cut.GetAttribute('d')),
            [System.Windows.Media.GeometryCombineMode]::Exclude, $null
        )
    }
    $shape
}
$ribbon = [System.Windows.Media.Geometry]::Parse($accent.GetAttribute('d'))
$paper = '#F5F4F0'

function Brush($hex) {
    [System.Windows.Media.SolidColorBrush]::new(
        [System.Windows.Media.ColorConverter]::ConvertFromString($hex)
    )
}
function Logo([int]$w,[int]$h,[double]$fraction=1,[string]$bg='', [switch]$night,[switch]$round) {
    $visual = [System.Windows.Media.DrawingVisual]::new()
    $dc = $visual.RenderOpen()
    try {
        if ($bg) {
            $radius = if ($round) { $w * 0.20 } else { 0 }
            $dc.DrawRoundedRectangle((Brush $bg), $null, [System.Windows.Rect]::new(0,0,$w,$h), $radius,$radius)
        }
        $z = [Math]::Min($w*$fraction/$vw,$h/$vh)
        $dc.PushTransform([System.Windows.Media.MatrixTransform]::new(
            $z,0,0,$z,($w-$vw*$z)/2,($h-$vh*$z)/2
        ))
        $teal = Brush $(if($night){'#9AC6BB'}else{$group.GetAttribute('fill')})
        $gold = Brush $(if($night){'#E1A775'}else{$accent.GetAttribute('fill')})
        foreach($mark in $marks) { $dc.DrawGeometry($teal,$null,$mark) }
        $dc.DrawGeometry($gold,$null,$ribbon)
        $dc.Pop()
    } finally { $dc.Close() }
    $bmp = [System.Windows.Media.Imaging.RenderTargetBitmap]::new($w,$h,96,96,[System.Windows.Media.PixelFormats]::Pbgra32)
    $bmp.Render($visual)
    # iOS requires an opaque app icon, without an alpha channel.
    $frame = if ($bg -and !$round) {
        [System.Windows.Media.Imaging.FormatConvertedBitmap]::new($bmp,[System.Windows.Media.PixelFormats]::Bgr24,$null,0)
    } else { $bmp }
    $enc = [System.Windows.Media.Imaging.PngBitmapEncoder]::new()
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($frame))
    $mem = [IO.MemoryStream]::new()
    try { $enc.Save($mem); return ,($mem.ToArray()) } finally { $mem.Dispose() }
}
function Png([string]$name,[byte[]]$pixels) {
    $target = Join-Path $app $name
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target)) | Out-Null
    [IO.File]::WriteAllBytes($target,$pixels)
}

$res='android/app/src/main/res'
foreach($dir in @('mdpi','hdpi','xhdpi','xxhdpi','xxxhdpi')) {
    $px=@{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}[$dir]
    Png "$res/mipmap-$dir/ic_launcher.png" (Logo $px $px .81 $paper -round)
}
Png "$res/drawable-nodpi/reading_re_icon_foreground.png" (Logo 432 432 .67)
Png "$res/drawable-xxxhdpi/reading_re_launch_logo.png" (Logo 576 336)
Png "$res/drawable-night-xxxhdpi/reading_re_launch_logo.png" (Logo 576 336 -night)
Png "$res/drawable-nodpi/reading_re_system_splash.png" (Logo 864 864 .60)
Png "$res/drawable-night-nodpi/reading_re_system_splash.png" (Logo 864 864 .60 -night)

$xc='ios/Runner/Assets.xcassets'
$icons="$xc/AppIcon.appiconset"
foreach($entry in (Get-Content (Join-Path $app "$icons/Contents.json") -Raw | ConvertFrom-Json).images) {
    $p=[double]::Parse($entry.size.Split('x')[0],[Globalization.CultureInfo]::InvariantCulture)
    $px=[int]($p * [int]$entry.scale.TrimEnd('x'))
    Png "$icons/$($entry.filename)" (Logo $px $px .81 $paper)
}
foreach($n in 1..3) {
    $tail=if($n -eq 1){''}else{"@${n}x"}
    Png "$xc/LaunchImage.imageset/LaunchImage$tail.png" (Logo (144*$n) (84*$n))
    Png "$xc/LaunchImage.imageset/LaunchImageDark$tail.png" (Logo (144*$n) (84*$n) -night)
}

$sizes = @(16,24,32,48,64,128,256)
$payload = foreach($px in $sizes) { ,(Logo $px $px .85 $paper -round) }
$writer=[IO.BinaryWriter]::new([IO.File]::Create((Join-Path $app 'windows/runner/resources/app_icon.ico')))
try {
    $writer.Write([uint16]0); $writer.Write([uint16]1); $writer.Write([uint16]$sizes.Count)
    $offset=6+16*$sizes.Count
    for($i=0;$i -lt $sizes.Count;$i++) {
        $side=[byte]($sizes[$i]%256)
        $writer.Write($side); $writer.Write($side); $writer.Write([byte]0); $writer.Write([byte]0)
        $writer.Write([uint16]1); $writer.Write([uint16]32); $writer.Write([uint32]$payload[$i].Length); $writer.Write([uint32]$offset)
        $offset += $payload[$i].Length
    }
    foreach($item in $payload) { $writer.Write([byte[]]$item) }
} finally { $writer.Dispose() }
Write-Output 'Generated Reading Re icons and splash images.'
