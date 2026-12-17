$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Invoke-BuildStep([string]$program, [string[]]$options) {
    & $program @options
    if ($LASTEXITCODE -ne 0) { throw "Build failed: $program $options" }
}
Invoke-BuildStep npm.cmd @('ci', '--prefix', '../website', '--no-audit', '--no-fund')
Invoke-BuildStep npm.cmd @('ci', '--ignore-scripts', '--no-audit', '--no-fund')
Invoke-BuildStep node @('../website/node_modules/typescript/bin/tsc')
Invoke-BuildStep node @('build.mjs')
Invoke-BuildStep node @('--import','../website/node_modules/tsx/dist/loader.mjs','test.mjs')
$folder = Join-Path $PSScriptRoot ('out/' + [guid]::NewGuid().ToString('N'))
Invoke-BuildStep dotnet @('publish', 'Lookama.csproj', '-c', 'Release', '--self-contained', 'true', '-o', $folder)
$bundle = Join-Path $folder 'Lookama-Windows-x64'
New-Item -ItemType Directory $bundle | Out-Null
foreach ($item in 'Lookama.exe','dist','LICENSE','Bloub-LICENSE.txt','THIRD_PARTY_NOTICES.md') {
    Copy-Item -LiteralPath (Join-Path $folder $item) -Destination $bundle -Recurse
}
Copy-Item -LiteralPath (Join-Path $bundle 'Lookama.exe') -Destination (Join-Path $bundle 'Lookama.scr')
$zip = Join-Path $PSScriptRoot 'out/Lookama-Windows-x64-preview.zip'
Compress-Archive -LiteralPath $bundle -DestinationPath $zip -Force
Get-FileHash -LiteralPath $zip -Algorithm SHA256
Write-Output $bundle
