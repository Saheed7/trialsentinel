terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.50" }
  }
  # Local state on purpose: it holds no secrets (they live in SSM, created outside
  # Terraform) and a remote backend would add an always-on cost. See ADR 0007.
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = "trialsentinel", Stack = "app", ManagedBy = "terraform" }
  }
}
