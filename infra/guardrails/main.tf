# Account guardrails that outlive every deploy: a monthly cost budget with email alerts.
# Apply once; never destroyed by `infra/app` teardown.
#   terraform -chdir=infra/guardrails init
#   terraform -chdir=infra/guardrails apply -var "alert_email=you@example.com"

terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.50" }
  }
}

provider "aws" {
  region = var.region
  default_tags { tags = { Project = "trialsentinel", Stack = "guardrails", ManagedBy = "terraform" } }
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "alert_email" {
  description = "Where budget alerts go."
  type        = string
}

variable "monthly_limit_usd" {
  type    = number
  default = 10
}

resource "aws_budgets_budget" "monthly" {
  name         = "trialsentinel-monthly"
  budget_type  = "COST"
  limit_amount = format("%.2f", var.monthly_limit_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  dynamic "notification" {
    for_each = [50, 80, 100]
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.alert_email]
    }
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.alert_email]
  }
}

output "budget" {
  value = "${aws_budgets_budget.monthly.name}: ${aws_budgets_budget.monthly.limit_amount} USD/month"
}
