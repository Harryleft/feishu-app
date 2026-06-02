param(
  [string]$BaseToken = "P2W4bPDFyaeDFXsxm5pcSVStn7r",
  [string]$TableId = "tblb9fl0OCbUOWJQ",
  [string]$ViewId = "vew8HZVN8A",
  [string]$AppId = "app_4k7ybg46z8stc",
  [string]$SourceDir = "D:\feishu\ai-ammo-mvp",
  [string]$DistDir = "D:\feishu\ai-ammo-mvp-dist",
  [int]$Limit = 200,
  [switch]$NoPublish
)

$ErrorActionPreference = "Stop"
$env:LARK_CLI_NO_PROXY = "1"

$records = @()
$fieldNames = $null
$offset = 0

while ($true) {
  $raw = & lark-cli base +record-list `
    --as user `
    --base-token $BaseToken `
    --table-id $TableId `
    --view-id $ViewId `
    --offset $offset `
    --limit $Limit `
    --format json

  if ($LASTEXITCODE -ne 0) {
    throw "Failed to read Base records at offset $offset."
  }

  $obj = $raw | ConvertFrom-Json
  if (-not $obj.ok) {
    throw "Base record-list returned an error."
  }

  if ($null -eq $fieldNames) {
    $fieldNames = @($obj.data.fields)
  }

  $rows = @($obj.data.data)
  $recordIds = @($obj.data.record_id_list)

  for ($i = 0; $i -lt $rows.Count; $i++) {
    $row = @($rows[$i])
    $record = [ordered]@{ id = $recordIds[$i] }

    for ($j = 0; $j -lt $fieldNames.Count; $j++) {
      $record[$fieldNames[$j]] = $row[$j]
    }

    $records += [pscustomobject]$record
  }

  if (-not $obj.data.has_more -or $rows.Count -eq 0) {
    break
  }

  $offset += $rows.Count
}

$payload = [ordered]@{
  source = [ordered]@{
    baseName = (-join ([char[]](0x751F,0x6001,0x0041,0x0049,0x5F39,0x836F,0x5E93)))
    tableName = (-join ([char[]](0x5168,0x884C,0x4E1A,0x0041,0x0049,0x6848,0x4F8B)))
    viewName = (-join ([char[]](0x8868,0x683C)))
    baseUrl = ("https://bytedance.larkoffice.com/base/{0}?table={1}&view={2}" -f $BaseToken, $TableId, $ViewId)
    syncedAt = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
  }
  fields = $fieldNames
  records = $records
}

New-Item -ItemType Directory -Force -Path $SourceDir | Out-Null
New-Item -ItemType Directory -Force -Path $DistDir | Out-Null

$snapshot = [ordered]@{
  fields = $fieldNames
  records = $records
}
$snapshotJson = $snapshot | ConvertTo-Json -Depth 50 -Compress
$hashBytes = [System.Security.Cryptography.SHA256]::Create().ComputeHash([System.Text.Encoding]::UTF8.GetBytes($snapshotJson))
$currentHash = [System.BitConverter]::ToString($hashBytes).Replace("-", "").ToLowerInvariant()
$hashPath = Join-Path $SourceDir ".data.hash"
$previousHash = if (Test-Path $hashPath) { (Get-Content -Path $hashPath -Raw).Trim() } else { "" }

if ($previousHash -eq $currentHash) {
  Write-Output "No data changes detected. Synced $($records.Count) records. Publish skipped."
  exit 0
}

$json = $payload | ConvertTo-Json -Depth 50 -Compress
Set-Content -Path (Join-Path $SourceDir "data.js") -Value "window.AI_AMMO_DATA = $json;" -Encoding UTF8
Set-Content -Path $hashPath -Value $currentHash -Encoding ASCII

Copy-Item -Path (Join-Path $SourceDir "index.html") -Destination (Join-Path $DistDir "index.html") -Force
Copy-Item -Path (Join-Path $SourceDir "data.js") -Destination (Join-Path $DistDir "data.js") -Force

if ($NoPublish) {
  Write-Output "Data changes detected. Synced $($records.Count) records. Publish skipped."
  exit 0
}

$publish = & lark-cli apps +html-publish --as user --app-id $AppId --path ./ai-ammo-mvp-dist
if ($LASTEXITCODE -ne 0) {
  throw "Failed to publish app."
}

Write-Output $publish
