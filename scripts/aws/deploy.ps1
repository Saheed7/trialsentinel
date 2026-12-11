<#
Deploys TrialSentinel to AWS in three steps:
  1. Terraform creates the registry, bucket, IAM and network (no instance yet).
  2. The API image is built and pushed to ECR; compose file, restore script and data
     (.\restore from export-data.ps1) are uploaded to the private bucket.
  3. Terraform starts the instance, which installs Docker, restores the data and starts.

    .\scripts\aws\deploy.ps1
Prerequisites: docs/deploy-aws.md (deployer role, profile, secrets, guardrails).
#>
param(
    [string]$AwsProfile = "trialsentinel",
    [string]$Region = "us-east-1",
    # Replace a running instance (it is destroyed first; its data goes with it).
    [switch]$Replace
)
$ErrorActionPreference = "Stop"
# Set the profile for this script only, and put the caller's value back afterwards.
$previousProfile = $env:AWS_PROFILE
$env:AWS_PROFILE = $AwsProfile
try {
    $tf = "infra/app"

    function Invoke-Checked([scriptblock]$Command) {
        & $Command
        if ($LASTEXITCODE -ne 0) { throw "command failed ($LASTEXITCODE): $Command" }
    }

    # ---- preflight: fail before anything is created --------------------------------------
    if (-not (Test-Path "restore/SHA256SUMS")) { throw "No .\restore data: run .\scripts\export-data.ps1 first." }
    $arn = aws sts get-caller-identity --query Arn --output text
    if ($LASTEXITCODE -ne 0 -or $arn -notmatch "trialsentinel-deployer") {
        throw "Profile '$AwsProfile' does not assume trialsentinel-deployer (got '$arn'). See docs/deploy-aws.md, one-time setup steps 1-2."
    }
    foreach ($name in "pg_password", "api_keys_sha256") {
        aws ssm get-parameter --region $Region --name "/trialsentinel/$name" --query Parameter.Name --output text | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Missing SSM parameter /trialsentinel/${name}: run .\scripts\aws\put-secrets.ps1 first." }
    }
    if (-not (Get-Command session-manager-plugin -ErrorAction SilentlyContinue)) {
        Write-Warning "Session Manager plugin not found: deploy will work, but you need it for the tunnel."
    }
    if (git status --porcelain) { Write-Warning "Uncommitted changes: the image tag will not match a commit." }
    $tag = (git rev-parse --short HEAD).Trim()

    Write-Host "== 1/3 registry, bucket, IAM, network"
    Invoke-Checked { terraform "-chdir=$tf" init -input=false }
    $existing = (terraform "-chdir=$tf" output -json instance_id 2>$null | Out-String).Trim().Trim('"')
    if ($existing -and $existing -ne "null" -and -not $Replace) {
        throw "Instance $existing is already deployed. Use it, run .\scripts\aws\teardown.ps1, or rerun with -Replace."
    }
    Invoke-Checked { terraform "-chdir=$tf" apply -var "instance_enabled=false" -var "image_tag=$tag" }
    $repo = (terraform "-chdir=$tf" output -raw ecr_repository_url).Trim()
    $bucket = (terraform "-chdir=$tf" output -raw bundle_bucket).Trim()

    Write-Host "== 2/3 image $repo`:$tag and bundle s3://$bucket/bundle/"
    $registry = $repo.Split("/")[0]
    # Piped through cmd.exe: Windows PowerShell 5.1 re-encodes text piped between native
    # programs, which corrupts the token (ECR answers 400 Bad Request).
    Invoke-Checked { cmd /c "aws ecr get-login-password --region $Region | docker login --username AWS --password-stdin $registry" }
    Invoke-Checked { docker build -t "$repo`:$tag" . }
    Invoke-Checked { docker push "$repo`:$tag" }

    $stage = Join-Path ([IO.Path]::GetTempPath()) "trialsentinel-bundle-$tag"
    Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force "$stage/scripts", "$stage/restore" | Out-Null
    Copy-Item compose.prod.yml $stage
    Copy-Item restore/* "$stage/restore/"
    # sha256sum on Linux reads this file: LF line endings, like the shell script below.
    $sums = (Get-Content -Raw restore/SHA256SUMS) -replace "`r`n", "`n"
    [IO.File]::WriteAllText("$stage/restore/SHA256SUMS", $sums)
    # The script runs under bash on Linux: force LF line endings whatever git did on Windows.
    $sh = (Get-Content -Raw scripts/restore-data.sh) -replace "`r`n", "`n"
    [IO.File]::WriteAllText("$stage/scripts/restore-data.sh", $sh)
    Invoke-Checked { aws s3 sync $stage "s3://$bucket/bundle/" --delete --region $Region }
    Remove-Item -Recurse -Force $stage

    Write-Host "== 3/3 instance"
    Invoke-Checked { terraform "-chdir=$tf" apply -var "instance_enabled=true" -var "image_tag=$tag" }
    $id = (terraform "-chdir=$tf" output -raw instance_id).Trim()
    Write-Host ""
    Write-Host "Instance $id is booting; setup takes about 5-10 minutes."
    Write-Host "Follow it:  aws ssm start-session --target $id   then   sudo tail -f /var/log/trialsentinel-boot.log"
    Write-Host "Tunnel:     $(terraform "-chdir=$tf" output -raw tunnel_command)"
    Write-Host "Teardown:   .\scripts\aws\teardown.ps1"
} finally {
    $env:AWS_PROFILE = $previousProfile
}
