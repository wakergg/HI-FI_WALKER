Add-Type -AssemblyName PresentationCore, System.Windows.Forms, System.Drawing

$folder = $PSScriptRoot
$tracks = @(Get-ChildItem -Path $folder -Filter *.mp3 | Sort-Object Name)
if ($tracks.Count -eq 0) { [System.Windows.Forms.MessageBox]::Show("Положите ваши .mp3 треки в папку с плеером и запустите HIFI WALKER снова!", "HIFI WALKER"); exit }

function New-ScratchSound {
    $sr = 22050; $sec = 0.42; $samples = [int]($sr * $sec)
    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    $bw.Write([Text.Encoding]::ASCII.GetBytes("RIFF")); $bw.Write([int](36 + $samples * 2))
    $bw.Write([Text.Encoding]::ASCII.GetBytes("WAVEfmt ")); $bw.Write([int]16); $bw.Write([int16]1); $bw.Write([int16]1)
    $bw.Write([int]$sr); $bw.Write([int]($sr * 2)); $bw.Write([int16]2); $bw.Write([int16]16)
    $bw.Write([Text.Encoding]::ASCII.GetBytes("data")); $bw.Write([int]($samples * 2))
    $phase = 0.0
    for ($i = 0; $i -lt $samples; $i++) {
        $t = $i / [double]$samples
        $freq = 260.0 + 980.0 * [Math]::Sin($t * [Math]::PI) * (1.0 - $t * 0.65)
        $phase += (2.0 * [Math]::PI * $freq) / $sr
        $env = [Math]::Sin($t * [Math]::PI) * 0.75
        $sig = ([Math]::Sin($phase) + 0.45 * [Math]::Sin($phase * 2.0) + 0.25 * [Math]::Sin($phase * 3.0)) * $env
        $bw.Write([int16]([Math]::Max(-32000, [Math]::Min(32000, $sig * 18000))))
    }
    $bw.Flush(); $ms.Position = 0
    return (New-Object System.Media.SoundPlayer($ms))
}

function Get-CoverData($mp3Path) {
    $bmp = $null
    try {
        $all = [System.IO.File]::ReadAllBytes($mp3Path)
        $max = [Math]::Min(524288, $all.Length - 4); $idx = -1
        for ($i = 0; $i -lt $max; $i++) {
            if (($all[$i] -eq 0xFF -and $all[$i+1] -eq 0xD8 -and $all[$i+2] -eq 0xFF) -or
                ($all[$i] -eq 0x89 -and $all[$i+1] -eq 0x50 -and $all[$i+2] -eq 0x4E -and $all[$i+3] -eq 0x47)) { $idx = $i; break }
        }
        if ($idx -ge 0) {
            $ms = New-Object System.IO.MemoryStream($all, $idx, ($all.Length - $idx))
            $raw = [System.Drawing.Image]::FromStream($ms)
            $bmp = New-Object System.Drawing.Bitmap(260, 260)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.DrawImage($raw, 0, 0, 260, 260); $g.Dispose(); $raw.Dispose(); $ms.Dispose()
        }
    } catch {}
    if (-not $bmp) {
        $bmp = New-Object System.Drawing.Bitmap(260, 260)
        $g2 = [System.Drawing.Graphics]::FromImage($bmp); $g2.Clear([System.Drawing.Color]::FromArgb(24, 32, 48))
        $p = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(56, 189, 248), 6)
        $g2.DrawEllipse($p, 30, 30, 200, 200); $g2.Dispose(); $p.Dispose()
    }
    $bestR = 56; $bestG = 189; $bestB = 248; $bestScore = -1.0
    for ($y = 20; $y -lt 240; $y += 16) {
        for ($x = 20; $x -lt 240; $x += 16) {
            $c = $bmp.GetPixel($x, $y)
            $mx = [Math]::Max($c.R, [Math]::Max($c.G, $c.B)); $mn = [Math]::Min($c.R, [Math]::Min($c.G, $c.B))
            $sat = if ($mx -gt 0) { ($mx - $mn) / [double]$mx } else { 0.0 }
            $lum = ($c.R + $c.G + $c.B) / 3.0
            if ($lum -gt 35 -and $lum -lt 235) {
                $score = $sat * 2.5 + ($lum / 255.0)
                if ($score -gt $bestScore) { $bestScore = $score; $bestR = $c.R; $bestG = $c.G; $bestB = $c.B }
            }
        }
    }
    if ($bestScore -lt 0.35) { $bestR = 226; $bestG = 232; $bestB = 240 }
    $px = New-Object System.Drawing.Bitmap(18, 18); $gp = [System.Drawing.Graphics]::FromImage($px); $gp.DrawImage($bmp, 0, 0, 18, 18); $gp.Dispose()
    $pixBmp = New-Object System.Drawing.Bitmap(260, 260); $gp2 = [System.Drawing.Graphics]::FromImage($pixBmp)
    $gp2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor; $gp2.DrawImage($px, 0, 0, 260, 260); $gp2.Dispose(); $px.Dispose()
    return @{ Bmp = $bmp; PixBmp = $pixBmp; Color = [System.Drawing.Color]::FromArgb($bestR, $bestG, $bestB) }
}

$coverMap = @{}
foreach ($t in $tracks) { $coverMap[$t.FullName] = Get-CoverData $t.FullName }
$form = New-Object System.Windows.Forms.Form
$form.Text = "HIFI WALKER"
$form.ClientSize = New-Object System.Drawing.Size(760, 520)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "None"
$form.BackColor = [System.Drawing.Color]::FromArgb(14, 18, 27)
$prop = $form.GetType().GetProperty("DoubleBuffered", [System.Reflection.BindingFlags]"Instance,NonPublic")
$prop.SetValue($form, $true, $null)

$gpWin = New-Object System.Drawing.Drawing2D.GraphicsPath
$r = 28; $w = 760; $h = 520
$gpWin.AddArc(0, 0, $r, $r, 180, 90); $gpWin.AddArc($w - $r, 0, $r, $r, 270, 90)
$gpWin.AddArc($w - $r, $h - $r, $r, $r, 0, 90); $gpWin.AddArc(0, $h - $r, $r, $r, 90, 90)
$gpWin.CloseFigure(); $form.Region = New-Object System.Drawing.Region($gpWin)

$script:player = New-Object System.Windows.Media.MediaPlayer
$script:vol = 0.75; $script:sfxEnabled = $true; $script:player.Volume = $script:vol
$script:scratchSfx = New-ScratchSound; $script:lastSfxTick = 0
$script:browseIdx = 0; $script:playIdx = -1; $script:paused = $false; $script:shuffle = $false
$script:doorOpen = 0.0; $script:targetDoor = 0.0; $script:discAngle = 0.0
$script:spinBoost = 0.0; $script:shelfOffset = 0.0
$script:accentColor = [System.Drawing.Color]::FromArgb(56, 189, 248)
$script:themes = @("AMBILIGHT", "PERSONA 3", "Y2K CHROME", "OLED", "BETA", "RETRO", "WALKMAN E507", "DJ MIXER")
$script:themeIdx = 0; $script:themeMenuOpen = $false; $script:previewThemeIdx = 0; $script:hpAnim = 0.0
$script:mode = "none"; $script:dragStart = [System.Drawing.Point]::Empty; $script:lastMouseAngle = 0.0
$rand = New-Object System.Random

$script:waveFile = Join-Path $folder "wave.json"
$script:waveScores = @{}
if (Test-Path $script:waveFile) {
    try {
        $rawJson = Get-Content $script:waveFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($pItem in $rawJson.PSObject.Properties) { $script:waveScores[$pItem.Name] = [int]$pItem.Value }
    } catch {}
}
foreach ($t in $tracks) { if (-not $script:waveScores.ContainsKey($t.Name)) { $script:waveScores[$t.Name] = 0 } }
function Save-WaveScores { $script:waveScores | ConvertTo-Json | Set-Content -Path $script:waveFile -Encoding UTF8 }

$script:playerB = New-Object System.Windows.Media.MediaPlayer
$script:deckAIdx = 0; $script:deckBIdx = if ($tracks.Count -gt 1) { 1 } else { 0 }
$script:deckBPaused = $true; $script:discBAngle = 0.0
$script:volA = 0.85; $script:volB = 0.85; $script:xfade = 0.5
$script:activePad = -1; $script:padFlash = 0

function Update-MixerVolumes {
    $gainA = [Math]::Min(1.0, (1.0 - $script:xfade) * 2.0) * $script:volA * $script:vol
    $gainB = [Math]::Min(1.0, $script:xfade * 2.0) * $script:volB * $script:vol
    $script:player.Volume = [Math]::Max(0.0, [Math]::Min(1.0, $gainA))
    $script:playerB.Volume = [Math]::Max(0.0, [Math]::Min(1.0, $gainB))
}

function Load-DeckB($idx) {
    $script:deckBIdx = Wrap $idx
    $script:playerB.Stop(); $script:playerB.Close()
    $script:playerB.Open([Uri]$tracks[$script:deckBIdx].FullName)
    Update-MixerVolumes
    $script:playerB.Play(); $script:deckBPaused = $false
}

