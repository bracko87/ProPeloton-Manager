# Windows native PostgreSQL export. NO Docker, no production writes, no raw schema
# committed to Git. Run only after the owner has configured a restricted GitHub
# environment for the exact feature branch. This script never installs tools.
param([switch]$Cleanup)
$ErrorActionPreference = 'Stop'
$repo = 'bracko87/ProPeloton-Manager'
$environment = 'registration-v2-schema-rehearsal'
$branch = 'feature/race-registration-24h-lock-20261215'
$ref = 'okuravitxocyevkexfgi'
function Invoke-GhChecked {
    param([string[]]$Arguments)
    & gh @Arguments
    if ($LASTEXITCODE -ne 0) { throw 'GitHub operation failed. No credentials or schema will be printed.' }
}
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw 'Existing authenticated GitHub CLI is required for protected transfer. Do not install automatically.'
}
if ($Cleanup) {
    Invoke-GhChecked @('variable','delete','REGV2_SCHEMA_READY','--repo',$repo)
    $items = (& gh secret list --env $environment --repo $repo --json name | ConvertFrom-Json)
    if ($LASTEXITCODE -ne 0) { throw 'Could not list temporary secrets.' }
    foreach ($item in $items) {
        if ($item.name -match '^REGV2_SCHEMA_(PART_\d{2}|SHA256)$') {
            Invoke-GhChecked @('secret','delete',$item.name,'--env',$environment,'--repo',$repo)
        }
    }
    Write-Output 'Temporary schema transfer secrets removed.'
    exit
}
foreach ($tool in @('pg_dump','pg_restore')) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool is not available on PATH. Use the existing PostgreSQL 17 installation." }
}
$settings = (& gh api "repos/$repo/environments/$environment" | ConvertFrom-Json)
if ($LASTEXITCODE -ne 0 -or -not $settings.deployment_branch_policy.custom_branch_policies) {
    throw 'Configure the dedicated environment with selected branch access before transfer.'
}
$rules = (& gh api "repos/$repo/environments/$environment/deployment-branch-policies" | ConvertFrom-Json)
if ($LASTEXITCODE -ne 0 -or @($rules.branch_policies).Count -ne 1 -or $rules.branch_policies[0].name -ne $branch -or $rules.branch_policies[0].type -ne 'branch') {
    throw 'The schema environment must allow ONLY the exact PR #330 feature branch.'
}
$reviewers = @($settings.protection_rules | Where-Object { $_.type -eq 'required_reviewers' })
if ($reviewers.Count -eq 0) { throw 'Require an owner-approved reviewer on the protected environment first.' }
$existing = (& gh secret list --env $environment --repo $repo --json name | ConvertFrom-Json)
if ($LASTEXITCODE -ne 0 -or @($existing | Where-Object { $_.name -match '^REGV2_SCHEMA_' }).Count -gt 0) {
    throw 'Previous transfer exists or cannot be checked. Clean it up before a new transfer.'
}
# Use only an already authorized database connection. Set these from the local
# Supabase Connect dialog/session pooler if necessary. Password stays on this PC.
if (-not $env:PGHOST -or -not $env:PGUSER -or $env:PGDATABASE -ne 'postgres') {
    throw 'Provide authorized PGHOST, PGPORT, PGUSER and PGDATABASE=postgres locally. Never paste passwords into chat.'
}
$direct = $env:PGHOST -eq "db.$ref.supabase.co"
$pooler = ($env:PGHOST -match '\.pooler\.supabase\.com$') -and ($env:PGUSER.EndsWith(".$ref")) -and ($env:PGPORT -eq '5432')
if (-not ($direct -or $pooler)) { throw 'Connection is not the expected project direct or session pooler endpoint.' }
if ($env:PGSERVICE -or $env:PGSERVICEFILE -or $env:PGHOSTADDR) { throw 'Unexpected libpq connection override; remove it locally first.' }
$oldOptions = $env:PGOPTIONS
$oldSsl = $env:PGSSLMODE
$oldPassword = $env:PGPASSWORD
$temp = Join-Path ([System.IO.Path]::GetTempPath()) ("registration-v2-" + [Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $temp)
$sent = @()
try {
    if (-not $env:PGPASSWORD) {
        $password = Read-Host 'Authorized database password (local only)' -AsSecureString
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($password)
        try { $env:PGPASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
        finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    }
    $env:PGSSLMODE = 'require'
    $env:PGOPTIONS = '-c default_transaction_read_only=on -c lock_timeout=5000 -c statement_timeout=300000'
    $archive = Join-Path $temp 'schema.dump'
    & pg_dump --schema-only --format=custom --no-publications --no-subscriptions --no-security-labels --file=$archive 2> (Join-Path $temp 'dump.err')
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $archive)) { throw 'Schema-only export failed. Do not reset a production password or use a data backup.' }
    # Keep database credentials out of the GitHub transfer process.
    $env:PGPASSWORD = $null
    $toc = & pg_restore --list $archive 2> (Join-Path $temp 'toc.err')
    if ($LASTEXITCODE -ne 0 -or ($toc | Where-Object { $_ -cmatch '^\d+;\s+\d+\s+\d+\s+(TABLE DATA|MATERIALIZED VIEW DATA|SEQUENCE SET|BLOB|BLOBS|BLOB DATA|BLOB COMMENTS|BLOB METADATA|LARGE OBJECT|LARGE OBJECT DATA|SUBSCRIPTION|SUBSCRIPTION TABLE|USER MAPPING)\s' })) {
        throw 'Archive contains unexpected data/connection entries or invalid archive format.'
    }
    $digest = (Get-FileHash -Algorithm SHA256 $archive).Hash.ToLowerInvariant()
    $compressed = Join-Path $temp 'schema.dump.gz'
    $input = [IO.File]::OpenRead($archive)
    $output = [IO.File]::Create($compressed)
    $gzip = [IO.Compression.GZipStream]::new($output,[IO.Compression.CompressionLevel]::Optimal)
    try { $input.CopyTo($gzip) } finally { $gzip.Dispose(); $output.Dispose(); $input.Dispose() }
    $encoded = [Convert]::ToBase64String([IO.File]::ReadAllBytes($compressed))
    $chunkSize = 40000
    $count = [int][Math]::Ceiling($encoded.Length / $chunkSize)
    if ($count -gt 90) { throw 'Compressed schema exceeds the protected transfer limit. Use a separately approved private transfer method.' }
    for ($i=0; $i -lt $count; $i++) {
        $name = 'REGV2_SCHEMA_PART_{0:D2}' -f $i
        $part = $encoded.Substring($i*$chunkSize,[Math]::Min($chunkSize,$encoded.Length-$i*$chunkSize))
        $part | & gh secret set $name --env $environment --repo $repo
        if ($LASTEXITCODE -ne 0) { throw 'Protected transfer failed.' }
        $sent += $name
    }
    $digest | & gh secret set REGV2_SCHEMA_SHA256 --env $environment --repo $repo
    if ($LASTEXITCODE -ne 0) { throw 'Archive checksum transfer failed.' }
    $sent += 'REGV2_SCHEMA_SHA256'
    Invoke-GhChecked @('variable','set','REGV2_SCHEMA_READY','--body','YES','--repo',$repo)
    Write-Output "Protected schema-only transfer staged in $count chunks. No database credentials uploaded. Notify the PR owner to trigger and approve the isolated workflow."
}
catch {
    foreach ($name in $sent) { & gh secret delete $name --env $environment --repo $repo 2>$null | Out-Null }
    throw
}
finally {
    $env:PGOPTIONS = $oldOptions
    $env:PGSSLMODE = $oldSsl
    $env:PGPASSWORD = $oldPassword
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
