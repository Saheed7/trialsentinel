<#
Destroys everything the app stack created (instance, network, registry and images, bucket
and data, IAM), then checks that no tagged resource is left. The budget (infra/guardrails)
and the SSM secrets stay; standard parameters cost nothing.

    .\scripts\aws\teardown.ps1                 # shows the plan, asks for "yes"
    .\scripts\aws\teardown.ps1 -AutoApprove    # no question (for consoles that cannot answer it)
#>
param(
    [string]$AwsProfile = "trialsentinel",
    [string]$Region = "us-east-1",
    [switch]$AutoApprove
)
$ErrorActionPreference = "Stop"
# Set the profile for this script only, and put the caller's value back afterwards.
$previousProfile = $env:AWS_PROFILE
$env:AWS_PROFILE = $AwsProfile
try {

    $approve = if ($AutoApprove) { @("-auto-approve") } else { @() }
    terraform -chdir=infra/app destroy -var "instance_enabled=false" @approve
    if ($LASTEXITCODE -ne 0) { throw "terraform destroy failed: rerun it before anything else" }

    Write-Host "Checking for leftovers tagged Project=trialsentinel, Stack=app..."
    $left = aws resourcegroupstaggingapi get-resources --region $Region `
        --tag-filters Key=Project,Values=trialsentinel Key=Stack,Values=app `
        --query "ResourceTagMappingList[].ResourceARN" --output text
    $running = aws ec2 describe-instances --region $Region `
        --filters Name=tag:Project,Values=trialsentinel Name=instance-state-name,Values=pending,running,stopping,stopped `
        --query "Reservations[].Instances[].InstanceId" --output text
    if ($left -or $running) {
        Write-Warning "Still present: $left $running"
        Write-Warning "The tag index can lag by a few minutes; rerun this check before deleting by hand."
    } else {
        Write-Host "Nothing left running. Cost from the app stack is now zero."
    }
} finally {
    $env:AWS_PROFILE = $previousProfile
}