function New-DrumPad($type) {
    $sr = 22050; $sec = 0.32; $samples = [int]($sr * $sec)
    $ms = New-Object System.IO.MemoryStream; $bw = New-Object System.IO.BinaryWriter($ms)
    $bw.Write([Text.Encoding]::ASCII.GetBytes("RIFF")); $bw.Write([int](36 + $samples * 2))
    $bw.Write([Text.Encoding]::ASCII.GetBytes("WAVEfmt ")); $bw.Write([int]16); $bw.Write([int16]1); $bw.Write([int16]1)
    $bw.Write([int]$sr); $bw.Write([int]($sr * 2)); $bw.Write([int16]2); $bw.Write([int16]16)
    $bw.Write([Text.Encoding]::ASCII.GetBytes("data")); $bw.Write([int]($samples * 2))
    $ph = 0.0; $rnd = New-Object System.Random($type * 77 + 13)
    for ($i = 0; $i -lt $samples; $i++) {
        $t = $i / [double]$samples; $sig = 0.0
        if ($type -eq 0) { $f = 150.0 * [Math]::Exp(-$t * 14.0) + 42.0; $ph += (2 * [Math]::PI * $f)/$sr; $sig = [Math]::Sin($ph) * [Math]::Exp(-$t * 8.0) }
        elseif ($type -eq 1) { $f = 210.0 * [Math]::Exp(-$t * 12.0); $ph += (2 * [Math]::PI * $f)/$sr; $sig = ([Math]::Sin($ph)*0.5 + ($rnd.NextDouble()*2 - 1)*0.7) * [Math]::Exp(-$t * 12.0) }
        elseif ($type -eq 2) { $sig = ($rnd.NextDouble()*2 - 1) * [Math]::Exp(-$t * 28.0) * 0.7 }
        elseif ($type -eq 3) { $f = 85.0 - 45.0 * $t; $ph += (2 * [Math]::PI * $f)/$sr; $sig = [Math]::Tanh([Math]::Sin($ph) * 2.5) * (1.0 - $t * 0.5) }
        elseif ($type -eq 4) { $f = if ($t -lt 0.14) { 680.0 } else { 520.0 }; $ph += (2 * [Math]::PI * $f)/$sr; $sig = ([Math]::Sin($ph) + 0.5*[Math]::Sin($ph*1.5)) * 0.75 }
        else { $f = 300.0 + 900.0 * [Math]::Sin($t * [Math]::PI); $ph += (2 * [Math]::PI * $f)/$sr; $sig = [Math]::Sin($ph) * [Math]::Sin($t * [Math]::PI) }
        $bw.Write([int16]([Math]::Max(-32000, [Math]::Min(32000, $sig * 24000))))
    }
    $bw.Flush(); $ms.Position = 0; return (New-Object System.Media.SoundPlayer($ms))
}
$script:padSounds = @(0..5 | ForEach-Object { New-DrumPad Add-Type -AssemblyName PresentationCore, System.Windows.Forms, System.Drawing

$folder = $PSScriptRoot
$tracks = @(Get-ChildItem -Path $folder -Filter *.mp3 | Sort-Object Name)
if ($tracks.Count -eq 0) { [System.Windows.Forms.MessageBox]::Show("Положите ваши .mp3 треки в папку с плеером и запустите HIFI WALKER снова!", "HIFI WALKER"); exit }

function New-ScratchSound {
    $sr = 22050; $sec = 0.42; $samples = [int]($sr * $sec)
    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    $bw.Write([Text.Encoding]::ASCII.GetBytes("RIFF")); $bw.Write([int](36 + $samples * 2))
    $bw.Write([Text.Encoding]::ASCII.GetBytes("WAVEfmt ")); $bw.Write([int]16); $bw.Write([int16]1); $bw.Write([int16]1)
    $bw.Write([int]$sr); $bw.Write([int]($sr * 2)); $bw.Write([int16]2); $bw.Write([int16]16)
    $bw.Write([Text.Encoding]::ASCII.GetBytes("data")); $bw.Write([int]($samples * 2))
    $phase = 0.0
    for ($i = 0; $i -lt $samples; $i++) {
        $t = $i / [double]$samples
        $freq = 260.0 + 980.0 * [Math]::Sin($t * [Math]::PI) * (1.0 - $t * 0.65)
        $phase += (2.0 * [Math]::PI * $freq) / $sr
        $env = [Math]::Sin($t * [Math]::PI) * 0.75
        $sig = ([Math]::Sin($phase) + 0.45 * [Math]::Sin($phase * 2.0) + 0.25 * [Math]::Sin($phase * 3.0)) * $env
        $bw.Write([int16]([Math]::Max(-32000, [Math]::Min(32000, $sig * 18000))))
    }
    $bw.Flush(); $ms.Position = 0
    return (New-Object System.Media.SoundPlayer($ms))
}

function Get-CoverData($mp3Path) {
    $bmp = $null
    try {
        $all = [System.IO.File]::ReadAllBytes($mp3Path)
        $max = [Math]::Min(524288, $all.Length - 4); $idx = -1
        for ($i = 0; $i -lt $max; $i++) {
            if (($all[$i] -eq 0xFF -and $all[$i+1] -eq 0xD8 -and $all[$i+2] -eq 0xFF) -or
                ($all[$i] -eq 0x89 -and $all[$i+1] -eq 0x50 -and $all[$i+2] -eq 0x4E -and $all[$i+3] -eq 0x47)) { $idx = $i; break }
        }
        if ($idx -ge 0) {
            $ms = New-Object System.IO.MemoryStream($all, $idx, ($all.Length - $idx))
            $raw = [System.Drawing.Image]::FromStream($ms)
            $bmp = New-Object System.Drawing.Bitmap(260, 260)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.DrawImage($raw, 0, 0, 260, 260); $g.Dispose(); $raw.Dispose(); $ms.Dispose()
        }
    } catch {}
    if (-not $bmp) {
        $bmp = New-Object System.Drawing.Bitmap(260, 260)
        $g2 = [System.Drawing.Graphics]::FromImage($bmp); $g2.Clear([System.Drawing.Color]::FromArgb(24, 32, 48))
        $p = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(56, 189, 248), 6)
        $g2.DrawEllipse($p, 30, 30, 200, 200); $g2.Dispose(); $p.Dispose()
    }
    $bestR = 56; $bestG = 189; $bestB = 248; $bestScore = -1.0
    for ($y = 20; $y -lt 240; $y += 16) {
        for ($x = 20; $x -lt 240; $x += 16) {
            $c = $bmp.GetPixel($x, $y)
            $mx = [Math]::Max($c.R, [Math]::Max($c.G, $c.B)); $mn = [Math]::Min($c.R, [Math]::Min($c.G, $c.B))
            $sat = if ($mx -gt 0) { ($mx - $mn) / [double]$mx } else { 0.0 }
            $lum = ($c.R + $c.G + $c.B) / 3.0
            if ($lum -gt 35 -and $lum -lt 235) {
                $score = $sat * 2.5 + ($lum / 255.0)
                if ($score -gt $bestScore) { $bestScore = $score; $bestR = $c.R; $bestG = $c.G; $bestB = $c.B }
            }
        }
    }
    if ($bestScore -lt 0.35) { $bestR = 226; $bestG = 232; $bestB = 240 }
    $px = New-Object System.Drawing.Bitmap(18, 18); $gp = [System.Drawing.Graphics]::FromImage($px); $gp.DrawImage($bmp, 0, 0, 18, 18); $gp.Dispose()
    $pixBmp = New-Object System.Drawing.Bitmap(260, 260); $gp2 = [System.Drawing.Graphics]::FromImage($pixBmp)
    $gp2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor; $gp2.DrawImage($px, 0, 0, 260, 260); $gp2.Dispose(); $px.Dispose()
    return @{ Bmp = $bmp; PixBmp = $pixBmp; Color = [System.Drawing.Color]::FromArgb($bestR, $bestG, $bestB) }
}

$coverMap = @{}
foreach ($t in $tracks) { $coverMap[$t.FullName] = Get-CoverData $t.FullName }
$form = New-Object System.Windows.Forms.Form
$form.Text = "HIFI WALKER"
$form.ClientSize = New-Object System.Drawing.Size(760, 520)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "None"
$form.BackColor = [System.Drawing.Color]::FromArgb(14, 18, 27)
$prop = $form.GetType().GetProperty("DoubleBuffered", [System.Reflection.BindingFlags]"Instance,NonPublic")
$prop.SetValue($form, $true, $null)

$gpWin = New-Object System.Drawing.Drawing2D.GraphicsPath
$r = 28; $w = 760; $h = 520
$gpWin.AddArc(0, 0, $r, $r, 180, 90); $gpWin.AddArc($w - $r, 0, $r, $r, 270, 90)
$gpWin.AddArc($w - $r, $h - $r, $r, $r, 0, 90); $gpWin.AddArc(0, $h - $r, $r, $r, 90, 90)
$gpWin.CloseFigure(); $form.Region = New-Object System.Drawing.Region($gpWin)

$script:player = New-Object System.Windows.Media.MediaPlayer
$script:vol = 0.75; $script:sfxEnabled = $true; $script:player.Volume = $script:vol
$script:scratchSfx = New-ScratchSound; $script:lastSfxTick = 0
$script:browseIdx = 0; $script:playIdx = -1; $script:paused = $false; $script:shuffle = $false
$script:doorOpen = 0.0; $script:targetDoor = 0.0; $script:discAngle = 0.0
$script:spinBoost = 0.0; $script:shelfOffset = 0.0
$script:accentColor = [System.Drawing.Color]::FromArgb(56, 189, 248)
$script:themes = @("AMBILIGHT", "PERSONA 3", "Y2K CHROME", "OLED", "BETA", "RETRO", "WALKMAN E507", "DJ MIXER")
$script:themeIdx = 0; $script:themeMenuOpen = $false; $script:previewThemeIdx = 0; $script:hpAnim = 0.0
$script:mode = "none"; $script:dragStart = [System.Drawing.Point]::Empty; $script:lastMouseAngle = 0.0
$rand = New-Object System.Random

$script:waveFile = Join-Path $folder "wave.json"
$script:waveScores = @{}
if (Test-Path $script:waveFile) {
    try {
        $rawJson = Get-Content $script:waveFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($pItem in $rawJson.PSObject.Properties) { $script:waveScores[$pItem.Name] = [int]$pItem.Value }
    } catch {}
}
foreach ($t in $tracks) { if (-not $script:waveScores.ContainsKey($t.Name)) { $script:waveScores[$t.Name] = 0 } }
function Save-WaveScores { $script:waveScores | ConvertTo-Json | Set-Content -Path $script:waveFile -Encoding UTF8 }

$script:waveMode = $false; $script:waveMorph = 0.0; $script:scoredCurrent = $false
$script:waveHistory = New-Object System.Collections.Generic.List[int]

function Get-NextWaveTrack {
    $zeros = @(); $others = @()
    for ($i = 0; $i -lt $tracks.Count; $i++) {
        if ($script:waveHistory.Contains($i) -and $tracks.Count -gt 4) { continue }
        if ($script:waveScores[$tracks[$i].Name] -le 0) { $zeros += $i } else { $others += $i }
    }
    if ($zeros.Count -gt 0) { $pick = $zeros[$rand.Next(0, $zeros.Count)] }
    elseif ($others.Count -gt 0) {
        $pick = $others[0]; $best = 999999.0
        foreach ($idx in $others) {
            $val = $script:waveScores[$tracks[$idx].Name] + ($rand.NextDouble() * 1.5)
            if ($val -lt $best) { $best = $val; $pick = $idx }
        }
    } else { $pick = $rand.Next(0, $tracks.Count) }
    $script:waveHistory.Add($pick)
    if ($script:waveHistory.Count -gt [Math]::Min(8, [Math]::Max(1, $tracks.Count - 2))) { $script:waveHistory.RemoveAt(0) }
    return $pick
}

function Wrap($i) { $c = $tracks.Count; return (($i % $c) + $c) % $c }
function PlayTrack($idx) {
    $diffStep = ($idx - $script:browseIdx)
    if ($diffStep -ne 0) { $script:shelfOffset = [Math]::Max(-2.0, [Math]::Min(2.0, $diffStep)) }
    $script:spinBoost = if ($diffStep -lt 0) { -30.0 } else { 30.0 }
    $script:playIdx = Wrap $idx; $script:browseIdx = $script:playIdx
    $script:doorOpen = 0.0; $script:targetDoor = 1.0; $script:scoredCurrent = $false
    $script:accentColor = $coverMap[$tracks[$script:playIdx].FullName].Color
    $script:player.Stop(); $script:player.Close()
    $script:player.Open([Uri]$tracks[$script:playIdx].FullName); $script:player.Play(); $script:paused = $false
}

$bDark = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(11, 15, 23))
$bGray = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(148, 163, 184))
$bRed  = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(248, 113, 113))
$pGray = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(71, 85, 105), 2)
$fTop  = New-Object System.Drawing.Font("Consolas", 11, [System.Drawing.FontStyle]::Bold)
$fTit  = New-Object System.Drawing.Font("Segoe UI", 13, [System.Drawing.FontStyle]::Bold)
$fSub  = New-Object System.Drawing.Font("Consolas", 10)
$sfC   = New-Object System.Drawing.StringFormat; $sfC.Alignment = "Center"; $sfC.LineAlignment = "Center"
$form.Add_Paint({
    param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $tName = $script:themes[$script:themeIdx]
    if ($tName -eq "BETA") {
        $cBg = [System.Drawing.Color]::FromArgb(4, 9, 5); $cCard = [System.Drawing.Color]::FromArgb(10, 22, 12)
        $cTxt = [System.Drawing.Color]::FromArgb(187, 247, 208); $cAcc = [System.Drawing.Color]::FromArgb(34, 197, 94)
    } elseif ($tName -eq "RETRO") {
        $cBg = [System.Drawing.Color]::FromArgb(26, 22, 19); $cCard = [System.Drawing.Color]::FromArgb(42, 35, 30)
        $cTxt = [System.Drawing.Color]::FromArgb(254, 243, 199); $cAcc = [System.Drawing.Color]::FromArgb(245, 158, 11)
    } elseif ($tName -eq "PERSONA 3") {
        $cBg = [System.Drawing.Color]::FromArgb(8, 22, 48); $cCard = [System.Drawing.Color]::FromArgb(14, 38, 78)
        $cTxt = [System.Drawing.Color]::FromArgb(240, 249, 255); $cAcc = [System.Drawing.Color]::FromArgb(0, 212, 255)
    } elseif ($tName -eq "Y2K CHROME") {
        $cBg = [System.Drawing.Color]::FromArgb(36, 41, 49); $cCard = [System.Drawing.Color]::FromArgb(55, 63, 74)
        $cTxt = [System.Drawing.Color]::FromArgb(248, 250, 252); $cAcc = [System.Drawing.Color]::FromArgb(125, 211, 252)
    } elseif ($tName -eq "OLED") {
        $cBg = [System.Drawing.Color]::FromArgb(5, 5, 8); $cCard = [System.Drawing.Color]::FromArgb(16, 16, 22)
        $cTxt = [System.Drawing.Color]::FromArgb(245, 245, 247); $cAcc = $script:accentColor
    } else {
        $cBg = [System.Drawing.Color]::FromArgb(14, 18, 27); $cCard = [System.Drawing.Color]::FromArgb(24, 31, 46)
        $cTxt = [System.Drawing.Color]::FromArgb(248, 250, 252); $cAcc = $script:accentColor
    }

    $bCard = New-Object System.Drawing.SolidBrush($cCard); $bTxt = New-Object System.Drawing.SolidBrush($cTxt)
    $bAcc = New-Object System.Drawing.SolidBrush($cAcc); $pAcc = New-Object System.Drawing.Pen($cAcc, 2)
    $pVol = New-Object System.Drawing.Pen($cAcc, 5); $pShine = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(65, 255, 255, 255), 2)

    if ($tName -eq "DJ MIXER") {
        $g.Clear([System.Drawing.Color]::FromArgb(11, 14, 20))
        $pGold = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(245, 158, 11), 2)
        $bGold = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 158, 11))
        $pCyan = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(56, 189, 248), 2)
        $bCyan = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(56, 189, 248))
        $pPink = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(244, 63, 94), 2)
        $bPink = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(244, 63, 94))

        $gpOut = New-Object System.Drawing.Drawing2D.GraphicsPath
        $gpOut.AddArc(1, 1, 26, 26, 180, 90); $gpOut.AddArc(732, 1, 26, 26, 270, 90)
        $gpOut.AddArc(732, 492, 26, 26, 0, 90); $gpOut.AddArc(1, 492, 26, 26, 90, 90)
        $gpOut.CloseFigure(); $g.DrawPath($pGold, $gpOut); $gpOut.Dispose()

        $g.FillRectangle($bCard, 18, 12, 82, 26); $g.DrawRectangle($pGold, 18, 12, 82, 26)
        $g.DrawString("THEME", $fSub, $bGold, (New-Object System.Drawing.RectangleF(18, 12, 82, 26)), $sfC)
        $g.DrawString("HIFI WALKER // DUAL-DECK DJ MIXER CONSOLE", $fTop, $bGold, (New-Object System.Drawing.RectangleF(120, 12, 520, 26)), $sfC)
        $g.FillEllipse($bCard, 716, 10, 28, 28); $g.DrawString("X", $fTop, $bRed, 723, 15)

        $g.FillRectangle($bCard, 20, 48, 245, 345); $g.DrawRectangle($pCyan, 20, 48, 245, 345)
        $g.DrawString("DECK A", $fTop, $bCyan, 32, 56)
        $idxA = Wrap $script:playIdx; if ($idxA -lt 0) { $idxA = 0 }
        $tA = if ($tracks[$idxA].BaseName.Length -gt 22) { $tracks[$idxA].BaseName.Substring(0, 22) + ".." } else { $tracks[$idxA].BaseName }
        $g.DrawString($tA, $fSub, $bTxt, 32, 80)

        $stA = $g.Save(); $g.TranslateTransform(142.5, 196.0); $g.RotateTransform($script:discAngle)
        $gpA = New-Object System.Drawing.Drawing2D.GraphicsPath; $gpA.AddEllipse(-76, -76, 152, 152); $g.SetClip($gpA)
        $g.DrawImage($coverMap[$tracks[$idxA].FullName].Bmp, -76, -76, 152, 152)
        $g.ResetClip(); $gpA.Dispose(); $g.DrawEllipse($pCyan, -76, -76, 152, 152); $g.FillEllipse($bDark, -16, -16, 32, 32); $g.DrawEllipse($pCyan, -24, -24, 48, 48)
        $g.Restore($stA)

        $g.FillRectangle($bDark, 36, 300, 56, 36); $g.DrawRectangle($pGray, 36, 300, 56, 36); $g.DrawString("|<<", $fSub, $bTxt, (New-Object System.Drawing.RectangleF(36, 300, 56, 36)), $sfC)
        $g.FillRectangle($bDark, 102, 300, 82, 36); $g.DrawRectangle($pCyan, 102, 300, 82, 36); $g.DrawString($(if ($script:paused) { "PLAY A" } else { "PAUSE" }), $fSub, $bCyan, (New-Object System.Drawing.RectangleF(102, 300, 82, 36)), $sfC)
        $g.FillRectangle($bDark, 194, 300, 56, 36); $g.DrawRectangle($pGray, 194, 300, 56, 36); $g.DrawString(">>|", $fSub, $bTxt, (New-Object System.Drawing.RectangleF(194, 300, 56, 36)), $sfC)
        $posA = $script:player.Position; $g.DrawString(("{0:mm\:ss}" -f $posA), $fSub, $bCyan, (New-Object System.Drawing.RectangleF(36, 348, 214, 24)), $sfC)

        $g.FillRectangle($bCard, 277, 48, 206, 345); $g.DrawRectangle($pGold, 277, 48, 206, 345)
        $g.DrawString("CH A", $fSub, $bCyan, 302, 58); $g.DrawString("CH B", $fSub, $bPink, 422, 58)
        $g.FillRectangle($bDark, 314, 86, 12, 170); $g.DrawRectangle($pGray, 314, 86, 12, 170)
        $kyA = [int](256 - ($script:volA * 170)); $g.FillRectangle($bCyan, 302, ($kyA - 8), 36, 16)
        $g.FillRectangle($bDark, 434, 86, 12, 170); $g.DrawRectangle($pGray, 434, 86, 12, 170)
        $kyB = [int](256 - ($script:volB * 170)); $g.FillRectangle($bPink, 422, ($kyB - 8), 36, 16)

        $bGreen = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(34, 197, 94))
        $lvlA = if ($script:paused) { 1 } else { [int]($script:volA * $rand.Next(5, 13)) }
        $lvlB = if ($script:deckBPaused) { 1 } else { [int]($script:volB * $rand.Next(5, 13)) }
        for ($led = 0; $led -lt 12; $led++) {
            $ly = 244 - ($led * 13)
            $br = if ($led -ge 9) { $bPink } elseif ($led -ge 6) { $bGold } else { $bGreen }
            if ($led -lt $lvlA) { $g.FillRectangle($br, 358, $ly, 16, 9) } else { $g.FillRectangle($bDark, 358, $ly, 16, 9) }
            if ($led -lt $lvlB) { $g.FillRectangle($br, 386, $ly, 16, 9) } else { $g.FillRectangle($bDark, 386, $ly, 16, 9) }
        }
        $bGreen.Dispose()

        $g.DrawString("CROSSFADER", $fSub, $bGray, (New-Object System.Drawing.RectangleF(277, 290, 206, 20)), $sfC)
        $g.FillRectangle($bDark, 295, 322, 170, 12); $g.DrawRectangle($pGray, 295, 322, 170, 12)
        $xfX = [int](295 + ($script:xfade * 170)); $g.FillRectangle($bGold, ($xfX - 10), 310, 20, 36)
        $g.DrawString("A <----------> B", $fSub, $bGold, (New-Object System.Drawing.RectangleF(277, 354, 206, 20)), $sfC)

        $g.FillRectangle($bCard, 495, 48, 245, 345); $g.DrawRectangle($pPink, 495, 48, 245, 345)
        $g.DrawString("DECK B", $fTop, $bPink, 507, 56)
        $idxB = Wrap $script:deckBIdx
        $tB = if ($tracks[$idxB].BaseName.Length -gt 22) { $tracks[$idxB].BaseName.Substring(0, 22) + ".." } else { $tracks[$idxB].BaseName }
        $g.DrawString($tB, $fSub, $bTxt, 507, 80)

        $stB = $g.Save(); $g.TranslateTransform(617.5, 196.0); $g.RotateTransform($script:discBAngle)
        $gpB = New-Object System.Drawing.Drawing2D.GraphicsPath; $gpB.AddEllipse(-76, -76, 152, 152); $g.SetClip($gpB)
        $g.DrawImage($coverMap[$tracks[$idxB].FullName].Bmp, -76, -76, 152, 152)
        $g.ResetClip(); $gpB.Dispose(); $g.DrawEllipse($pPink, -76, -76, 152, 152); $g.FillEllipse($bDark, -16, -16, 32, 32); $g.DrawEllipse($pPink, -24, -24, 48, 48)
        $g.Restore($stB)

        $g.FillRectangle($bDark, 511, 300, 56, 36); $g.DrawRectangle($pGray, 511, 300, 56, 36); $g.DrawString("|<<", $fSub, $bTxt, (New-Object System.Drawing.RectangleF(511, 300, 56, 36)), $sfC)
        $g.FillRectangle($bDark, 577, 300, 82, 36); $g.DrawRectangle($pPink, 577, 300, 82, 36); $g.DrawString($(if ($script:deckBPaused) { "PLAY B" } else { "PAUSE" }), $fSub, $bPink, (New-Object System.Drawing.RectangleF(577, 300, 82, 36)), $sfC)
        $g.FillRectangle($bDark, 669, 300, 56, 36); $g.DrawRectangle($pGray, 669, 300, 56, 36); $g.DrawString(">>|", $fSub, $bTxt, (New-Object System.Drawing.RectangleF(669, 300, 56, 36)), $sfC)
        $posB = $script:playerB.Position; $g.DrawString(("{0:mm\:ss}" -f $posB), $fSub, $bPink, (New-Object System.Drawing.RectangleF(511, 348, 214, 24)), $sfC)

        $padNames = @("[1] KICK", "[2] SNARE", "[3] HI-HAT", "[4] BASS DROP", "[5] AIRHORN", "[6] SCRATCH")
        for ($pi = 0; $pi -lt 6; $pi++) {
            $px = 20 + ($pi * 121)
            $isHit = ($script:activePad -eq $pi -and $script:padFlash -gt 0)
            $g.FillRectangle($(if ($isHit) { $bGold } else { $bCard }), $px, 410, 113, 84)
            $g.DrawRectangle($pGold, $px, 410, 113, 84)
            $g.DrawString($padNames[$pi], $fSub, $(if ($isHit) { $bDark } else { $bTxt }), (New-Object System.Drawing.RectangleF($px, 410, 113, 84)), $sfC)
        }
        $pGold.Dispose(); $bGold.Dispose(); $pCyan.Dispose(); $bCyan.Dispose(); $pPink.Dispose(); $bPink.Dispose()
    } elseif ($tName -eq "WALKMAN E507") {
        $g.Clear([System.Drawing.Color]::FromArgb(10, 14, 22))
        $pOut = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(56, 189, 248), 2)
        $gpOut = New-Object System.Drawing.Drawing2D.GraphicsPath
        $gpOut.AddArc(1, 1, 26, 26, 180, 90); $gpOut.AddArc(732, 1, 26, 26, 270, 90)
        $gpOut.AddArc(732, 492, 26, 26, 0, 90); $gpOut.AddArc(1, 492, 26, 26, 90, 90)
        $gpOut.CloseFigure(); $g.DrawPath($pOut, $gpOut); $gpOut.Dispose(); $pOut.Dispose()

        $g.FillRectangle($bCard, 18, 14, 84, 26); $g.DrawRectangle($pAcc, 18, 14, 84, 26)
        $g.DrawString("THEME", $fSub, $bAcc, (New-Object System.Drawing.RectangleF(18, 14, 84, 26)), $sfC)
        $g.FillEllipse($bCard, 716, 12, 28, 28); $g.DrawString("X", $fTop, $bRed, 723, 17)

        $gpCase = New-Object System.Drawing.Drawing2D.GraphicsPath
        $gpCase.AddArc(115, 196, 128, 128, 90, 180); $gpCase.AddArc(427, 196, 128, 128, 270, 180); $gpCase.CloseFigure()
        $bAcr = New-Object System.Drawing.Drawing2D.LinearGradientBrush((New-Object System.Drawing.Point(115, 196)), (New-Object System.Drawing.Point(115, 324)), [System.Drawing.Color]::FromArgb(85, 226, 232, 240), [System.Drawing.Color]::FromArgb(25, 148, 163, 184))
        $pAcr = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(210, 226, 232, 240), 3)
        $g.FillPath($bAcr, $gpCase); $g.DrawPath($pAcr, $gpCase)

        $gpBody = New-Object System.Drawing.Drawing2D.GraphicsPath
        $gpBody.AddArc(124, 205, 110, 110, 90, 180); $gpBody.AddArc(432, 205, 110, 110, 270, 180); $gpBody.CloseFigure()
        $bMetal = New-Object System.Drawing.Drawing2D.LinearGradientBrush((New-Object System.Drawing.Point(124, 205)), (New-Object System.Drawing.Point(124, 315)), [System.Drawing.Color]::FromArgb(46, 94, 130), [System.Drawing.Color]::FromArgb(16, 38, 58))
        $pMetal = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(148, 210, 245), 1.5)
        $g.FillPath($bMetal, $gpBody); $g.DrawPath($pMetal, $gpBody)

        $g.SetClip($gpCase)
        $bGlare = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(30, 255, 255, 255))
        $g.FillPolygon($bGlare, @((New-Object System.Drawing.Point(155,196)), (New-Object System.Drawing.Point(255,196)), (New-Object System.Drawing.Point(210,324)), (New-Object System.Drawing.Point(120,324))))
        $pTopLine = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, 255, 255, 255), 2)
        $g.DrawLine($pTopLine, 175, 201, 495, 201); $pTopLine.Dispose(); $bGlare.Dispose()
        $g.ResetClip(); $gpCase.Dispose(); $gpBody.Dispose(); $bAcr.Dispose(); $pAcr.Dispose(); $bMetal.Dispose(); $pMetal.Dispose()

        $bNeck = New-Object System.Drawing.Drawing2D.LinearGradientBrush((New-Object System.Drawing.Point(525, 218)), (New-Object System.Drawing.Point(525, 302)), [System.Drawing.Color]::FromArgb(226, 232, 240), [System.Drawing.Color]::FromArgb(100, 116, 139))
        $pChrome = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(51, 65, 85), 2)
        $g.FillRectangle($bNeck, 526, 224, 34, 72); $g.DrawRectangle($pChrome, 526, 224, 34, 72)
        $g.FillRectangle($bNeck, 560, 216, 48, 88); $g.DrawRectangle($pChrome, 560, 216, 48, 88)
        for ($ny = 224; $ny -le 296; $ny += 8) { $g.DrawLine($pChrome, 564, $ny, 604, $ny) }
        $g.FillEllipse($bNeck, 594, 220, 44, 80); $g.DrawEllipse($pChrome, 594, 220, 44, 80)
        $g.DrawString("►||", $fSub, $bDark, (New-Object System.Drawing.RectangleF(596, 244, 40, 32)), $sfC)
        $g.DrawString("◄", $fSub, $bDark, 566, 220); $g.DrawString("►", $fSub, $bDark, 566, 282)
        $bNeck.Dispose(); $pChrome.Dispose()

        $bBtn = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(226, 232, 240))
        $pBtn = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(71, 85, 105), 1.5)
        $g.FillEllipse($bBtn, 464, 218, 18, 18); $g.DrawEllipse($pBtn, 464, 218, 18, 18)
        $g.FillEllipse($bBtn, 464, 284, 18, 18); $g.DrawEllipse($pBtn, 464, 284, 18, 18)
        $g.DrawString("W", $fSub, $bDark, 467, 219); $g.DrawString("S", $fSub, $bDark, 467, 285)
        $bBtn.Dispose(); $pBtn.Dispose()

        $i0 = Wrap $script:browseIdx; $pos = $script:player.Position
        $bOled = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 253, 255))
        $bOledDim = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(186, 230, 253))
        $bWmLogo = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(75, 226, 232, 240))
        $g.DrawString("SONY", $fTop, $bOledDim, 144, 252)
        $g.DrawString("W.", $fTit, $bWmLogo, 492, 248)
        $wTag = if ($script:waveMode) { "MY WAVE" } elseif ($script:shuffle) { "SHUFFLE" } else { "Network Walkman" }
        $g.DrawString("♪ $wTag", $fSub, $bOledDim, 206, 222)
        $sTitle = if ($tracks[$i0].BaseName.Length -gt 23) { $tracks[$i0].BaseName.Substring(0, 23) + ".." } else { $tracks[$i0].BaseName }
        $g.DrawString($sTitle, $fTit, $bOled, 206, 244)
        $stIcon = if ($script:paused) { "||" } else { "►" }
        $volPct = [int]([Math]::Round($script:vol * 100))
        $g.DrawString(("$stIcon {0:mm\:ss}  VOL:{1}%  {2:00}/{3:00}" -f $pos, $volPct, ($i0 + 1), $tracks.Count), $fSub, $bOledDim, 206, 276)
        $bOled.Dispose(); $bOledDim.Dispose(); $bWmLogo.Dispose()
    } else {
        $g.Clear($cBg)
        if ($tName -eq "BETA") {
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::None
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
            $pScan = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(14, 34, 197, 94), 1)
            for ($sy = 4; $sy -lt 518; $sy += 4) { $g.DrawLine($pScan, 2, $sy, 756, $sy) }
            $pScan.Dispose(); $g.DrawRectangle($pAcc, 1, 1, 757, 517); $g.DrawRectangle($pAcc, 3, 3, 753, 513)
        } else {
            if ($tName -eq "PERSONA 3") {
                $bSlash = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(18, 0, 212, 255))
                $g.FillPolygon($bSlash, @((New-Object System.Drawing.Point(520,0)), (New-Object System.Drawing.Point(660,0)), (New-Object System.Drawing.Point(440,520)), (New-Object System.Drawing.Point(300,520)))); $bSlash.Dispose()
            }
            $gpOut = New-Object System.Drawing.Drawing2D.GraphicsPath
            $r = 26; $w = 758; $h = 518
            $gpOut.AddArc(1, 1, $r, $r, 180, 90); $gpOut.AddArc($w - $r, 1, $r, $r, 270, 90)
            $gpOut.AddArc($w - $r, $h - $r, $r, $r, 0, 90); $gpOut.AddArc(1, $h - $r, $r, $r, 90, 90)
            $gpOut.CloseFigure(); $g.DrawPath($pAcc, $gpOut); $gpOut.Dispose()
        }

        $g.DrawString("HIFI WALKER", $fTop, $bAcc, 22, 14)
        $wCol = if ($script:waveMode) { $bAcc } else { $bGray }
        $g.FillRectangle($bCard, 495, 11, 118, 24)
        if ($script:waveMode) { $g.DrawRectangle($pAcc, 495, 11, 118, 24) } else { $g.DrawRectangle($pGray, 495, 11, 118, 24) }
        $g.DrawString($(if ($script:waveMode) { "WAVE: ON" } else { "WAVE: OFF" }), $fSub, $wCol, (New-Object System.Drawing.RectangleF(495, 11, 118, 24)), $sfC)
        $g.DrawString(("{0:00} / {1:00}" -f ((Wrap $script:browseIdx) + 1), $tracks.Count), $fTop, $bGray, 632, 14)
        $g.FillEllipse($bCard, 716, 10, 28, 28); $g.DrawString("X", $fTop, $bRed, 723, 15)

        $m = $script:waveMorph; $targetCx = 434.0; $targetCy = 116.0; $shiftPx = [int]($script:shelfOffset * 115)
        if ($m -lt 0.98) {
            $g.DrawArc($pAcc, 40, 145, 680, 140, 180, 180)
            $s2 = [int](104 * (1.0 - $m * 0.85)); $s1 = [int](138 * (1.0 - $m * 0.85))
            $xL2 = [int]($shiftPx + 34 + ($targetCx - 86) * $m); $yL2 = [int](86 + ($targetCy - 138) * $m)
            $xR2 = [int]($shiftPx + 622 + ($targetCx - 674) * $m); $yR2 = [int](86 + ($targetCy - 138) * $m)
            $xL1 = [int]($shiftPx + 136 + ($targetCx - 205) * $m); $yL1 = [int](56 + ($targetCy - 125) * $m)
            $xR1 = [int]($shiftPx + 486 + ($targetCx - 555) * $m); $yR1 = [int](56 + ($targetCy - 125) * $m)
            if ($s2 -gt 6) {
                $g.DrawImage($(if ($tName -eq "BETA") { $coverMap[$tracks[(Wrap ($script:browseIdx - 2))].FullName].PixBmp } else { $coverMap[$tracks[(Wrap ($script:browseIdx - 2))].FullName].Bmp }), $xL2, $yL2, $s2, $s2)
                $g.DrawImage($(if ($tName -eq "BETA") { $coverMap[$tracks[(Wrap ($script:browseIdx + 2))].FullName].PixBmp } else { $coverMap[$tracks[(Wrap ($script:browseIdx + 2))].FullName].Bmp }), $xR2, $yR2, $s2, $s2)
            }
            if ($s1 -gt 6) {
                $g.DrawImage($(if ($tName -eq "BETA") { $coverMap[$tracks[(Wrap ($script:browseIdx - 1))].FullName].PixBmp } else { $coverMap[$tracks[(Wrap ($script:browseIdx - 1))].FullName].Bmp }), $xL1, $yL1, $s1, $s1)
                $g.DrawImage($(if ($tName -eq "BETA") { $coverMap[$tracks[(Wrap ($script:browseIdx + 1))].FullName].PixBmp } else { $coverMap[$tracks[(Wrap ($script:browseIdx + 1))].FullName].Bmp }), $xR1, $yR1, $s1, $s1)
            }
        }

        $i0 = Wrap $script:browseIdx; $bmp0 = if ($tName -eq "BETA") { $coverMap[$tracks[$i0].FullName].PixBmp } else { $coverMap[$tracks[$i0].FullName].Bmp }
        $pos0 = $script:player.Position; $dur0 = if ($script:player.NaturalDuration.HasTimeSpan) { $script:player.NaturalDuration.TimeSpan } else { [TimeSpan]::Zero }
        $tPct = if ($dur0.TotalSeconds -gt 0) { [Math]::Min(1.0, $pos0.TotalSeconds / $dur0.TotalSeconds) } else { 0.0 }

        if ($tName -eq "RETRO") {
            $bWell = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(7, 6, 5))
            $g.FillRectangle($bWell, 256, 28, 248, 176); $g.DrawRectangle($pAcc, 256, 28, 248, 176)
            $g.DrawLine($pGray, 256, 28, 268, 40); $g.DrawLine($pGray, 504, 28, 492, 40)
            $g.DrawLine($pGray, 256, 204, 268, 192); $g.DrawLine($pGray, 504, 204, 492, 192); $bWell.Dispose()
            $g.FillRectangle($bCard, 268, 40, 224, 152); $g.DrawRectangle($pGray, 268, 40, 224, 152)
            $g.FillRectangle($bDark, 278, 48, 204, 34); $g.DrawRectangle($pAcc, 278, 48, 204, 34)
            $g.DrawImage($bmp0, 282, 51, 28, 28); $g.DrawString("CASSETTE // C-90", $fSub, $bAcc, 316, 51)
            $sName = if ($tracks[$i0].BaseName.Length -gt 19) { $tracks[$i0].BaseName.Substring(0, 19) + ".." } else { $tracks[$i0].BaseName }
            $g.DrawString($sName, $fSub, $bTxt, 316, 65)
            $g.FillRectangle($bDark, 284, 88, 192, 58); $g.DrawRectangle($pGray, 284, 88, 192, 58)
            $rLeft = [int](33 - 13 * $tPct); $rRight = [int](20 + 13 * $tPct)
            $bTape = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(110, 62, 34))
            $g.FillEllipse($bTape, (330 - $rLeft), (117 - $rLeft), ($rLeft * 2), ($rLeft * 2))
            $g.FillEllipse($bTape, (430 - $rRight), (117 - $rRight), ($rRight * 2), ($rRight * 2)); $bTape.Dispose()
            foreach ($rcx in @(330, 430)) {
                $g.FillEllipse($bCard, ($rcx - 15), 102, 30, 30); $g.DrawEllipse($pAcc, ($rcx - 15), 102, 30, 30)
                for ($sp = 0; $sp -lt 6; $sp++) {
                    $rad = (($script:discAngle + $sp * 60) * [Math]::PI) / 180.0
                    $g.DrawLine($pAcc, [int]($rcx + [Math]::Cos($rad)*6), [int](117 + [Math]::Sin($rad)*6), [int]($rcx + [Math]::Cos($rad)*14), [int](117 + [Math]::Sin($rad)*14))
                }
            }
            $g.FillPolygon($bDark, @((New-Object System.Drawing.Point(296,192)), (New-Object System.Drawing.Point(312,158)), (New-Object System.Drawing.Point(448,158)), (New-Object System.Drawing.Point(464,192))))
            $g.DrawLine($pAcc, 306, 173, 454, 173)
        } else {
            $g.FillRectangle($bCard, 286, 22, 188, 188); $g.DrawRectangle($pGray, 286, 22, 188, 188)
            $g.DrawEllipse($pGray, 294, 30, 172, 172); $g.FillEllipse($bDark, 363, 99, 34, 34)
            $slideX = [float](54.0 * $script:doorOpen); $cx = 380.0 + $slideX; $cy = 116.0
            $st = $g.Save(); $g.TranslateTransform($cx, $cy); $g.RotateTransform($script:discAngle)
            $gp = New-Object System.Drawing.Drawing2D.GraphicsPath; $gp.AddEllipse(-86, -86, 172, 172); $g.SetClip($gp)
            if ($m -gt 0.65) {
                $bSilver = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(165, 175, 190))
                $bSilver2 = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(215, 225, 238))
                $g.FillEllipse($bSilver, -86, -86, 172, 172)
                $g.FillPie($bSilver2, -86, -86, 172, 172, 20, 45); $g.FillPie($bSilver2, -86, -86, 172, 172, 200, 45)
                $bSilver.Dispose(); $bSilver2.Dispose()
            } else { $g.DrawImage($bmp0, -86, -86, 172, 172) }
            $g.DrawLine($pShine, -86, -25, 86, 25); $g.DrawLine($pShine, -25, -86, 25, 86)
            $g.ResetClip(); $gp.Dispose()
            $g.DrawEllipse($pAcc, -86, -86, 172, 172); $g.FillEllipse($bDark, -14, -14, 28, 28); $g.DrawEllipse($pAcc, -22, -22, 44, 44)
            $g.Restore($st)
            $doorW = [int][Math]::Max(16, 188 * (1.0 - 0.88 * $script:doorOpen))
            $g.DrawImage($bmp0, 286, 22, $doorW, 188); $g.DrawRectangle($pAcc, 286, 22, $doorW, 188)
            if ($doorW -gt 80) {
                $g.FillRectangle($bDark, 288, 184, ($doorW - 4), 24)
                $g.DrawString("CLICK TO OPEN", $fSub, $bAcc, (New-Object System.Drawing.RectangleF(288, 184, ($doorW - 4), 24)), $sfC)
            }
        }
        $g.DrawString($tracks[$i0].BaseName, $fTit, $bTxt, (New-Object System.Drawing.RectangleF(30, 230, 700, 28)), $sfC)
        $hint = if ($script:mode -eq "scratch") { if ($tName -eq "RETRO") { "WINDING TAPE..." } else { "SCRATCHING DISC..." } } elseif ($script:playIdx -ge 0) { "Now playing: " + $tracks[$script:playIdx].BaseName } else { "Now playing: -" }
        $g.DrawString($hint, $fSub, $bAcc, (New-Object System.Drawing.RectangleF(30, 258, 700, 22)), $sfC)

        $pos = $script:player.Position; $dur = if ($script:player.NaturalDuration.HasTimeSpan) { $script:player.NaturalDuration.TimeSpan } else { [TimeSpan]::Zero }
        $pct = if ($dur.TotalSeconds -gt 0) { [Math]::Min(1.0, $pos.TotalSeconds / $dur.TotalSeconds) } else { 0.0 }
        $g.DrawString(("{0:mm\:ss}" -f $pos), $fSub, $bGray, 52, 294); $g.DrawString(("{0:mm\:ss}" -f $dur), $fSub, $bGray, 662, 294)
        $g.FillRectangle($bCard, 108, 298, 544, 8); $g.FillRectangle($bAcc, 108, 298, [int](544 * $pct), 8)

        if ($tName -eq "BETA") {
            $g.FillRectangle($bCard, 40, 342, 680, 140); $g.DrawRectangle($pAcc, 40, 342, 680, 140)
        } else {
            $gpDock = New-Object System.Drawing.Drawing2D.GraphicsPath
            $dr = 24; $dx = 40; $dy = 342; $dw = 680; $dh = 140
            $gpDock.AddArc($dx, $dy, $dr, $dr, 180, 90); $gpDock.AddArc($dx + $dw - $dr, $dy, $dr, $dr, 270, 90)
            $gpDock.AddArc($dx + $dw - $dr, $dy + $dh - $dr, $dr, $dr, 0, 90); $gpDock.AddArc($dx, $dy + $dh - $dr, $dr, $dr, 90, 90)
            $gpDock.CloseFigure(); $g.FillPath($bCard, $gpDock); $g.DrawPath($pGray, $gpDock); $gpDock.Dispose()
        }

        $shCol = if ($script:shuffle) { $bAcc } else { $bGray }
        $g.FillRectangle($bDark, 58, 370, 100, 34); $g.DrawRectangle($pGray, 58, 370, 100, 34)
        $g.DrawString($(if ($script:shuffle) { "SHUF: ON" } else { "SHUF: OFF" }), $fSub, $shCol, (New-Object System.Drawing.RectangleF(58, 370, 100, 34)), $sfC)
        $sfxCol = if ($script:sfxEnabled) { $bAcc } else { $bGray }
        $g.FillRectangle($bDark, 58, 416, 100, 34); $g.DrawRectangle($pGray, 58, 416, 100, 34)
        $g.DrawString($(if ($script:sfxEnabled) { "SFX: ON" } else { "SFX: OFF" }), $fSub, $sfxCol, (New-Object System.Drawing.RectangleF(58, 416, 100, 34)), $sfC)
        $g.FillEllipse($bDark, 258, 384, 56, 56); $g.DrawEllipse($pGray, 258, 384, 56, 56); $g.DrawString("|<<", $fTop, $bTxt, (New-Object System.Drawing.RectangleF(258, 384, 56, 56)), $sfC)
        $g.FillEllipse($bDark, 342, 373, 76, 76); $g.DrawEllipse($pAcc, 342, 373, 76, 76)
        $cTxt = if ((Wrap $script:browseIdx) -eq $script:playIdx) { if ($script:paused) { "PLAY" } else { "PAUSE" } } else { "PLAY" }
        $g.DrawString($cTxt, $fTop, $bAcc, (New-Object System.Drawing.RectangleF(342, 373, 76, 76)), $sfC)
        $g.FillEllipse($bDark, 446, 384, 56, 56); $g.DrawEllipse($pGray, 446, 384, 56, 56); $g.DrawString(">>|", $fTop, $bTxt, (New-Object System.Drawing.RectangleF(446, 384, 56, 56)), $sfC)
        $g.FillEllipse($bDark, 537, 374, 76, 76); $g.DrawEllipse($pGray, 537, 374, 76, 76)
        $volSweep = [float](360.0 * $script:vol)
        if ($volSweep -gt 1) { $g.DrawArc($pVol, 535, 372, 80, 80, -90, $volSweep) }
        $g.DrawString(("{0}%" -f [int]([Math]::Round($script:vol * 100))), $fSub, $bAcc, (New-Object System.Drawing.RectangleF(537, 374, 76, 76)), $sfC)
        $g.DrawString("VOL", $fSub, $bGray, (New-Object System.Drawing.RectangleF(537, 454, 76, 18)), $sfC)
        $g.FillRectangle($bDark, 632, 388, 72, 48); $g.DrawRectangle($pAcc, 632, 388, 72, 48); $g.DrawString("THEME", $fSub, $bAcc, (New-Object System.Drawing.RectangleF(632, 388, 72, 48)), $sfC)
    }

    if ($script:themeMenuOpen) {
        $bDim = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(215, 8, 11, 18))
        $g.FillRectangle($bDim, 2, 2, 756, 516)
        $g.FillRectangle($bCard, 195, 16, 370, 490); $g.DrawRectangle($pAcc, 195, 16, 370, 490)
        $g.DrawString("SELECT DESIGN THEME", $fTop, $bAcc, 220, 28); $g.DrawString("X", $fTop, $bRed, 538, 28)
        $descs = @("AMBILIGHT // Auto cover color", "PERSONA 3 // Dark Hour Blue", "Y2K CHROME // Retro Walkman", "OLED STEALTH // Pure Black", "BETA // First Terminal Build", "RETRO // Cassette Deck Well", "WALKMAN E507 // Crystal Blue", "DJ MIXER // Dual-Deck Console")
        $swatches = @($script:accentColor, [System.Drawing.Color]::FromArgb(0, 212, 255), [System.Drawing.Color]::FromArgb(148, 163, 184), [System.Drawing.Color]::FromArgb(244, 63, 94), [System.Drawing.Color]::FromArgb(34, 197, 94), [System.Drawing.Color]::FromArgb(245, 158, 11), [System.Drawing.Color]::FromArgb(125, 211, 252), [System.Drawing.Color]::FromArgb(250, 204, 21))
        for ($k = 0; $k -lt 8; $k++) {
            $yy = 66 + ($k * 47); $isSel = ($k -eq $script:previewThemeIdx)
            $bItem = New-Object System.Drawing.SolidBrush($(if ($isSel) { [System.Drawing.Color]::FromArgb(35, 52, 78) } else { [System.Drawing.Color]::FromArgb(18, 24, 36) }))
            $g.FillRectangle($bItem, 220, $yy, 320, 38)
            if ($isSel) { $g.DrawRectangle($pAcc, 220, $yy, 320, 38) } else { $g.DrawRectangle($pGray, 220, $yy, 320, 38) }
            $bSw = New-Object System.Drawing.SolidBrush($swatches[$k]); $g.FillEllipse($bSw, 232, $yy + 9, 20, 20)
            $g.DrawString($descs[$k], $fSub, $bTxt, 262, $yy + 11); $bItem.Dispose(); $bSw.Dispose()
        }
        $g.FillRectangle($bAcc, 220, 452, 320, 38)
        $g.DrawString("APPLY THEME", $fTop, $bDark, (New-Object System.Drawing.RectangleF(220, 452, 320, 38)), $sfC)
        $bDim.Dispose()
    }

    if ($script:hpAnim -gt 0.01) {
        $alpha = [int]([Math]::Min(230, $script:hpAnim * 255))
        $bOv = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb([int]($alpha * 0.75), 6, 10, 18))
        $g.FillRectangle($bOv, 2, 2, 756, 516); $bOv.Dispose()
    }

    $bCard.Dispose(); $bTxt.Dispose(); $bAcc.Dispose(); $pAcc.Dispose(); $pVol.Dispose(); $pShine.Dispose()
})
$form.KeyPreview = $true
$form.Add_KeyDown({
    param($s, $e)
    if ($e.KeyCode -eq "Up") { $script:vol = [Math]::Min(1.0, [Math]::Round($script:vol + 0.05, 2)); Update-MixerVolumes }
    elseif ($e.KeyCode -eq "Down") { $script:vol = [Math]::Max(0.0, [Math]::Round($script:vol - 0.05, 2)); Update-MixerVolumes }
    elseif ($e.KeyCode -eq "Space") { if ($script:paused) { $script:player.Play(); $script:paused = $false } else { $script:player.Pause(); $script:paused = $true } }
    elseif ($script:themes[$script:themeIdx] -eq "DJ MIXER" -and $e.KeyValue -ge 49 -and $e.KeyValue -le 54) {
        $pi = $e.KeyValue - 49; $script:activePad = $pi; $script:padFlash = 5; $script:padSounds[$pi].Play(); $form.Invalidate()
    }
})

