$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$exe = (Resolve-Path 'src-tauri/target/release/bifrost-windows.exe').Path
$source = (Resolve-Path 'src-tauri/icons/icon.ico').Path
$version = (Get-Content package.json | ConvertFrom-Json).version
if ([Diagnostics.FileVersionInfo]::GetVersionInfo($exe).ProductVersion -ne $version) {
  throw 'Built executable version does not match the package'
}
$out = Join-Path (Split-Path $PWD.Path) 'dist/windows-app'
New-Item -ItemType Directory -Force $out | Out-Null
$icons = @{
  'icon-from-exe' = [Drawing.Icon]::ExtractAssociatedIcon($exe)
  'icon-from-source' = [Drawing.Icon]::new($source, 32, 32)
}
try {
  foreach ($entry in $icons.GetEnumerator()) {
    $bitmap = $entry.Value.ToBitmap()
    try {
      $minX = $bitmap.Width; $minY = $bitmap.Height; $maxX = -1; $maxY = -1
      for ($y = 0; $y -lt $bitmap.Height; $y++) {
        for ($x = 0; $x -lt $bitmap.Width; $x++) {
          if ($bitmap.GetPixel($x, $y).A -gt 200) {
            $minX = [Math]::Min($minX, $x); $minY = [Math]::Min($minY, $y)
            $maxX = [Math]::Max($maxX, $x); $maxY = [Math]::Max($maxY, $y)
          }
        }
      }
      if ($minX -ge $bitmap.Width -or $minY -ge $bitmap.Height) { throw 'Empty icon' }
      if (($maxX - $minX + 1) / $bitmap.Width -lt 0.89 -or ($maxY - $minY + 1) / $bitmap.Height -lt 0.89) { throw "$($entry.Key) icon tile is too small" }
      if ($bitmap.GetPixel($minX, $minY).A -gt 32) { throw "$($entry.Key) has square corners" }
      if ($bitmap.GetPixel([int]($bitmap.Width / 2), [int]($bitmap.Height / 2)).A -lt 200) { throw 'Missing icon center' }
      $bitmap.Save((Join-Path $out "$($entry.Key).png"), [Drawing.Imaging.ImageFormat]::Png)
    } finally { $bitmap.Dispose() }
  }
} finally { foreach ($icon in $icons.Values) { $icon.Dispose() } }
Write-Output "Verified $version source and executable icons have transparent rounded corners"
