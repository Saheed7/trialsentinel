# ADR 0007: Single-instance AWS deployment with no inbound access

- Status: accepted
- Date: 2026-12-10

## Context

TrialSentinel needs a reproducible cloud deployment for demos and the paper's artefact, at a
cost close to zero between demos. The production compose stack (PR #24) already
runs locally with the evaluated data restored from checksummed exports.

## Decision

- **One EC2 instance** (t3.large) runs `compose.prod.yml`. Managed alternatives (ECS
  Fargate, RDS, a load balancer, NAT) were rejected for now: they cost tens of dollars a
  month while idle and add nothing to a single-user demo. They are the documented next step
  for multi-user or always-on use.
- **No inbound network access.** The security group has no ingress rules and the API binds
  to localhost; operators reach it through SSM Session Manager port forwarding. There are no
  SSH keys, open ports or public endpoints to secure.
- **Deploy-then-destroy.** `deploy.ps1` applies Terraform in two phases (artefacts, then the
  instance, so the instance never boots before its image and data exist); `teardown.ps1`
  destroys everything and checks for tagged leftovers. A $10/month budget with email alerts
  lives in a separate Terraform root so teardown never removes it.
- **Least privilege.** Terraform runs as a `trialsentinel-deployer` role assumed from the
  existing CLI user (no new long-lived keys). The instance role can read only its own SSM
  parameters and bundle, pull only its own image, and invoke Bedrock. IMDSv2 is required,
  with a hop limit of 2 so containers can use the role.
- **Secrets stay out of Terraform and git.** The database password and API-key hashes are
  SSM SecureStrings created by a script; the instance writes them to a 0600 file at boot.
  Terraform state is local and holds no secret values.
- **Same data as the evaluation.** The instance restores the PostgreSQL dump and Qdrant
  snapshot exported locally, after verifying SHA-256 checksums, instead of re-ingesting
  from external APIs whose content changes over time.

## Consequences

- A demo costs cents; forgetting teardown is caught by the budget alert.
- The deployed LLM is a Bedrock model, not the locally evaluated Ollama models; the README
  states this. Accuracy numbers in the paper remain those of the evaluated configuration.
- The deployer's EC2 permission is `ec2:*` limited to us-east-1; narrowing it further by
  tag is possible but brittle for VPC resources.
- Secrets are read at first boot only: rotating them requires a redeploy.