$form.Add_MouseWheel({
    param($s, $e)
    if ($e.Y -ge 335 -or $script:themes[$script:themeIdx] -in @("WALKMAN E507", "DJ MIXER")) {
        $step = if ($e.Delta -gt 0) { 0.05 } else { -0.05 }
        $script:vol = [Math]::Max(0.0, [Math]::Min(1.0, [Math]::Round($script:vol + $step, 2)))
        Update-MixerVolumes
    } else {
        if ($e.Delta -gt 0) { $script:browseIdx = Wrap ($script:browseIdx - 1); $script:shelfOffset = -1.0 }
        else { $script:browseIdx = Wrap ($script:browseIdx + 1); $script:shelfOffset = 1.0 }
        $script:targetDoor = if ((Wrap $script:browseIdx) -eq $script:playIdx) { 1.0 } else { 0.0 }
    }
    if ($script:padFlash -gt 0) { $script:padFlash-- }
    if (-not $script:deckBPaused) {
        $script:discBAngle = ($script:discBAngle + 2.8) % 360
        if ($script:playerB.NaturalDuration.HasTimeSpan -and $script:playerB.Position.TotalSeconds -ge ($script:playerB.NaturalDuration.TimeSpan.TotalSeconds - 0.35)) {
            Load-DeckB ($script:deckBIdx + 1)
        }
    }

    $form.Invalidate()
})

