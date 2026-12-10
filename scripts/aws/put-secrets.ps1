<#
Creates (or rotates) the app's secrets in SSM Parameter Store as SecureStrings, outside
Terraform so they never enter state files. Prints nothing secret: the new API key goes to
your clipboard only; save it in a password manager.

    .\scripts\aws\put-secrets.ps1                # both secrets
    .\scripts\aws\put-secrets.ps1 -ApiKeyOnly    # rotate the API key, keep the DB password
#>
param(
    [string]$AwsProfile = "trialsentinel",
    [string]$Region = "us-east-1",
    [switch]$ApiKeyOnly
)
$ErrorActionPreference = "Stop"
# Set the profile for this script only, and put the caller's value back afterwards.
$previousProfile = $env:AWS_PROFILE
$env:AWS_PROFILE = $AwsProfile
try {

    function Put-Secure([string]$Name, [string]$Value) {
        aws ssm put-parameter --region $Region --name "/trialsentinel/$Name" --type SecureString --value $Value --overwrite | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "could not write /trialsentinel/$Name" }
        Write-Host "wrote /trialsentinel/$Name"
    }

    if (-not $ApiKeyOnly) {
        $pw = uv run python -c "import secrets; print(secrets.token_urlsafe(32))"
        Put-Secure "pg_password" $pw
    }
    $k = uv run python -c "from trialsentinel.api.security import new_key, hash_key; k = new_key(); print(k); print(hash_key(k))"
    Put-Secure "api_keys_sha256" $k[1]
    Set-Clipboard $k[0]
    Write-Host "New API key copied to your clipboard (not shown). Save it in a password manager now."
    Write-Host "A running instance reads secrets only at first boot: redeploy to apply a rotation."
} finally {
    $env:AWS_PROFILE = $previousProfile
}
