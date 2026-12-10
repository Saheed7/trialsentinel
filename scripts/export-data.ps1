<#
Exports the local development data (PostgreSQL dump + Qdrant snapshot) into .\restore,
with SHA-256 checksums, so the production stack can be restored to exactly the same data.
Run from the repo root with the development stack (docker-compose.yml) running:

    .\scripts\export-data.ps1
#>
param(
    [string]$Out = "restore",
    [string]$Collection = "trialsentinel_chunks",
    [string]$PgUser = "trialsentinel",
    [string]$PgDb = "trialsentinel",
    [string]$QdrantUrl = "http://localhost:6333"
)
$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force $Out | Out-Null

function Invoke-Checked([scriptblock]$Command) {
    & $Command
    if ($LASTEXITCODE -ne 0) { throw "command failed ($LASTEXITCODE): $Command" }
}

Write-Host "Dumping PostgreSQL..."
# Written inside the container and copied out: PowerShell redirection would corrupt binary.
Invoke-Checked { docker compose exec -T postgres pg_dump -U $PgUser -d $PgDb -Fc --no-owner -f /tmp/trialsentinel.dump }
Invoke-Checked { docker compose cp postgres:/tmp/trialsentinel.dump "$Out/trialsentinel.dump" }

Write-Host "Snapshotting Qdrant collection $Collection..."
$snapshot = Invoke-RestMethod -Method Post "$QdrantUrl/collections/$Collection/snapshots?wait=true"
Invoke-WebRequest "$QdrantUrl/collections/$Collection/snapshots/$($snapshot.result.name)" -OutFile "$Out/$Collection.snapshot"

Get-ChildItem $Out -File | Where-Object Name -ne "SHA256SUMS" | ForEach-Object {
    "{0}  {1}" -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower(), $_.Name
} | Set-Content "$Out/SHA256SUMS" -Encoding ascii
Get-Content "$Out/SHA256SUMS"
Write-Host "Done. The restore folder holds trial data: keep it out of git (it is in .gitignore)."