$form.Add_MouseDown({
    param($s, $e)
    $x = $e.X; $y = $e.Y
    if ($script:themeMenuOpen) {
        if ($x -ge 220 -and $x -le 540) {
            for ($k = 0; $k -lt 8; $k++) {
                $yy = 66 + ($k * 47)
                if ($y -ge $yy -and $y -le ($yy + 38)) { $script:previewThemeIdx = $k; $form.Invalidate(); return }
            }
            if ($y -ge 452 -and $y -le 490) {
                $script:themeIdx = $script:previewThemeIdx; $script:themeMenuOpen = $false; $script:hpAnim = 1.0
                if ($script:themes[$script:themeIdx] -eq "BETA") { $form.Region = $null } else { $form.Region = New-Object System.Drawing.Region($gpWin) }
                if ($script:themes[$script:themeIdx] -eq "DJ MIXER" -and $script:deckBPaused) { Load-DeckB $script:deckBIdx }
                elseif ($script:themes[$script:themeIdx] -ne "DJ MIXER") { $script:playerB.Stop(); $script:deckBPaused = $true; $script:player.Volume = $script:vol }
                $form.Invalidate(); return
            }
        }
        if ($x -ge 525 -and $x -le 565 -and $y -ge 20 -and $y -le 60) { $script:themeMenuOpen = $false; $form.Invalidate(); return }
        return
    }

    if ($script:themes[$script:themeIdx] -eq "DJ MIXER") {
        if ($x -ge 715 -and $y -le 42) { $form.Close(); return }
        if ($x -ge 18 -and $x -le 100 -and $y -ge 12 -and $y -le 38) { $script:previewThemeIdx = $script:themeIdx; $script:themeMenuOpen = $true; $form.Invalidate(); return }
        # DECK A buttons
        if ($x -ge 36 -and $x -le 92 -and $y -ge 300 -and $y -le 336) { PlayTrack ($script:playIdx - 1); Update-MixerVolumes; return }
        if ($x -ge 102 -and $x -le 184 -and $y -ge 300 -and $y -le 336) { if ($script:paused) { $script:player.Play(); $script:paused = $false } else { $script:player.Pause(); $script:paused = $true }; return }
        if ($x -ge 194 -and $x -le 250 -and $y -ge 300 -and $y -le 336) { PlayTrack ($script:playIdx + 1); Update-MixerVolumes; return }
        # DECK B buttons
        if ($x -ge 511 -and $x -le 567 -and $y -ge 300 -and $y -le 336) { Load-DeckB ($script:deckBIdx - 1); return }
        if ($x -ge 577 -and $x -le 659 -and $y -ge 300 -and $y -le 336) { if ($script:deckBPaused) { $script:playerB.Play(); $script:deckBPaused = $false } else { $script:playerB.Pause(); $script:deckBPaused = $true }; return }
        if ($x -ge 669 -and $x -le 725 -and $y -ge 300 -and $y -le 336) { Load-DeckB ($script:deckBIdx + 1); return }
        # Faders CH A, CH B and CROSSFADER
        if ($x -ge 295 -and $x -le 345 -and $y -ge 80 -and $y -le 262) { $script:mode = "faderA"; $script:volA = [Math]::Max(0.0, [Math]::Min(1.0, (256.0 - $y) / 170.0)); Update-MixerVolumes; return }
        if ($x -ge 415 -and $x -le 465 -and $y -ge 80 -and $y -le 262) { $script:mode = "faderB"; $script:volB = [Math]::Max(0.0, [Math]::Min(1.0, (256.0 - $y) / 170.0)); Update-MixerVolumes; return }
        if ($x -ge 285 -and $x -le 475 -and $y -ge 305 -and $y -le 350) { $script:mode = "xfade"; $script:xfade = [Math]::Max(0.0, [Math]::Min(1.0, ($x - 295.0) / 170.0)); Update-MixerVolumes; return }
        # 6 Drum Pads
        if ($y -ge 410 -and $y -le 494) {
            for ($pi = 0; $pi -lt 6; $pi++) {
                $px = 20 + ($pi * 121)
                if ($x -ge $px -and $x -le ($px + 113)) { $script:activePad = $pi; $script:padFlash = 5; $script:padSounds[$pi].Play(); $form.Invalidate(); return }
            }
        }
        $script:mode = "drag"; $script:dragStart = $e.Location; return
    }

    if ($script:themes[$script:themeIdx] -eq "WALKMAN E507") {
        if ($x -ge 715 -and $y -le 42) { $form.Close(); return }
        if ($x -ge 18 -and $x -le 102 -and $y -ge 14 -and $y -le 40) { $script:previewThemeIdx = $script:themeIdx; $script:themeMenuOpen = $true; $form.Invalidate(); return }
        if ($x -ge 460 -and $x -le 486 -and $y -ge 214 -and $y -le 240) { $script:waveMode = -not $script:waveMode; if ($script:waveMode) { PlayTrack (Get-NextWaveTrack) }; $form.Invalidate(); return }
        if ($x -ge 460 -and $x -le 486 -and $y -ge 280 -and $y -le 306) { $script:shuffle = -not $script:shuffle; $form.Invalidate(); return }
        if ($x -ge 556 -and $x -le 596 -and $y -ge 214 -and $y -le 256) { PlayTrack ($(if ($script:waveMode) { Get-NextWaveTrack } else { $script:playIdx - 1 })); return }
        if ($x -ge 556 -and $x -le 596 -and $y -ge 262 -and $y -le 304) { PlayTrack ($(if ($script:waveMode) { Get-NextWaveTrack } elseif ($script:shuffle) { $rand.Next(0, $tracks.Count) } else { $script:playIdx + 1 })); return }
        if ($x -ge 594 -and $x -le 642 -and $y -ge 218 -and $y -le 302) {
            if ($script:paused) { $script:player.Play(); $script:paused = $false } else { $script:player.Pause(); $script:paused = $true }
            $form.Invalidate(); return
        }
        $script:mode = "drag"; $script:dragStart = $e.Location; return
    }
    if ($x -ge 715 -and $y -le 42) { $form.Close(); return }
    if ($x -ge 495 -and $x -le 615 -and $y -ge 10 -and $y -le 38) {
        $script:waveMode = -not $script:waveMode
        if ($script:waveMode) { PlayTrack (Get-NextWaveTrack) }
        $form.Invalidate(); return
    }
    if ($y -ge 290 -and $y -le 314 -and $x -ge 108 -and $x -le 652 -and $script:player.NaturalDuration.HasTimeSpan) {
        $script:player.Position = [TimeSpan]::FromSeconds((($x - 108) / 544.0) * $script:player.NaturalDuration.TimeSpan.TotalSeconds); return
    }

    if ($script:themes[$script:themeIdx] -eq "RETRO" -and $x -ge 268 -and $x -le 492 -and $y -ge 40 -and $y -le 192) {
        $script:mode = "scratch"; $script:player.Volume = [Math]::Max(0.12, $script:vol * 0.35)
        $reelCx = if ($x -lt 380) { 330.0 } else { 430.0 }
        $script:lastMouseAngle = [Math]::Atan2(($y - 117.0), ($x - $reelCx)) * (180.0 / [Math]::PI); return
    }
    $discCx = 380.0 + (54.0 * $script:doorOpen); $discCy = 116.0
    $ddx = $x - $discCx; $ddy = $y - $discCy
    if ($script:doorOpen -gt 0.7 -and [Math]::Sqrt($ddx*$ddx + $ddy*$ddy) -le 88) {
        $script:mode = "scratch"; $script:player.Volume = [Math]::Max(0.12, $script:vol * 0.35)
        $script:lastMouseAngle = [Math]::Atan2($ddy, $ddx) * (180.0 / [Math]::PI); return
    }
    if ($x -ge 286 -and $x -le 474 -and $y -ge 22 -and $y -le 210) {
        if ((Wrap $script:browseIdx) -eq $script:playIdx) {
            if ($script:paused) { $script:player.Play(); $script:paused = $false } else { $script:player.Pause(); $script:paused = $true }
        } else { PlayTrack $script:browseIdx }
        return
    }
    if ($x -ge 34 -and $x -le 138 -and $y -ge 56 -and $y -le 194) { $script:browseIdx = Wrap ($script:browseIdx - 2); $script:shelfOffset = -2.0; $script:targetDoor = 0.0; return }
    if ($x -ge 136 -and $x -le 274 -and $y -ge 56 -and $y -le 194) { $script:browseIdx = Wrap ($script:browseIdx - 1); $script:shelfOffset = -1.0; $script:targetDoor = 0.0; return }
    if ($x -ge 486 -and $x -le 624 -and $y -ge 56 -and $y -le 194) { $script:browseIdx = Wrap ($script:browseIdx + 1); $script:shelfOffset = 1.0; $script:targetDoor = 0.0; return }
    if ($x -ge 622 -and $x -le 726 -and $y -ge 56 -and $y -le 194) { $script:browseIdx = Wrap ($script:browseIdx + 2); $script:shelfOffset = 2.0; $script:targetDoor = 0.0; return }

    if ($y -ge 342 -and $y -le 482) {
        if ($x -ge 58 -and $x -le 158 -and $y -ge 370 -and $y -le 404) { $script:shuffle = -not $script:shuffle; return }
        if ($x -ge 58 -and $x -le 158 -and $y -ge 416 -and $y -le 450) { $script:sfxEnabled = -not $script:sfxEnabled; return }
        if ($x -ge 258 -and $x -le 314 -and $y -ge 384 -and $y -le 440) {
            if ($script:waveMode) { $script:spinBoost = -38.0; if ($script:sfxEnabled) { $script:scratchSfx.Play() }; PlayTrack (Get-NextWaveTrack) }
            else { PlayTrack ($(if ($script:playIdx -ge 0) { $script:playIdx - 1 } else { $script:browseIdx - 1 })) }
            return
        }
        if ($x -ge 342 -and $x -le 418 -and $y -ge 373 -and $y -le 449) {
            if ((Wrap $script:browseIdx) -eq $script:playIdx) {
                if ($script:paused) { $script:player.Play(); $script:paused = $false } else { $script:player.Pause(); $script:paused = $true }
            } else { PlayTrack $script:browseIdx }
            return
        }
        if ($x -ge 446 -and $x -le 502 -and $y -ge 384 -and $y -le 440) {
            if ($script:waveMode) { $script:spinBoost = 38.0; PlayTrack (Get-NextWaveTrack) }
            else { PlayTrack ($(if ($script:shuffle) { $rand.Next(0, $tracks.Count) } else { $script:playIdx + 1 })) }
            return
        }
        $vdx = $x - 575; $vdy = $y - 412
        if ([Math]::Sqrt($vdx*$vdx + $vdy*$vdy) -le 56) {
            $script:mode = "wheelVol"; $script:lastMouseAngle = [Math]::Atan2($vdy, $vdx) * (180.0 / [Math]::PI); return
        }
        if ($x -ge 632 -and $x -le 704 -and $y -ge 388 -and $y -le 436) { $script:previewThemeIdx = $script:themeIdx; $script:themeMenuOpen = $true; $form.Invalidate(); return }
    }
    $script:mode = "drag"; $script:dragStart = $e.Location
})

