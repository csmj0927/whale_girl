param([switch]$VerifyDiscoveryOnly, [switch]$VerifyDownloadOnly)
$ErrorActionPreference = 'Stop'
$base = Join-Path $PSScriptRoot '../wg24'
$scratch = Join-Path $PSScriptRoot ('online-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $scratch | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'legacy/package.json') $scratch
$manifest = Get-Content -Raw -Encoding utf8 (Join-Path $base 'launcher/UpdateManifest.cs')
$service = Get-Content -Raw -Encoding utf8 (Join-Path $base 'launcher/UpdateService.cs')
$manifest = $manifest.Replace('Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData)', 'UpgradeFixture.Scratch')
$service = $service.Replace('Process.Start(psi);', 'UpgradeFixture.Capture(psi);').Replace('Path.GetTempPath()', 'UpgradeFixture.Scratch')
if ($service.Contains('Process.Start(')) { throw 'Unexpected installer launch path' }
Set-Content (Join-Path $scratch 'Service.cs') $service -Encoding utf8NoBOM
Set-Content (Join-Path $scratch 'Manifest.cs') $manifest -Encoding utf8NoBOM
Add-Type -Path (Join-Path $scratch 'Service.cs'),(Join-Path $scratch 'Manifest.cs'),(Join-Path $PSScriptRoot 'UpgradeFixture.cs')
[UpgradeFixture]::Scratch = $scratch
if (!$VerifyDownloadOnly) {
    $check = [WhaleLauncher.UpdateManifestService]::FetchAsync($scratch).GetAwaiter().GetResult()
    if (!$check.HasUpdate -or $check.Manifest.Latest -ne '4.6.1' -or $check.Policy.ToString() -ne 'Warn') { throw ($check | ConvertTo-Json -Depth 3) }
    Write-Output "Online update check $($check.Current) -> $($check.Manifest.Latest), sequence $($check.Manifest.ManifestVersion)"
}
if ($VerifyDiscoveryOnly) { return }
$result = [WhaleLauncher.UpdateService]::ApplyAsync($scratch, '4.6.1', $null).GetAwaiter().GetResult()
if (!$result.Ok -or !$result.HandedToInstaller -or ![UpgradeFixture]::Handoff) { throw $result.Error }
$download = Join-Path $scratch 'whale-update/4.6.1/whale-girl-4.6.1-setup.exe'
$hash = (Get-FileHash -LiteralPath $download).Hash.ToLowerInvariant()
if ($hash -ne 'd6daae041db9a483cb75d512ef9087b012d8445cc7f8a1fd553e842b6af7398f') { throw 'Online package SHA256 mismatch' }
Write-Output "Online download and SHA256 verification passed. Verified installer handoff (process launch intercepted). $hash"
