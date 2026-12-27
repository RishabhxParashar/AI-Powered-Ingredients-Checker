param(
    [string]$ImagesDir = "ml_training\real_images",
    [string]$OutCsv = "ml_training\real_images_ocr_unlabeled.csv"
)

$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType=WindowsRuntime]
$null = [Windows.Storage.FileAccessMode, Windows.Storage, ContentType=WindowsRuntime]
$null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics.Imaging, ContentType=WindowsRuntime]
$null = [Windows.Graphics.Imaging.SoftwareBitmap, Windows.Graphics.Imaging, ContentType=WindowsRuntime]
$null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType=WindowsRuntime]
$null = [Windows.Globalization.Language, Windows.Globalization, ContentType=WindowsRuntime]

$asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
})[0]

function Await([object]$WinRtTask, [Type]$ResultType) {
    $asTask = $asTaskGeneric.MakeGenericMethod($ResultType)
    $netTask = $asTask.Invoke($null, @($WinRtTask))
    $netTask.Wait(-1) | Out-Null
    return $netTask.Result
}

$engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
if ($null -eq $engine) {
    $lang = New-Object Windows.Globalization.Language("en-US")
    $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage($lang)
}
if ($null -eq $engine) {
    throw "Windows OCR Engine is not available on this machine."
}

function Escape-Csv([string]$s) {
    $clean = $s.Replace("`r", " ").Replace("`n", " ").Replace('"', '""').Trim()
    return '"' + $clean + '"'
}

$absDir = (Resolve-Path $ImagesDir).Path
$files = Get-ChildItem -Path $absDir -File | Where-Object { $_.Extension -in @('.jpg', '.jpeg', '.png') } | Sort-Object Name

$linesOut = New-Object System.Collections.Generic.List[string]
$linesOut.Add("sample_id,text,label,y_center,height,width,left")

$totalLines = 0
foreach ($file in $files) {
    $sampleId = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
    try {
        $storageFile = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($file.FullName)) ([Windows.Storage.StorageFile])
        $stream = Await ($storageFile.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
        $decoder = Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
        $bitmap = Await ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
        $result = Await ($engine.RecognizeAsync($bitmap)) ([Windows.Media.Ocr.OcrResult])
        $stream.Dispose()

        $ocrLines = @($result.Lines)
        if ($ocrLines.Count -eq 0) {
            Write-Host "$sampleId : 0 lines"
            continue
        }

        $minLeft = [double]::PositiveInfinity
        $maxRight = [double]::NegativeInfinity
        $minTop = [double]::PositiveInfinity
        $maxBottom = [double]::NegativeInfinity

        $boxes = @()
        foreach ($ol in $ocrLines) {
            $words = @($ol.Words)
            if ($words.Count -eq 0) { continue }
            $l = ($words | ForEach-Object { $_.BoundingRect.X } | Measure-Object -Minimum).Minimum
            $t = ($words | ForEach-Object { $_.BoundingRect.Y } | Measure-Object -Minimum).Minimum
            $r = ($words | ForEach-Object { $_.BoundingRect.X + $_.BoundingRect.Width } | Measure-Object -Maximum).Maximum
            $b = ($words | ForEach-Object { $_.BoundingRect.Y + $_.BoundingRect.Height } | Measure-Object -Maximum).Maximum
            if ($l -lt $minLeft) { $minLeft = $l }
            if ($r -gt $maxRight) { $maxRight = $r }
            if ($t -lt $minTop) { $minTop = $t }
            if ($b -gt $maxBottom) { $maxBottom = $b }
            $boxes += [PSCustomObject]@{ Text = $ol.Text; Left = $l; Top = $t; Right = $r; Bottom = $b }
        }

        $totalW = [Math]::Max(1.0, $maxRight - $minLeft)
        $totalH = [Math]::Max(1.0, $maxBottom - $minTop)

        foreach ($bx in $boxes) {
            $yc = [Math]::Min(1.0, [Math]::Max(0.0, ((($bx.Top + $bx.Bottom) / 2.0) - $minTop) / $totalH))
            $h = [Math]::Min(1.0, [Math]::Max(0.0, ($bx.Bottom - $bx.Top) / $totalH))
            $w = [Math]::Min(1.0, [Math]::Max(0.0, ($bx.Right - $bx.Left) / $totalW))
            $lf = [Math]::Min(1.0, [Math]::Max(0.0, ($bx.Left - $minLeft) / $totalW))
            $row = ("{0},{1},,{2},{3},{4},{5}" -f `
                (Escape-Csv $sampleId), `
                (Escape-Csv $bx.Text), `
                $yc.ToString("0.0000", [System.Globalization.CultureInfo]::InvariantCulture), `
                $h.ToString("0.0000", [System.Globalization.CultureInfo]::InvariantCulture), `
                $w.ToString("0.0000", [System.Globalization.CultureInfo]::InvariantCulture), `
                $lf.ToString("0.0000", [System.Globalization.CultureInfo]::InvariantCulture))
            $linesOut.Add($row)
            $totalLines++
        }
        Write-Host "$sampleId : $($boxes.Count) lines"
    } catch {
        $ex = $_.Exception
        while ($ex.InnerException) { $ex = $ex.InnerException }
        Write-Host "WARN $sampleId (line $($_.InvocationInfo.ScriptLineNumber)): $($ex.GetType().Name): $($ex.Message)"
    }
}

$outAbs = Join-Path (Get-Location) $OutCsv
[System.IO.File]::WriteAllLines($outAbs, $linesOut, [System.Text.Encoding]::UTF8)
Write-Host "Wrote $totalLines OCR lines from $($files.Count) images to $OutCsv"