$form.Add_MouseMove({
    param($s, $e)
    if ($script:mode -eq "drag") {
        $form.Location = New-Object System.Drawing.Point(($form.Left + $e.X - $script:dragStart.X), ($form.Top + $e.Y - $script:dragStart.Y))
    } elseif ($script:mode -eq "scratch" -and $script:player.NaturalDuration.HasTimeSpan) {
        $discCx = if ($script:themes[$script:themeIdx] -eq "RETRO") { 380.0 } else { 380.0 + (54.0 * $script:doorOpen) }; $discCy = 116.0
        $ang = [Math]::Atan2(($e.Y - $discCy), ($e.X - $discCx)) * (180.0 / [Math]::PI)
        $delta = $ang - $script:lastMouseAngle
        if ($delta -gt 180) { $delta -= 360 } elseif ($delta -lt -180) { $delta += 360 }
        $script:lastMouseAngle = $ang
        $script:discAngle = ($script:discAngle + $delta + 360) % 360
        $newSec = [Math]::Max(0.0, [Math]::Min($script:player.NaturalDuration.TimeSpan.TotalSeconds - 0.5, $script:player.Position.TotalSeconds + ($delta * 0.08)))
        $script:player.Position = [TimeSpan]::FromSeconds($newSec)
        if ($script:sfxEnabled -and $delta -lt -1.5 -and ([Environment]::TickCount - $script:lastSfxTick) -gt 350) {
            $script:lastSfxTick = [Environment]::TickCount; $script:scratchSfx.Play()
        }
    } elseif ($script:mode -eq "faderA") {
        $script:volA = [Math]::Max(0.0, [Math]::Min(1.0, (256.0 - $e.Y) / 170.0)); Update-MixerVolumes
    } elseif ($script:mode -eq "faderB") {
        $script:volB = [Math]::Max(0.0, [Math]::Min(1.0, (256.0 - $e.Y) / 170.0)); Update-MixerVolumes
    } elseif ($script:mode -eq "xfade") {
        $script:xfade = [Math]::Max(0.0, [Math]::Min(1.0, ($e.X - 295.0) / 170.0)); Update-MixerVolumes

    } elseif ($script:mode -eq "wheelVol") {
        $ang = [Math]::Atan2(($e.Y - 412), ($e.X - 575)) * (180.0 / [Math]::PI)
        $delta = $ang - $script:lastMouseAngle
        if ($delta -gt 180) { $delta -= 360 } elseif ($delta -lt -180) { $delta += 360 }
        $script:lastMouseAngle = $ang
        $script:vol = [Math]::Max(0.0, [Math]::Min(1.0, $script:vol + ($delta / 240.0)))
        $script:player.Volume = $script:vol
    }
})
$form.Add_MouseUp({ if ($script:mode -eq "scratch") { $script:player.Volume = $script:vol }; $script:mode = "none" })

$t = New-Object System.Windows.Forms.Timer; $t.Interval = 33
$t.Add_Tick({
    if ($script:hpAnim -gt 0.01) { $script:hpAnim = [Math]::Max(0.0, $script:hpAnim - 0.045) }
    if ([Math]::Abs($script:shelfOffset) -gt 0.01) { $script:shelfOffset *= 0.76 } else { $script:shelfOffset = 0.0 }
    $targetM = if ($script:waveMode) { 1.0 } else { 0.0 }
    $dm = $targetM - $script:waveMorph
    if ([Math]::Abs($dm) -gt 0.01) { $script:waveMorph += $dm * 0.16 } else { $script:waveMorph = $targetM }
    if ([Math]::Abs($script:spinBoost) -gt 0.2) {
        $script:discAngle = ($script:discAngle + $script:spinBoost + 360) % 360
        $script:spinBoost *= 0.88
    } else { $script:spinBoost = 0.0 }
    if ($script:player.NaturalDuration.HasTimeSpan -and -not $script:paused -and -not $script:scoredCurrent -and $script:player.Position.TotalSeconds -ge 20.0 -and $script:playIdx -ge 0) {
        $script:scoredCurrent = $true
        $tNameKey = $tracks[$script:playIdx].Name
        $script:waveScores[$tNameKey] = [int]$script:waveScores[$tNameKey] + 1
        Save-WaveScores
    }
    $d = $script:targetDoor - $script:doorOpen
    if ([Math]::Abs($d) -gt 0.01) { $script:doorOpen += $d * 0.18 } else { $script:doorOpen = $script:targetDoor }
    if ((Wrap $script:browseIdx) -eq $script:playIdx -and -not $script:paused -and $script:mode -ne "scratch") { $script:discAngle = ($script:discAngle + 2.8) % 360 }
    if ($script:player.NaturalDuration.HasTimeSpan -and -not $script:paused -and $script:mode -ne "scratch") {
        if ($script:player.Position.TotalSeconds -ge ($script:player.NaturalDuration.TimeSpan.TotalSeconds - 0.35)) {
            PlayTrack ($(if ($script:waveMode) { Get-NextWaveTrack } elseif ($script:shuffle) { $rand.Next(0, $tracks.Count) } else { $script:playIdx + 1 }))
        }
    }
    if ($script:padFlash -gt 0) { $script:padFlash-- }
    if (-not $script:deckBPaused) {
        $script:discBAngle = ($script:discBAngle + 2.8) % 360
        if ($script:playerB.NaturalDuration.HasTimeSpan -and $script:playerB.Position.TotalSeconds -ge ($script:playerB.NaturalDuration.TimeSpan.TotalSeconds - 0.35)) {
            Load-DeckB ($script:deckBIdx + 1)
        }
    }

    $form.Invalidate()
})
$t.Start()

PlayTrack 0
[System.Windows.Forms.Application]::Run($form)
$t.Stop(); $script:player.Stop(); $script:player.Close()
 })
$script:waveMode = $false; $script:waveMorph = 0.0; $script:scoredCurrent = $false
$script:waveHistory = New-Object System.Collections.Generic.List[int]

function Get-NextWaveTrack {
    $zeros = @(); $others = @()
    for ($i = 0; $i -lt $tracks.Count; $i++) {
        if ($script:waveHistory.Contains($i) -and $tracks.Count -gt 4) { continue }
        if ($script:waveScores[$tracks[$i].Name] -le 0) { $zeros += $i } else { $others += $i }
    }
    if ($zeros.Count -gt 0) { $pick = $zeros[$rand.Next(0, $zeros.Count)] }
    elseif ($others.Count -gt 0) {
        $pick = $others[0]; $best = 999999.0
        foreach ($idx in $others) {
            $val = $script:waveScores[$tracks[$idx].Name] + ($rand.NextDouble() * 1.5)
            if ($val -lt $best) { $best = $val; $pick = $idx }
        }
    } else { $pick = $rand.Next(0, $tracks.Count) }
    $script:waveHistory.Add($pick)
    if ($script:waveHistory.Count -gt [Math]::Min(8, [Math]::Max(1, $tracks.Count - 2))) { $script:waveHistory.RemoveAt(0) }
    return $pick
}

function Wrap($i) { $c = $tracks.Count; return (($i % $c) + $c) % $c }
function PlayTrack($idx) {
    $diffStep = ($idx - $script:browseIdx)
    if ($diffStep -ne 0) { $script:shelfOffset = [Math]::Max(-2.0, [Math]::Min(2.0, $diffStep)) }
    $script:spinBoost = if ($diffStep -lt 0) { -30.0 } else { 30.0 }
    $script:playIdx = Wrap $idx; $script:browseIdx = $script:playIdx
    $script:doorOpen = 0.0; $script:targetDoor = 1.0; $script:scoredCurrent = $false
    $script:accentColor = $coverMap[$tracks[$script:playIdx].FullName].Color
    $script:player.Stop(); $script:player.Close()
    $script:player.Open([Uri]$tracks[$script:playIdx].FullName); $script:player.Play(); $script:paused = $false
}

