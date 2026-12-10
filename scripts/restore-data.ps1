<#
Restores .\restore (from export-data.ps1) into the production stack, after checking the
checksums. Used for the local test of compose.prod.yml; restore-data.sh does the same on EC2.

    .\scripts\restore-data.ps1 -EnvFile .env.prod.local
#>
param(
    [string]$EnvFile = ".env.prod.local",
    [string]$Dir = "restore",
    [string]$Collection = "trialsentinel_chunks",
    [string]$PgUser = "trialsentinel",
    [string]$PgDb = "trialsentinel"
)
$ErrorActionPreference = "Stop"
$compose = @("compose", "-f", "compose.prod.yml", "--env-file", $EnvFile)

function Invoke-Checked([scriptblock]$Command) {
    & $Command
    if ($LASTEXITCODE -ne 0) { throw "command failed ($LASTEXITCODE): $Command" }
}

foreach ($line in Get-Content "$Dir/SHA256SUMS") {
    $hash, $name = $line -split "\s+", 2
    if ((Get-FileHash "$Dir/$name" -Algorithm SHA256).Hash.ToLower() -ne $hash) {
        throw "checksum mismatch: $name"
    }
}
Write-Host "Checksums OK."

Invoke-Checked { docker @compose up -d --wait postgres qdrant redis }
Invoke-Checked { docker @compose cp "$Dir/trialsentinel.dump" postgres:/tmp/trialsentinel.dump }
Invoke-Checked { docker @compose exec -T postgres pg_restore -U $PgUser -d $PgDb --clean --if-exists --no-owner /tmp/trialsentinel.dump }

$recover = "import httpx; r = httpx.put('http://qdrant:6333/collections/$Collection/snapshots/recover?wait=true', json={'location': 'file:///qdrant/snapshots/restore/$Collection.snapshot'}, timeout=900); print(r.status_code, r.text[:300]); r.raise_for_status()"
Invoke-Checked { docker @compose run --rm --no-deps migrate python -c $recover }

Invoke-Checked { docker @compose up -d --wait }
Write-Host "Restored. Check: Invoke-RestMethod http://127.0.0.1:8000/readyz"
