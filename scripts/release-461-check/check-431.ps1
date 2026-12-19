$ErrorActionPreference='Stop'
$base=Join-Path $PSScriptRoot '../wg24'
$assets=Join-Path $PSScriptRoot 'assets'
$scratch=Join-Path $PSScriptRoot ('probe-'+[guid]::NewGuid().ToString('N'))
New-Item $scratch -ItemType Directory | Out-Null
Copy-Item (Join-Path $PSScriptRoot "legacy/package.json") $scratch
$manifest=Get-Content -Raw -Encoding utf8 (Join-Path $base 'launcher/UpdateManifest.cs')
$service=Get-Content -Raw -Encoding utf8 (Join-Path $base 'launcher/UpdateService.cs')
$manifest=$manifest.Replace('Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData)','UpgradeFixture.Scratch').Replace('new HttpClientHandler { UseProxy = false }','new UpgradeFixture()')
$service=($service -replace '(?s)new HttpClientHandler\s*\{\s*UseProxy = true,.*?\}', 'new UpgradeFixture()').Replace('Process.Start(psi);','UpgradeFixture.Capture(psi);').Replace('Path.GetTempPath()', 'UpgradeFixture.Scratch')
if ($service.Contains('Process.Start(') -or $service.Contains('HttpClientHandler') -or $manifest.Contains('HttpClientHandler')) { throw 'unexpected fixture source' }
Set-Content (Join-Path $scratch 'Service.cs') $service -Encoding utf8NoBOM
Set-Content (Join-Path $scratch 'Manifest.cs') $manifest -Encoding utf8NoBOM
Add-Type -Path (Join-Path $scratch 'Service.cs'),(Join-Path $scratch 'Manifest.cs'),(Join-Path $PSScriptRoot 'UpgradeFixture.cs')
[UpgradeFixture]::Scratch=$scratch
[UpgradeFixture]::Assets=$assets
[UpgradeFixture]::OldManifest=Join-Path $base 'release-manifest.json'
$check=[WhaleLauncher.UpdateManifestService]::FetchAsync($scratch).GetAwaiter().GetResult()
if($check.Current -ne '4.3.1' -or !$check.HasUpdate -or $check.Manifest.Latest -ne '4.6.1' -or $check.Policy.ToString() -ne 'Warn'){throw ($check|ConvertTo-Json -Depth 3)}
"4.3.1 -> 4.6.1 policy $($check.Policy) sequence $($check.Manifest.ManifestVersion)"
foreach($range in @($true,$false)){
  [UpgradeFixture]::Handoff=$false
  [UpgradeFixture]::RangeSupported=$range
  $result=[WhaleLauncher.UpdateService]::ApplyAsync($scratch,$check.Manifest.Latest,$null).GetAwaiter().GetResult()
  if(!$result.HandedToInstaller -or ![UpgradeFixture]::Handoff -or !$result.Ok){throw $result.Error}
  "Range=$range checksum and setup handoff OK, total ranges $([UpgradeFixture]::Parts)"
}
$scriptPath=Join-Path $scratch 'whale-update/4.6.1/apply.ps1'
$oldPath=Join-Path $scratch '旧版本 有空格'
New-Item -ItemType Directory $oldPath | Out-Null
$exe=Join-Path $oldPath 'WhaleLauncher.exe'
New-Item -ItemType File $exe | Out-Null
$setup=Join-Path $scratch 'whale-update/4.6.1/whale-girl-4.6.1-setup.exe'
$calls=[System.Collections.Generic.List[string]]::new()
function Start-Process([string]$FilePath,[string[]]$ArgumentList,[switch]$Wait,[switch]$PassThru) {
  $calls.Add($FilePath + ' ' + ($ArgumentList -join ' '))
  if($PassThru){return [pscustomobject]@{ExitCode=0}}
}
& $scriptPath -Setup $setup -AppExe $exe -ProcessId 2147483647
if($calls.Count -ne 2 -or !$calls[0].Contains('/DIR="'+$oldPath+'"') -or $calls[1].Trim() -ne $exe){throw 'wrong target'}
'Original apply.ps1 installer target and relaunch arguments OK (mocked process starts)'