$bDark = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(11, 15, 23))
$bGray = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(148, 163, 184))
$bRed  = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(248, 113, 113))
$pGray = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(71, 85, 105), 2)
$fTop  = New-Object System.Drawing.Font("Consolas", 11, [System.Drawing.FontStyle]::Bold)
$fTit  = New-Object System.Drawing.Font("Segoe UI", 13, [System.Drawing.FontStyle]::Bold)
$fSub  = New-Object System.Drawing.Font("Consolas", 10)
$sfC   = New-Object System.Drawing.StringFormat; $sfC.Alignment = "Center"; $sfC.LineAlignment = "Center"
$form.Add_Paint({
    param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $tName = $script:themes[$script:themeIdx]
    if ($tName -eq "BETA") {
        $cBg = [System.Drawing.Color]::FromArgb(4, 9, 5); $cCard = [System.Drawing.Color]::FromArgb(10, 22, 12)
        $cTxt = [System.Drawing.Color]::FromArgb(187, 247, 208); $cAcc = [System.Drawing.Color]::FromArgb(34, 197, 94)
    } elseif ($tName -eq "RETRO") {
        $cBg = [System.Drawing.Color]::FromArgb(26, 22, 19); $cCard = [System.Drawing.Color]::FromArgb(42, 35, 30)
        $cTxt = [System.Drawing.Color]::FromArgb(254, 243, 199); $cAcc = [System.Drawing.Color]::FromArgb(245, 158, 11)
    } elseif ($tName -eq "PERSONA 3") {
        $cBg = [System.Drawing.Color]::FromArgb(8, 22, 48); $cCard = [System.Drawing.Color]::FromArgb(14, 38, 78)
        $cTxt = [System.Drawing.Color]::FromArgb(240, 249, 255); $cAcc = [System.Drawing.Color]::FromArgb(0, 212, 255)
    } elseif ($tName -eq "Y2K CHROME") {
        $cBg = [System.Drawing.Color]::FromArgb(36, 41, 49); $cCard = [System.Drawing.Color]::FromArgb(55, 63, 74)
        $cTxt = [System.Drawing.Color]::FromArgb(248, 250, 252); $cAcc = [System.Drawing.Color]::FromArgb(125, 211, 252)
    } elseif ($tName -eq "OLED") {
        $cBg = [System.Drawing.Color]::FromArgb(5, 5, 8); $cCard = [System.Drawing.Color]::FromArgb(16, 16, 22)
        $cTxt = [System.Drawing.Color]::FromArgb(245, 245, 247); $cAcc = $script:accentColor
    } else {
        $cBg = [System.Drawing.Color]::FromArgb(14, 18, 27); $cCard = [System.Drawing.Color]::FromArgb(24, 31, 46)
        $cTxt = [System.Drawing.Color]::FromArgb(248, 250, 252); $cAcc = $script:accentColor
    }

    $bCard = New-Object System.Drawing.SolidBrush($cCard); $bTxt = New-Object System.Drawing.SolidBrush($cTxt)
    $bAcc = New-Object System.Drawing.SolidBrush($cAcc); $pAcc = New-Object System.Drawing.Pen($cAcc, 2)
    $pVol = New-Object System.Drawing.Pen($cAcc, 5); $pShine = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(65, 255, 255, 255), 2)

    if ($tName -eq "DJ MIXER") {
        $g.Clear([System.Drawing.Color]::FromArgb(11, 14, 20))
        $pGold = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(245, 158, 11), 2)
        $bGold = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 158, 11))
        $pCyan = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(56, 189, 248), 2)
        $bCyan = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(56, 189, 248))
        $pPink = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(244, 63, 94), 2)
        $bPink = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(244, 63, 94))

        $gpOut = New-Object System.Drawing.Drawing2D.GraphicsPath
        $gpOut.AddArc(1, 1, 26, 26, 180, 90); $gpOut.AddArc(732, 1, 26, 26, 270, 90)
        $gpOut.AddArc(732, 492, 26, 26, 0, 90); $gpOut.AddArc(1, 492, 26, 26, 90, 90)
        $gpOut.CloseFigure(); $g.DrawPath($pGold, $gpOut); $gpOut.Dispose()

        $g.FillRectangle($bCard, 18, 12, 82, 26); $g.DrawRectangle($pGold, 18, 12, 82, 26)
        $g.DrawString("THEME", $fSub, $bGold, (New-Object System.Drawing.RectangleF(18, 12, 82, 26)), $sfC)
        $g.DrawString("HIFI WALKER // DUAL-DECK DJ MIXER CONSOLE", $fTop, $bGold, (New-Object System.Drawing.RectangleF(120, 12, 520, 26)), $sfC)
        $g.FillEllipse($bCard, 716, 10, 28, 28); $g.DrawString("X", $fTop, $bRed, 723, 15)

        $g.FillRectangle($bCard, 20, 48, 245, 345); $g.DrawRectangle($pCyan, 20, 48, 245, 345)
        $g.DrawString("DECK A", $fTop, $bCyan, 32, 56)
        $idxA = Wrap $script:playIdx; if ($idxA -lt 0) { $idxA = 0 }
        $tA = if ($tracks[$idxA].BaseName.Length -gt 22) { $tracks[$idxA].BaseName.Substring(0, 22) + ".." } else { $tracks[$idxA].BaseName }
        $g.DrawString($tA, $fSub, $bTxt, 32, 80)

        $stA = $g.Save(); $g.TranslateTransform(142.5, 196.0); $g.RotateTransform($script:discAngle)
        $gpA = New-Object System.Drawing.Drawing2D.GraphicsPath; $gpA.AddEllipse(-76, -76, 152, 152); $g.SetClip($gpA)
        $g.DrawImage($coverMap[$tracks[$idxA].FullName].Bmp, -76, -76, 152, 152)
        $g.ResetClip(); $gpA.Dispose(); $g.DrawEllipse($pCyan, -76, -76, 152, 152); $g.FillEllipse($bDark, -16, -16, 32, 32); $g.DrawEllipse($pCyan, -24, -24, 48, 48)
        $g.Restore($stA)

        $g.FillRectangle($bDark, 36, 300, 56, 36); $g.DrawRectangle($pGray, 36, 300, 56, 36); $g.DrawString("|<<", $fSub, $bTxt, (New-Object System.Drawing.RectangleF(36, 300, 56, 36)), $sfC)
        $g.FillRectangle($bDark, 102, 300, 82, 36); $g.DrawRectangle($pCyan, 102, 300, 82, 36); $g.DrawString($(if ($script:paused) { "PLAY A" } else { "PAUSE" }), $fSub, $bCyan, (New-Object System.Drawing.RectangleF(102, 300, 82, 36)), $sfC)
        $g.FillRectangle($bDark, 194, 300, 56, 36); $g.DrawRectangle($pGray, 194, 300, 56, 36); $g.DrawString(">>|", $fSub, $bTxt, (New-Object System.Drawing.RectangleF(194, 300, 56, 36)), $sfC)
        $posA = $script:player.Position; $g.DrawString(("{0:mm\:ss}" -f $posA), $fSub, $bCyan, (New-Object System.Drawing.RectangleF(36, 348, 214, 24)), $sfC)

        $g.FillRectangle($bCard, 277, 48, 206, 345); $g.DrawRectangle($pGold, 277, 48, 206, 345)
        $g.DrawString("CH A", $fSub, $bCyan, 302, 58); $g.DrawString("CH B", $fSub, $bPink, 422, 58)
        $g.FillRectangle($bDark, 314, 86, 12, 170); $g.DrawRectangle($pGray, 314, 86, 12, 170)
        $kyA = [int](256 - ($script:volA * 170)); $g.FillRectangle($bCyan, 302, ($kyA - 8), 36, 16)
        $g.FillRectangle($bDark, 434, 86, 12, 170); $g.DrawRectangle($pGray, 434, 86, 12, 170)
        $kyB = [int](256 - ($script:volB * 170)); $g.FillRectangle($bPink, 422, ($kyB - 8), 36, 16)

        $bGreen = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(34, 197, 94))
        $lvlA = if ($script:paused) { 1 } else { [int]($script:volA * $rand.Next(5, 13)) }
        $lvlB = if ($script:deckBPaused) { 1 } else { [int]($script:volB * $rand.Next(5, 13)) }
        for ($led = 0; $led -lt 12; $led++) {
            $ly = 244 - ($led * 13)
            $br = if ($led -ge 9) { $bPink } elseif ($led -ge 6) { $bGold } else { $bGreen }
            if ($led -lt $lvlA) { $g.FillRectangle($br, 358, $ly, 16, 9) } else { $g.FillRectangle($bDark, 358, $ly, 16, 9) }
            if ($led -lt $lvlB) { $g.FillRectangle($br, 386, $ly, 16, 9) } else { $g.FillRectangle($bDark, 386, $ly, 16, 9) }
        }
        $bGreen.Dispose()

        $g.DrawString("CROSSFADER", $fSub, $bGray, (New-Object System.Drawing.RectangleF(277, 290, 206, 20)), $sfC)
        $g.FillRectangle($bDark, 295, 322, 170, 12); $g.DrawRectangle($pGray, 295, 322, 170, 12)
        $xfX = [int](295 + ($script:xfade * 170)); $g.FillRectangle($bGold, ($xfX - 10), 310, 20, 36)
        $g.DrawString("A <----------> B", $fSub, $bGold, (New-Object System.Drawing.RectangleF(277, 354, 206, 20)), $sfC)

        $g.FillRectangle($bCard, 495, 48, 245, 345); $g.DrawRectangle($pPink, 495, 48, 245, 345)
        $g.DrawString("DECK B", $fTop, $bPink, 507, 56)
        $idxB = Wrap $script:deckBIdx
        $tB = if ($tracks[$idxB].BaseName.Length -gt 22) { $tracks[$idxB].BaseName.Substring(0, 22) + ".." } else { $tracks[$idxB].BaseName }
        $g.DrawString($tB, $fSub, $bTxt, 507, 80)

        $stB = $g.Save(); $g.TranslateTransform(617.5, 196.0); $g.RotateTransform($script:discBAngle)
        $gpB = New-Object System.Drawing.Drawing2D.GraphicsPath; $gpB.AddEllipse(-76, -76, 152, 152); $g.SetClip($gpB)
        $g.DrawImage($coverMap[$tracks[$idxB].FullName].Bmp, -76, -76, 152, 152)
        $g.ResetClip(); $gpB.Dispose(); $g.DrawEllipse($pPink, -76, -76, 152, 152); $g.FillEllipse($bDark, -16, -16, 32, 32); $g.DrawEllipse($pPink, -24, -24, 48, 48)
        $g.Restore($stB)

        $g.FillRectangle($bDark, 511, 300, 56, 36); $g.DrawRectangle($pGray, 511, 300, 56, 36); $g.DrawString("|<<", $fSub, $bTxt, (New-Object System.Drawing.RectangleF(511, 300, 56, 36)), $sfC)
        $g.FillRectangle($bDark, 577, 300, 82, 36); $g.DrawRectangle($pPink, 577, 300, 82, 36); $g.DrawString($(if ($script:deckBPaused) { "PLAY B" } else { "PAUSE" }), $fSub, $bPink, (New-Object System.Drawing.RectangleF(577, 300, 82, 36)), $sfC)
        $g.FillRectangle($bDark, 669, 300, 56, 36); $g.DrawRectangle($pGray, 669, 300, 56, 36); $g.DrawString(">>|", $fSub, $bTxt, (New-Object System.Drawing.RectangleF(669, 300, 56, 36)), $sfC)
        $posB = $script:playerB.Position; $g.DrawString(("{0:mm\:ss}" -f $posB), $fSub, $bPink, (New-Object System.Drawing.RectangleF(511, 348, 214, 24)), $sfC)

        $padNames = @("[1] KICK", "[2] SNARE", "[3] HI-HAT", "[4] BASS DROP", "[5] AIRHORN", "[6] SCRATCH")
        for ($pi = 0; $pi -lt 6; $pi++) {
            $px = 20 + ($pi * 121)
            $isHit = ($script:activePad -eq $pi -and $script:padFlash -gt 0)
            $g.FillRectangle($(if ($isHit) { $bGold } else { $bCard }), $px, 410, 113, 84)
            $g.DrawRectangle($pGold, $px, 410, 113, 84)
            $g.DrawString($padNames[$pi], $fSub, $(if ($isHit) { $bDark } else { $bTxt }), (New-Object System.Drawing.RectangleF($px, 410, 113, 84)), $sfC)
        }
        $pGold.Dispose(); $bGold.Dispose(); $pCyan.Dispose(); $bCyan.Dispose(); $pPink.Dispose(); $bPink.Dispose()
    } elseif ($tName -eq "WALKMAN E507") {
        $g.Clear([System.Drawing.Color]::FromArgb(10, 14, 22))
        $pOut = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(56, 189, 248), 2)
        $gpOut = New-Object System.Drawing.Drawing2D.GraphicsPath
        $gpOut.AddArc(1, 1, 26, 26, 180, 90); $gpOut.AddArc(732, 1, 26, 26, 270, 90)
        $gpOut.AddArc(732, 492, 26, 26, 0, 90); $gpOut.AddArc(1, 492, 26, 26, 90, 90)
        $gpOut.CloseFigure(); $g.DrawPath($pOut, $gpOut); $gpOut.Dispose(); $pOut.Dispose()

        $g.FillRectangle($bCard, 18, 14, 84, 26); $g.DrawRectangle($pAcc, 18, 14, 84, 26)
        $g.DrawString("THEME", $fSub, $bAcc, (New-Object System.Drawing.RectangleF(18, 14, 84, 26)), $sfC)
        $g.FillEllipse($bCard, 716, 12, 28, 28); $g.DrawString("X", $fTop, $bRed, 723, 17)

        $gpCase = New-Object System.Drawing.Drawing2D.GraphicsPath
        $gpCase.AddArc(115, 196, 128, 128, 90, 180); $gpCase.AddArc(427, 196, 128, 128, 270, 180); $gpCase.CloseFigure()
        $bAcr = New-Object System.Drawing.Drawing2D.LinearGradientBrush((New-Object System.Drawing.Point(115, 196)), (New-Object System.Drawing.Point(115, 324)), [System.Drawing.Color]::FromArgb(85, 226, 232, 240), [System.Drawing.Color]::FromArgb(25, 148, 163, 184))
        $pAcr = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(210, 226, 232, 240), 3)
        $g.FillPath($bAcr, $gpCase); $g.DrawPath($pAcr, $gpCase)

        $gpBody = New-Object System.Drawing.Drawing2D.GraphicsPath
        $gpBody.AddArc(124, 205, 110, 110, 90, 180); $gpBody.AddArc(432, 205, 110, 110, 270, 180); $gpBody.CloseFigure()
        $bMetal = New-Object System.Drawing.Drawing2D.LinearGradientBrush((New-Object System.Drawing.Point(124, 205)), (New-Object System.Drawing.Point(124, 315)), [System.Drawing.Color]::FromArgb(46, 94, 130), [System.Drawing.Color]::FromArgb(16, 38, 58))
        $pMetal = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(148, 210, 245), 1.5)
        $g.FillPath($bMetal, $gpBody); $g.DrawPath($pMetal, $gpBody)

        $g.SetClip($gpCase)
        $bGlare = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(30, 255, 255, 255))
        $g.FillPolygon($bGlare, @((New-Object System.Drawing.Point(155,196)), (New-Object System.Drawing.Point(255,196)), (New-Object System.Drawing.Point(210,324)), (New-Object System.Drawing.Point(120,324))))
        $pTopLine = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, 255, 255, 255), 2)
        $g.DrawLine($pTopLine, 175, 201, 495, 201); $pTopLine.Dispose(); $bGlare.Dispose()
        $g.ResetClip(); $gpCase.Dispose(); $gpBody.Dispose(); $bAcr.Dispose(); $pAcr.Dispose(); $bMetal.Dispose(); $pMetal.Dispose()

        $bNeck = New-Object System.Drawing.Drawing2D.LinearGradientBrush((New-Object System.Drawing.Point(525, 218)), (New-Object System.Drawing.Point(525, 302)), [System.Drawing.Color]::FromArgb(226, 232, 240), [System.Drawing.Color]::FromArgb(100, 116, 139))
        $pChrome = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(51, 65, 85), 2)
        $g.FillRectangle($bNeck, 526, 224, 34, 72); $g.DrawRectangle($pChrome, 526, 224, 34, 72)
        $g.FillRectangle($bNeck, 560, 216, 48, 88); $g.DrawRectangle($pChrome, 560, 216, 48, 88)
        for ($ny = 224; $ny -le 296; $ny += 8) { $g.DrawLine($pChrome, 564, $ny, 604, $ny) }
        $g.FillEllipse($bNeck, 594, 220, 44, 80); $g.DrawEllipse($pChrome, 594, 220, 44, 80)
        $g.DrawString("►||", $fSub, $bDark, (New-Object System.Drawing.RectangleF(596, 244, 40, 32)), $sfC)
        $g.DrawString("◄", $fSub, $bDark, 566, 220); $g.DrawString("►", $fSub, $bDark, 566, 282)
        $bNeck.Dispose(); $pChrome.Dispose()

        $bBtn = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(226, 232, 240))
        $pBtn = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(71, 85, 105), 1.5)
        $g.FillEllipse($bBtn, 464, 218, 18, 18); $g.DrawEllipse($pBtn, 464, 218, 18, 18)
        $g.FillEllipse($bBtn, 464, 284, 18, 18); $g.DrawEllipse($pBtn, 464, 284, 18, 18)
        $g.DrawString("W", $fSub, $bDark, 467, 219); $g.DrawString("S", $fSub, $bDark, 467, 285)
        $bBtn.Dispose(); $pBtn.Dispose()

        $i0 = Wrap $script:browseIdx; $pos = $script:player.Position
        $bOled = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 253, 255))
        $bOledDim = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(186, 230, 253))
        $bWmLogo = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(75, 226, 232, 240))
        $g.DrawString("SONY", $fTop, $bOledDim, 144, 252)
        $g.DrawString("W.", $fTit, $bWmLogo, 492, 248)
        $wTag = if ($script:waveMode) { "MY WAVE" } elseif ($script:shuffle) { "SHUFFLE" } else { "Network Walkman" }
        $g.DrawString("♪ $wTag", $fSub, $bOledDim, 206, 222)
        $sTitle = if ($tracks[$i0].BaseName.Length -gt 23) { $tracks[$i0].BaseName.Substring(0, 23) + ".." } else { $tracks[$i0].BaseName }
        $g.DrawString($sTitle, $fTit, $bOled, 206, 244)
        $stIcon = if ($script:paused) { "||" } else { "►" }
        $volPct = [int]([Math]::Round($script:vol * 100))
        $g.DrawString(("$stIcon {0:mm\:ss}  VOL:{1}%  {2:00}/{3:00}" -f $pos, $volPct, ($i0 + 1), $tracks.Count), $fSub, $bOledDim, 206, 276)
        $bOled.Dispose(); $bOledDim.Dispose(); $bWmLogo.Dispose()
    } else {
        $g.Clear($cBg)
        if ($tName -eq "BETA") {
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::None
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
            $pScan = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(14, 34, 197, 94), 1)
            for ($sy = 4; $sy -lt 518; $sy += 4) { $g.DrawLine($pScan, 2, $sy, 756, $sy) }
            $pScan.Dispose(); $g.DrawRectangle($pAcc, 1, 1, 757, 517); $g.DrawRectangle($pAcc, 3, 3, 753, 513)
        } else {
            if ($tName -eq "PERSONA 3") {
                $bSlash = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(18, 0, 212, 255))
                $g.FillPolygon($bSlash, @((New-Object System.Drawing.Point(520,0)), (New-Object System.Drawing.Point(660,0)), (New-Object System.Drawing.Point(440,520)), (New-Object System.Drawing.Point(300,520)))); $bSlash.Dispose()
            }
            $gpOut = New-Object System.Drawing.Drawing2D.GraphicsPath
            $r = 26; $w = 758; $h = 518
            $gpOut.AddArc(1, 1, $r, $r, 180, 90); $gpOut.AddArc($w - $r, 1, $r, $r, 270, 90)
            $gpOut.AddArc($w - $r, $h - $r, $r, $r, 0, 90); $gpOut.AddArc(1, $h - $r, $r, $r, 90, 90)
            $gpOut.CloseFigure(); $g.DrawPath($pAcc, $gpOut); $gpOut.Dispose()
        }

        $g.DrawString("HIFI WALKER", $fTop, $bAcc, 22, 14)
        $wCol = if ($script:waveMode) { $bAcc } else { $bGray }
        $g.FillRectangle($bCard, 495, 11, 118, 24)
        if ($script:waveMode) { $g.DrawRectangle($pAcc, 495, 11, 118, 24) } else { $g.DrawRectangle($pGray, 495, 11, 118, 24) }
        $g.DrawString($(if ($script:waveMode) { "WAVE: ON" } else { "WAVE: OFF" }), $fSub, $wCol, (New-Object System.Drawing.RectangleF(495, 11, 118, 24)), $sfC)
        $g.DrawString(("{0:00} / {1:00}" -f ((Wrap $script:browseIdx) + 1), $tracks.Count), $fTop, $bGray, 632, 14)
        $g.FillEllipse($bCard, 716, 10, 28, 28); $g.DrawString("X", $fTop, $bRed, 723, 15)

        $m = $script:waveMorph; $targetCx = 434.0; $targetCy = 116.0; $shiftPx = [int]($script:shelfOffset * 115)
        if ($m -lt 0.98) {
            $g.DrawArc($pAcc, 40, 145, 680, 140, 180, 180)
            $s2 = [int](104 * (1.0 - $m * 0.85)); $s1 = [int](138 * (1.0 - $m * 0.85))
            $xL2 = [int]($shiftPx + 34 + ($targetCx - 86) * $m); $yL2 = [int](86 + ($targetCy - 138) * $m)
            $xR2 = [int]($shiftPx + 622 + ($targetCx - 674) * $m); $yR2 = [int](86 + ($targetCy - 138) * $m)
            $xL1 = [int]($shiftPx + 136 + ($targetCx - 205) * $m); $yL1 = [int](56 + ($targetCy - 125) * $m)
            $xR1 = [int]($shiftPx + 486 + ($targetCx - 555) * $m); $yR1 = [int](56 + ($targetCy - 125) * $m)
            if ($s2 -gt 6) {
                $g.DrawImage($(if ($tName -eq "BETA") { $coverMap[$tracks[(Wrap ($script:browseIdx - 2))].FullName].PixBmp } else { $coverMap[$tracks[(Wrap ($script:browseIdx - 2))].FullName].Bmp }), $xL2, $yL2, $s2, $s2)
                $g.DrawImage($(if ($tName -eq "BETA") { $coverMap[$tracks[(Wrap ($script:browseIdx + 2))].FullName].PixBmp } else { $coverMap[$tracks[(Wrap ($script:browseIdx + 2))].FullName].Bmp }), $xR2, $yR2, $s2, $s2)
            }
            if ($s1 -gt 6) {
                $g.DrawImage($(if ($tName -eq "BETA") { $coverMap[$tracks[(Wrap ($script:browseIdx - 1))].FullName].PixBmp } else { $coverMap[$tracks[(Wrap ($script:browseIdx - 1))].FullName].Bmp }), $xL1, $yL1, $s1, $s1)
                $g.DrawImage($(if ($tName -eq "BETA") { $coverMap[$tracks[(Wrap ($script:browseIdx + 1))].FullName].PixBmp } else { $coverMap[$tracks[(Wrap ($script:browseIdx + 1))].FullName].Bmp }), $xR1, $yR1, $s1, $s1)
            }
        }

        $i0 = Wrap $script:browseIdx; $bmp0 = if ($tName -eq "BETA") { $coverMap[$tracks[$i0].FullName].PixBmp } else { $coverMap[$tracks[$i0].FullName].Bmp }
        $pos0 = $script:player.Position; $dur0 = if ($script:player.NaturalDuration.HasTimeSpan) { $script:player.NaturalDuration.TimeSpan } else { [TimeSpan]::Zero }
        $tPct = if ($dur0.TotalSeconds -gt 0) { [Math]::Min(1.0, $pos0.TotalSeconds / $dur0.TotalSeconds) } else { 0.0 }

        if ($tName -eq "RETRO") {
            $bWell = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(7, 6, 5))
            $g.FillRectangle($bWell, 256, 28, 248, 176); $g.DrawRectangle($pAcc, 256, 28, 248, 176)
            $g.DrawLine($pGray, 256, 28, 268, 40); $g.DrawLine($pGray, 504, 28, 492, 40)
            $g.DrawLine($pGray, 256, 204, 268, 192); $g.DrawLine($pGray, 504, 204, 492, 192); $bWell.Dispose()
            $g.FillRectangle($bCard, 268, 40, 224, 152); $g.DrawRectangle($pGray, 268, 40, 224, 152)
            $g.FillRectangle($bDark, 278, 48, 204, 34); $g.DrawRectangle($pAcc, 278, 48, 204, 34)
            $g.DrawImage($bmp0, 282, 51, 28, 28); $g.DrawString("CASSETTE // C-90", $fSub, $bAcc, 316, 51)
            $sName = if ($tracks[$i0].BaseName.Length -gt 19) { $tracks[$i0].BaseName.Substring(0, 19) + ".." } else { $tracks[$i0].BaseName }
            $g.DrawString($sName, $fSub, $bTxt, 316, 65)
            $g.FillRectangle($bDark, 284, 88, 192, 58); $g.DrawRectangle($pGray, 284, 88, 192, 58)
            $rLeft = [int](33 - 13 * $tPct); $rRight = [int](20 + 13 * $tPct)
            $bTape = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(110, 62, 34))
            $g.FillEllipse($bTape, (330 - $rLeft), (117 - $rLeft), ($rLeft * 2), ($rLeft * 2))
            $g.FillEllipse($bTape, (430 - $rRight), (117 - $rRight), ($rRight * 2), ($rRight * 2)); $bTape.Dispose()
            foreach ($rcx in @(330, 430)) {
                $g.FillEllipse($bCard, ($rcx - 15), 102, 30, 30); $g.DrawEllipse($pAcc, ($rcx - 15), 102, 30, 30)
                for ($sp = 0; $sp -lt 6; $sp++) {
                    $rad = (($script:discAngle + $sp * 60) * [Math]::PI) / 180.0
                    $g.DrawLine($pAcc, [int]($rcx + [Math]::Cos($rad)*6), [int](117 + [Math]::Sin($rad)*6), [int]($rcx + [Math]::Cos($rad)*14), [int](117 + [Math]::Sin($rad)*14))
                }
            }
            $g.FillPolygon($bDark, @((New-Object System.Drawing.Point(296,192)), (New-Object System.Drawing.Point(312,158)), (New-Object System.Drawing.Point(448,158)), (New-Object System.Drawing.Point(464,192))))
            $g.DrawLine($pAcc, 306, 173, 454, 173)
        } else {
            $g.FillRectangle($bCard, 286, 22, 188, 188); $g.DrawRectangle($pGray, 286, 22, 188, 188)
            $g.DrawEllipse($pGray, 294, 30, 172, 172); $g.FillEllipse($bDark, 363, 99, 34, 34)
            $slideX = [float](54.0 * $script:doorOpen); $cx = 380.0 + $slideX; $cy = 116.0
            $st = $g.Save(); $g.TranslateTransform($cx, $cy); $g.RotateTransform($script:discAngle)
            $gp = New-Object System.Drawing.Drawing2D.GraphicsPath; $gp.AddEllipse(-86, -86, 172, 172); $g.SetClip($gp)
            if ($m -gt 0.65) {
                $bSilver = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(165, 175, 190))
                $bSilver2 = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(215, 225, 238))
                $g.FillEllipse($bSilver, -86, -86, 172, 172)
                $g.FillPie($bSilver2, -86, -86, 172, 172, 20, 45); $g.FillPie($bSilver2, -86, -86, 172, 172, 200, 45)
                $bSilver.Dispose(); $bSilver2.Dispose()
            } else { $g.DrawImage($bmp0, -86, -86, 172, 172) }
            $g.DrawLine($pShine, -86, -25, 86, 25); $g.DrawLine($pShine, -25, -86, 25, 86)
            $g.ResetClip(); $gp.Dispose()
            $g.DrawEllipse($pAcc, -86, -86, 172, 172); $g.FillEllipse($bDark, -14, -14, 28, 28); $g.DrawEllipse($pAcc, -22, -22, 44, 44)
            $g.Restore($st)
            $doorW = [int][Math]::Max(16, 188 * (1.0 - 0.88 * $script:doorOpen))
            $g.DrawImage($bmp0, 286, 22, $doorW, 188); $g.DrawRectangle($pAcc, 286, 22, $doorW, 188)
            if ($doorW -gt 80) {
                $g.FillRectangle($bDark, 288, 184, ($doorW - 4), 24)
                $g.DrawString("CLICK TO OPEN", $fSub, $bAcc, (New-Object System.Drawing.RectangleF(288, 184, ($doorW - 4), 24)), $sfC)
            }
        }
        $g.DrawString($tracks[$i0].BaseName, $fTit, $bTxt, (New-Object System.Drawing.RectangleF(30, 230, 700, 28)), $sfC)
        $hint = if ($script:mode -eq "scratch") { if ($tName -eq "RETRO") { "WINDING TAPE..." } else { "SCRATCHING DISC..." } } elseif ($script:playIdx -ge 0) { "Now playing: " + $tracks[$script:playIdx].BaseName } else { "Now playing: -" }
        $g.DrawString($hint, $fSub, $bAcc, (New-Object System.Drawing.RectangleF(30, 258, 700, 22)), $sfC)

        $pos = $script:player.Position; $dur = if ($script:player.NaturalDuration.HasTimeSpan) { $script:player.NaturalDuration.TimeSpan } else { [TimeSpan]::Zero }
        $pct = if ($dur.TotalSeconds -gt 0) { [Math]::Min(1.0, $pos.TotalSeconds / $dur.TotalSeconds) } else { 0.0 }
        $g.DrawString(("{0:mm\:ss}" -f $pos), $fSub, $bGray, 52, 294); $g.DrawString(("{0:mm\:ss}" -f $dur), $fSub, $bGray, 662, 294)
        $g.FillRectangle($bCard, 108, 298, 544, 8); $g.FillRectangle($bAcc, 108, 298, [int](544 * $pct), 8)

        if ($tName -eq "BETA") {
            $g.FillRectangle($bCard, 40, 342, 680, 140); $g.DrawRectangle($pAcc, 40, 342, 680, 140)
        } else {
            $gpDock = New-Object System.Drawing.Drawing2D.GraphicsPath
            $dr = 24; $dx = 40; $dy = 342; $dw = 680; $dh = 140
            $gpDock.AddArc($dx, $dy, $dr, $dr, 180, 90); $gpDock.AddArc($dx + $dw - $dr, $dy, $dr, $dr, 270, 90)
            $gpDock.AddArc($dx + $dw - $dr, $dy + $dh - $dr, $dr, $dr, 0, 90); $gpDock.AddArc($dx, $dy + $dh - $dr, $dr, $dr, 90, 90)
            $gpDock.CloseFigure(); $g.FillPath($bCard, $gpDock); $g.DrawPath($pGray, $gpDock); $gpDock.Dispose()
        }

        $shCol = if ($script:shuffle) { $bAcc } else { $bGray }
        $g.FillRectangle($bDark, 58, 370, 100, 34); $g.DrawRectangle($pGray, 58, 370, 100, 34)
        $g.DrawString($(if ($script:shuffle) { "SHUF: ON" } else { "SHUF: OFF" }), $fSub, $shCol, (New-Object System.Drawing.RectangleF(58, 370, 100, 34)), $sfC)
        $sfxCol = if ($script:sfxEnabled) { $bAcc } else { $bGray }
        $g.FillRectangle($bDark, 58, 416, 100, 34); $g.DrawRectangle($pGray, 58, 416, 100, 34)
        $g.DrawString($(if ($script:sfxEnabled) { "SFX: ON" } else { "SFX: OFF" }), $fSub, $sfxCol, (New-Object System.Drawing.RectangleF(58, 416, 100, 34)), $sfC)
        $g.FillEllipse($bDark, 258, 384, 56, 56); $g.DrawEllipse($pGray, 258, 384, 56, 56); $g.DrawString("|<<", $fTop, $bTxt, (New-Object System.Drawing.RectangleF(258, 384, 56, 56)), $sfC)
        $g.FillEllipse($bDark, 342, 373, 76, 76); $g.DrawEllipse($pAcc, 342, 373, 76, 76)
        $cTxt = if ((Wrap $script:browseIdx) -eq $script:playIdx) { if ($script:paused) { "PLAY" } else { "PAUSE" } } else { "PLAY" }
        $g.DrawString($cTxt, $fTop, $bAcc, (New-Object System.Drawing.RectangleF(342, 373, 76, 76)), $sfC)
        $g.FillEllipse($bDark, 446, 384, 56, 56); $g.DrawEllipse($pGray, 446, 384, 56, 56); $g.DrawString(">>|", $fTop, $bTxt, (New-Object System.Drawing.RectangleF(446, 384, 56, 56)), $sfC)
        $g.FillEllipse($bDark, 537, 374, 76, 76); $g.DrawEllipse($pGray, 537, 374, 76, 76)
        $volSweep = [float](360.0 * $script:vol)
        if ($volSweep -gt 1) { $g.DrawArc($pVol, 535, 372, 80, 80, -90, $volSweep) }
        $g.DrawString(("{0}%" -f [int]([Math]::Round($script:vol * 100))), $fSub, $bAcc, (New-Object System.Drawing.RectangleF(537, 374, 76, 76)), $sfC)
        $g.DrawString("VOL", $fSub, $bGray, (New-Object System.Drawing.RectangleF(537, 454, 76, 18)), $sfC)
        $g.FillRectangle($bDark, 632, 388, 72, 48); $g.DrawRectangle($pAcc, 632, 388, 72, 48); $g.DrawString("THEME", $fSub, $bAcc, (New-Object System.Drawing.RectangleF(632, 388, 72, 48)), $sfC)
    }

    if ($script:themeMenuOpen) {
        $bDim = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(215, 8, 11, 18))
        $g.FillRectangle($bDim, 2, 2, 756, 516)
        $g.FillRectangle($bCard, 195, 22, 370, 480); $g.DrawRectangle($pAcc, 195, 22, 370, 480)
        $g.DrawString("SELECT DESIGN THEME", $fTop, $bAcc, 220, 38); $g.DrawString("X", $fTop, $bRed, 538, 38)
        $descs = @("AMBILIGHT // Auto cover color", "PERSONA 3 // Dark Hour Blue", "Y2K CHROME // Retro Walkman", "OLED STEALTH // Pure Black", "BETA // First Terminal Build", "RETRO // Cassette Deck Well", "WALKMAN E507 // Crystal Blue")
        $swatches = @($script:accentColor, [System.Drawing.Color]::FromArgb(0, 212, 255), [System.Drawing.Color]::FromArgb(148, 163, 184), [System.Drawing.Color]::FromArgb(244, 63, 94), [System.Drawing.Color]::FromArgb(34, 197, 94), [System.Drawing.Color]::FromArgb(245, 158, 11), [System.Drawing.Color]::FromArgb(125, 211, 252))
        for ($k = 0; $k -lt 7; $k++) {
            $yy = 96 + ($k * 50); $isSel = ($k -eq $script:previewThemeIdx)
            $bItem = New-Object System.Drawing.SolidBrush($(if ($isSel) { [System.Drawing.Color]::FromArgb(35, 52, 78) } else { [System.Drawing.Color]::FromArgb(18, 24, 36) }))
            $g.FillRectangle($bItem, 220, $yy, 320, 40)
            if ($isSel) { $g.DrawRectangle($pAcc, 220, $yy, 320, 40) } else { $g.DrawRectangle($pGray, 220, $yy, 320, 40) }
            $bSw = New-Object System.Drawing.SolidBrush($swatches[$k]); $g.FillEllipse($bSw, 232, $yy + 10, 20, 20)
            $g.DrawString($descs[$k], $fSub, $bTxt, 262, $yy + 12); $bItem.Dispose(); $bSw.Dispose()
        }
        $g.FillRectangle($bAcc, 220, 446, 320, 40)
        $g.DrawString("APPLY THEME", $fTop, $bDark, (New-Object System.Drawing.RectangleF(220, 446, 320, 40)), $sfC)
        $bDim.Dispose()
    }

    if ($script:hpAnim -gt 0.01) {
        $alpha = [int]([Math]::Min(230, $script:hpAnim * 255))
        $bOv = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb([int]($alpha * 0.75), 6, 10, 18))
        $g.FillRectangle($bOv, 2, 2, 756, 516); $bOv.Dispose()
    }

    $bCard.Dispose(); $bTxt.Dispose(); $bAcc.Dispose(); $pAcc.Dispose(); $pVol.Dispose(); $pShine.Dispose()
})
$form.KeyPreview = $true
$form.Add_KeyDown({
    param($s, $e)
    if ($e.KeyCode -eq "Up") { $script:vol = [Math]::Min(1.0, [Math]::Round($script:vol + 0.05, 2)); $script:player.Volume = $script:vol }
    elseif ($e.KeyCode -eq "Down") { $script:vol = [Math]::Max(0.0, [Math]::Round($script:vol - 0.05, 2)); $script:player.Volume = $script:vol }
    elseif ($e.KeyCode -eq "Space") { if ($script:paused) { $script:player.Play(); $script:paused = $false } else { $script:player.Pause(); $script:paused = $true } }
})

