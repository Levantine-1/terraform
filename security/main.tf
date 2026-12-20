# Free AWS security guardrails (added 2026-12-19, after the 2026-12-17 key
# leak). Every resource here is no-cost:
#   - IAM Access Analyzer, external-access type: flags anything (bucket,
#     role, KMS key...) reachable from outside the account. (The
#     "unused access" analyzer type is paid; not used.)
#   - Cost Anomaly Detection: AWS's own model emails when spend jumps. This
#     is the backstop that catches a stolen key running up a bill (Bedrock
#     "LLMjacking", crypto-mining) even if every log-based alert missed it.
#   - One monthly cost budget: emails when actual or forecast spend crosses
#     the limit.
#
# The notification address is read from Vault (kv/security/alert_contact,
# key `email`), not committed: this repo is public.

variable "monthly_budget_usd" {
  description = "Monthly AWS spend that triggers the budget emails (actual > 100%, forecast > 100%)."
  type        = string
  default     = "30"
}

variable "anomaly_threshold_usd" {
  description = "Minimum absolute impact, in USD, of a cost anomaly worth an email."
  type        = number
  default     = 5
}

data "vault_kv_secret_v2" "alert_contact" {
  mount = "kv"
  name  = "security/alert_contact"
}

locals {
  alert_email = data.vault_kv_secret_v2.alert_contact.data["email"]
}

resource "aws_accessanalyzer_analyzer" "account" {
  analyzer_name = "account-external-access"
  type          = "ACCOUNT"
}

resource "aws_ce_anomaly_monitor" "services" {
  name              = "all-services"
  monitor_type      = "DIMENSIONAL"
  monitor_dimension = "SERVICE"
}

resource "aws_ce_anomaly_subscription" "email" {
  name             = "cost-anomaly-email"
  frequency        = "DAILY"
  monitor_arn_list = [aws_ce_anomaly_monitor.services.arn]

  subscriber {
    type    = "EMAIL"
    address = local.alert_email
  }

  threshold_expression {
    dimension {
      key           = "ANOMALY_TOTAL_IMPACT_ABSOLUTE"
      match_options = ["GREATER_THAN_OR_EQUAL"]
      values        = [tostring(var.anomaly_threshold_usd)]
    }
  }
}

resource "aws_budgets_budget" "monthly" {
  name         = "monthly-total"
  budget_type  = "COST"
  limit_amount = var.monthly_budget_usd
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [local.alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [local.alert_email]
  }
}