$form.Add_MouseWheel({
    param($s, $e)
    if ($e.Y -ge 335 -or $script:themes[$script:themeIdx] -eq "WALKMAN E507") {
        $step = if ($e.Delta -gt 0) { 0.05 } else { -0.05 }
        $script:vol = [Math]::Max(0.0, [Math]::Min(1.0, [Math]::Round($script:vol + $step, 2)))
        $script:player.Volume = $script:vol
    } else {
        if ($e.Delta -gt 0) { $script:browseIdx = Wrap ($script:browseIdx - 1); $script:shelfOffset = -1.0 }
        else { $script:browseIdx = Wrap ($script:browseIdx + 1); $script:shelfOffset = 1.0 }
        $script:targetDoor = if ((Wrap $script:browseIdx) -eq $script:playIdx) { 1.0 } else { 0.0 }
    }
    if ($script:padFlash -gt 0) { $script:padFlash-- }
    if (-not $script:deckBPaused) {
        $script:discBAngle = ($script:discBAngle + 2.8) % 360
        if ($script:playerB.NaturalDuration.HasTimeSpan -and $script:playerB.Position.TotalSeconds -ge ($script:playerB.NaturalDuration.TimeSpan.TotalSeconds - 0.35)) {
            Load-DeckB ($script:deckBIdx + 1)
        }
    }

    $form.Invalidate()
})

$form.Add_MouseDown({
    param($s, $e)
    $x = $e.X; $y = $e.Y
    if ($script:themeMenuOpen) {
        if ($x -ge 220 -and $x -le 540) {
            if ($y -ge 96 -and $y -le 136) { $script:previewThemeIdx = 0; $form.Invalidate(); return }
            if ($y -ge 146 -and $y -le 186) { $script:previewThemeIdx = 1; $form.Invalidate(); return }
            if ($y -ge 196 -and $y -le 236) { $script:previewThemeIdx = 2; $form.Invalidate(); return }
            if ($y -ge 246 -and $y -le 286) { $script:previewThemeIdx = 3; $form.Invalidate(); return }
            if ($y -ge 296 -and $y -le 336) { $script:previewThemeIdx = 4; $form.Invalidate(); return }
            if ($y -ge 346 -and $y -le 386) { $script:previewThemeIdx = 5; $form.Invalidate(); return }
            if ($y -ge 396 -and $y -le 436) { $script:previewThemeIdx = 6; $form.Invalidate(); return }
            if ($y -ge 446 -and $y -le 486) {
                $script:themeIdx = $script:previewThemeIdx; $script:themeMenuOpen = $false; $script:hpAnim = 1.0
                if ($script:themes[$script:themeIdx] -eq "BETA") { $form.Region = $null } else { $form.Region = New-Object System.Drawing.Region($gpWin) }
                $form.Invalidate(); return
            }
        }
        if ($x -ge 525 -and $x -le 565 -and $y -ge 25 -and $y -le 65) { $script:themeMenuOpen = $false; $form.Invalidate(); return }
        return
    }

    if ($script:themes[$script:themeIdx] -eq "WALKMAN E507") {
        if ($x -ge 715 -and $y -le 42) { $form.Close(); return }
        if ($x -ge 18 -and $x -le 102 -and $y -ge 14 -and $y -le 40) { $script:previewThemeIdx = $script:themeIdx; $script:themeMenuOpen = $true; $form.Invalidate(); return }
        if ($x -ge 460 -and $x -le 486 -and $y -ge 214 -and $y -le 240) { $script:waveMode = -not $script:waveMode; if ($script:waveMode) { PlayTrack (Get-NextWaveTrack) }; $form.Invalidate(); return }
        if ($x -ge 460 -and $x -le 486 -and $y -ge 280 -and $y -le 306) { $script:shuffle = -not $script:shuffle; $form.Invalidate(); return }
        if ($x -ge 556 -and $x -le 596 -and $y -ge 214 -and $y -le 256) { PlayTrack ($(if ($script:waveMode) { Get-NextWaveTrack } else { $script:playIdx - 1 })); return }
        if ($x -ge 556 -and $x -le 596 -and $y -ge 262 -and $y -le 304) { PlayTrack ($(if ($script:waveMode) { Get-NextWaveTrack } elseif ($script:shuffle) { $rand.Next(0, $tracks.Count) } else { $script:playIdx + 1 })); return }
        if ($x -ge 594 -and $x -le 642 -and $y -ge 218 -and $y -le 302) {
            if ($script:paused) { $script:player.Play(); $script:paused = $false } else { $script:player.Pause(); $script:paused = $true }
            $form.Invalidate(); return
        }
        $script:mode = "drag"; $script:dragStart = $e.Location; return
    }
    if ($x -ge 715 -and $y -le 42) { $form.Close(); return }
    if ($x -ge 495 -and $x -le 615 -and $y -ge 10 -and $y -le 38) {
        $script:waveMode = -not $script:waveMode
        if ($script:waveMode) { PlayTrack (Get-NextWaveTrack) }
        $form.Invalidate(); return
    }
    if ($y -ge 290 -and $y -le 314 -and $x -ge 108 -and $x -le 652 -and $script:player.NaturalDuration.HasTimeSpan) {
        $script:player.Position = [TimeSpan]::FromSeconds((($x - 108) / 544.0) * $script:player.NaturalDuration.TimeSpan.TotalSeconds); return
    }

    if ($script:themes[$script:themeIdx] -eq "RETRO" -and $x -ge 268 -and $x -le 492 -and $y -ge 40 -and $y -le 192) {
        $script:mode = "scratch"; $script:player.Volume = [Math]::Max(0.12, $script:vol * 0.35)
        $reelCx = if ($x -lt 380) { 330.0 } else { 430.0 }
        $script:lastMouseAngle = [Math]::Atan2(($y - 117.0), ($x - $reelCx)) * (180.0 / [Math]::PI); return
    }
    $discCx = 380.0 + (54.0 * $script:doorOpen); $discCy = 116.0
    $ddx = $x - $discCx; $ddy = $y - $discCy
    if ($script:doorOpen -gt 0.7 -and [Math]::Sqrt($ddx*$ddx + $ddy*$ddy) -le 88) {
        $script:mode = "scratch"; $script:player.Volume = [Math]::Max(0.12, $script:vol * 0.35)
        $script:lastMouseAngle = [Math]::Atan2($ddy, $ddx) * (180.0 / [Math]::PI); return
    }
    if ($x -ge 286 -and $x -le 474 -and $y -ge 22 -and $y -le 210) {
        if ((Wrap $script:browseIdx) -eq $script:playIdx) {
            if ($script:paused) { $script:player.Play(); $script:paused = $false } else { $script:player.Pause(); $script:paused = $true }
        } else { PlayTrack $script:browseIdx }
        return
    }
    if ($x -ge 34 -and $x -le 138 -and $y -ge 56 -and $y -le 194) { $script:browseIdx = Wrap ($script:browseIdx - 2); $script:shelfOffset = -2.0; $script:targetDoor = 0.0; return }
    if ($x -ge 136 -and $x -le 274 -and $y -ge 56 -and $y -le 194) { $script:browseIdx = Wrap ($script:browseIdx - 1); $script:shelfOffset = -1.0; $script:targetDoor = 0.0; return }
    if ($x -ge 486 -and $x -le 624 -and $y -ge 56 -and $y -le 194) { $script:browseIdx = Wrap ($script:browseIdx + 1); $script:shelfOffset = 1.0; $script:targetDoor = 0.0; return }
    if ($x -ge 622 -and $x -le 726 -and $y -ge 56 -and $y -le 194) { $script:browseIdx = Wrap ($script:browseIdx + 2); $script:shelfOffset = 2.0; $script:targetDoor = 0.0; return }

    if ($y -ge 342 -and $y -le 482) {
        if ($x -ge 58 -and $x -le 158 -and $y -ge 370 -and $y -le 404) { $script:shuffle = -not $script:shuffle; return }
        if ($x -ge 58 -and $x -le 158 -and $y -ge 416 -and $y -le 450) { $script:sfxEnabled = -not $script:sfxEnabled; return }
        if ($x -ge 258 -and $x -le 314 -and $y -ge 384 -and $y -le 440) {
            if ($script:waveMode) { $script:spinBoost = -38.0; if ($script:sfxEnabled) { $script:scratchSfx.Play() }; PlayTrack (Get-NextWaveTrack) }
            else { PlayTrack ($(if ($script:playIdx -ge 0) { $script:playIdx - 1 } else { $script:browseIdx - 1 })) }
            return
        }
        if ($x -ge 342 -and $x -le 418 -and $y -ge 373 -and $y -le 449) {
            if ((Wrap $script:browseIdx) -eq $script:playIdx) {
                if ($script:paused) { $script:player.Play(); $script:paused = $false } else { $script:player.Pause(); $script:paused = $true }
            } else { PlayTrack $script:browseIdx }
            return
        }
        if ($x -ge 446 -and $x -le 502 -and $y -ge 384 -and $y -le 440) {
            if ($script:waveMode) { $script:spinBoost = 38.0; PlayTrack (Get-NextWaveTrack) }
            else { PlayTrack ($(if ($script:shuffle) { $rand.Next(0, $tracks.Count) } else { $script:playIdx + 1 })) }
            return
        }
        $vdx = $x - 575; $vdy = $y - 412
        if ([Math]::Sqrt($vdx*$vdx + $vdy*$vdy) -le 56) {
            $script:mode = "wheelVol"; $script:lastMouseAngle = [Math]::Atan2($vdy, $vdx) * (180.0 / [Math]::PI); return
        }
        if ($x -ge 632 -and $x -le 704 -and $y -ge 388 -and $y -le 436) { $script:previewThemeIdx = $script:themeIdx; $script:themeMenuOpen = $true; $form.Invalidate(); return }
    }
    $script:mode = "drag"; $script:dragStart = $e.Location
})

$form.Add_MouseMove({
    param($s, $e)
    if ($script:mode -eq "drag") {
        $form.Location = New-Object System.Drawing.Point(($form.Left + $e.X - $script:dragStart.X), ($form.Top + $e.Y - $script:dragStart.Y))
    } elseif ($script:mode -eq "scratch" -and $script:player.NaturalDuration.HasTimeSpan) {
        $discCx = if ($script:themes[$script:themeIdx] -eq "RETRO") { 380.0 } else { 380.0 + (54.0 * $script:doorOpen) }; $discCy = 116.0
        $ang = [Math]::Atan2(($e.Y - $discCy), ($e.X - $discCx)) * (180.0 / [Math]::PI)
        $delta = $ang - $script:lastMouseAngle
        if ($delta -gt 180) { $delta -= 360 } elseif ($delta -lt -180) { $delta += 360 }
        $script:lastMouseAngle = $ang
        $script:discAngle = ($script:discAngle + $delta + 360) % 360
        $newSec = [Math]::Max(0.0, [Math]::Min($script:player.NaturalDuration.TimeSpan.TotalSeconds - 0.5, $script:player.Position.TotalSeconds + ($delta * 0.08)))
        $script:player.Position = [TimeSpan]::FromSeconds($newSec)
        if ($script:sfxEnabled -and $delta -lt -1.5 -and ([Environment]::TickCount - $script:lastSfxTick) -gt 350) {
            $script:lastSfxTick = [Environment]::TickCount; $script:scratchSfx.Play()
        }
    } elseif ($script:mode -eq "faderA") {
        $script:volA = [Math]::Max(0.0, [Math]::Min(1.0, (256.0 - $e.Y) / 170.0)); Update-MixerVolumes
    } elseif ($script:mode -eq "faderB") {
        $script:volB = [Math]::Max(0.0, [Math]::Min(1.0, (256.0 - $e.Y) / 170.0)); Update-MixerVolumes
    } elseif ($script:mode -eq "xfade") {
        $script:xfade = [Math]::Max(0.0, [Math]::Min(1.0, ($e.X - 295.0) / 170.0)); Update-MixerVolumes

    } elseif ($script:mode -eq "wheelVol") {
        $ang = [Math]::Atan2(($e.Y - 412), ($e.X - 575)) * (180.0 / [Math]::PI)
        $delta = $ang - $script:lastMouseAngle
        if ($delta -gt 180) { $delta -= 360 } elseif ($delta -lt -180) { $delta += 360 }
        $script:lastMouseAngle = $ang
        $script:vol = [Math]::Max(0.0, [Math]::Min(1.0, $script:vol + ($delta / 240.0)))
        $script:player.Volume = $script:vol
    }
})
$form.Add_MouseUp({ if ($script:mode -eq "scratch") { $script:player.Volume = $script:vol }; $script:mode = "none" })

$t = New-Object System.Windows.Forms.Timer; $t.Interval = 33
$t.Add_Tick({
    if ($script:hpAnim -gt 0.01) { $script:hpAnim = [Math]::Max(0.0, $script:hpAnim - 0.045) }
    if ([Math]::Abs($script:shelfOffset) -gt 0.01) { $script:shelfOffset *= 0.76 } else { $script:shelfOffset = 0.0 }
    $targetM = if ($script:waveMode) { 1.0 } else { 0.0 }
    $dm = $targetM - $script:waveMorph
    if ([Math]::Abs($dm) -gt 0.01) { $script:waveMorph += $dm * 0.16 } else { $script:waveMorph = $targetM }
    if ([Math]::Abs($script:spinBoost) -gt 0.2) {
        $script:discAngle = ($script:discAngle + $script:spinBoost + 360) % 360
        $script:spinBoost *= 0.88
    } else { $script:spinBoost = 0.0 }
    if ($script:player.NaturalDuration.HasTimeSpan -and -not $script:paused -and -not $script:scoredCurrent -and $script:player.Position.TotalSeconds -ge 20.0 -and $script:playIdx -ge 0) {
        $script:scoredCurrent = $true
        $tNameKey = $tracks[$script:playIdx].Name
        $script:waveScores[$tNameKey] = [int]$script:waveScores[$tNameKey] + 1
        Save-WaveScores
    }
    $d = $script:targetDoor - $script:doorOpen
    if ([Math]::Abs($d) -gt 0.01) { $script:doorOpen += $d * 0.18 } else { $script:doorOpen = $script:targetDoor }
    if ((Wrap $script:browseIdx) -eq $script:playIdx -and -not $script:paused -and $script:mode -ne "scratch") { $script:discAngle = ($script:discAngle + 2.8) % 360 }
    if ($script:player.NaturalDuration.HasTimeSpan -and -not $script:paused -and $script:mode -ne "scratch") {
        if ($script:player.Position.TotalSeconds -ge ($script:player.NaturalDuration.TimeSpan.TotalSeconds - 0.35)) {
            PlayTrack ($(if ($script:waveMode) { Get-NextWaveTrack } elseif ($script:shuffle) { $rand.Next(0, $tracks.Count) } else { $script:playIdx + 1 }))
        }
    }
    if ($script:padFlash -gt 0) { $script:padFlash-- }
    if (-not $script:deckBPaused) {
        $script:discBAngle = ($script:discBAngle + 2.8) % 360
        if ($script:playerB.NaturalDuration.HasTimeSpan -and $script:playerB.Position.TotalSeconds -ge ($script:playerB.NaturalDuration.TimeSpan.TotalSeconds - 0.35)) {
            Load-DeckB ($script:deckBIdx + 1)
        }
    }

    $form.Invalidate()
})
$t.Start()

PlayTrack 0
[System.Windows.Forms.Application]::Run($form)
$t.Stop(); $script:player.Stop(); $script:player.Close(); $script:playerB.Stop(); $script:playerB.Close()

