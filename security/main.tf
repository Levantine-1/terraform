# Free AWS security guardrails (added 2026-12-19, after the 2026-12-17 key
# leak). Every resource here is no-cost:
#   - IAM Access Analyzer, external-access type: flags anything (bucket,
#     role, KMS key...) reachable from outside the account. (The
#     "unused access" analyzer type is paid; not used.)
#   - Cost Anomaly Detection: AWS's own model notices when spend jumps. This
#     is the backstop that catches a stolen key running up a bill (Bedrock
#     "LLMjacking", crypto-mining) even if every log-based alert missed it.
#   - One monthly cost budget, on actual and forecast spend.
#
# Both alerts go to an SNS topic, not email: the owner rarely reads email.
# SNS posts them over HTTPS to a secret path on levantine.io. The AWS bastion
# forwards it over WireGuard to sns_receiver.py on `service`, which checks
# AWS's signature and raises a category=security alert, so the incident agent
# investigates and may contain (ansible roles/applications/security_monitoring).
# SNS's first 100,000 HTTPS deliveries a month are free.
#
# The secret path token lives in Vault (kv/security/sns_hook, key `token`),
# not here: this repo is public.

variable "monthly_budget_usd" {
  description = "Monthly AWS spend that triggers the budget alert (actual > 100%, forecast > 100%)."
  type        = string
  default     = "30"
}

variable "anomaly_threshold_usd" {
  description = "Minimum absolute impact, in USD, of a cost anomaly worth an alert."
  type        = number
  default     = 5
}

data "vault_kv_secret_v2" "sns_hook" {
  mount = "kv"
  name  = "security/sns_hook"
}

data "aws_caller_identity" "current" {}

resource "aws_accessanalyzer_analyzer" "account" {
  analyzer_name = "account-external-access"
  type          = "ACCOUNT"
}

# Sharing that is meant to exist. Without these rules the analyzer's first
# scan opened 12 tickets (2026-12-20). Each rule matches the role AND who it
# trusts, so the same role trusting anyone else is still a new, active finding.
# (What a trust policy's conditions allow is not part of a finding: a changed
# trust policy is AwsIamChangeByUnexpectedPrincipal's job.)
resource "aws_accessanalyzer_archive_rule" "github_actions_roles" {
  analyzer_name = aws_accessanalyzer_analyzer.account.analyzer_name
  rule_name     = "github-actions-ci-roles"

  filter {
    criteria = "resource"
    contains = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/github_actions_"]
  }
  filter {
    criteria = "principal.Federated"
    eq       = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/token.actions.githubusercontent.com"]
  }
}

resource "aws_accessanalyzer_archive_rule" "sso_admin_role" {
  analyzer_name = aws_accessanalyzer_analyzer.account.analyzer_name
  rule_name     = "identity-center-admin-role"

  filter {
    criteria = "resource"
    contains = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AdministratorAccess_"]
  }
  filter {
    criteria = "principal.Federated"
    contains = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:saml-provider/AWSSSO_"]
  }
}

resource "aws_accessanalyzer_archive_rule" "organization_access_role" {
  analyzer_name = aws_accessanalyzer_analyzer.account.analyzer_name
  rule_name     = "organization-account-access-role"

  filter {
    criteria = "resource"
    eq       = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/OrganizationAccountAccessRole"]
  }
  filter {
    criteria = "principal.AWS"
    eq       = ["361127977446"] # the organization's management account
  }
}

# ---------------------------------------------------------- delivery ----

resource "aws_sns_topic" "cost_alerts" {
  name = "cost-alerts"
}

resource "aws_sns_topic_policy" "cost_alerts" {
  arn = aws_sns_topic.cost_alerts.arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AwsBillingMayPublish"
        Effect    = "Allow"
        Principal = { Service = ["budgets.amazonaws.com", "costalerts.amazonaws.com"] }
        Action    = "SNS:Publish"
        Resource  = aws_sns_topic.cost_alerts.arn
        Condition = { StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id } }
      },
      {
        Sid       = "OwnerAccountManages"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
        Action    = ["SNS:Publish", "SNS:Subscribe", "SNS:GetTopicAttributes", "SNS:SetTopicAttributes", "SNS:ListSubscriptionsByTopic"]
        Resource  = aws_sns_topic.cost_alerts.arn
      },
    ]
  })
}

resource "aws_sns_topic_subscription" "webhook" {
  topic_arn = aws_sns_topic.cost_alerts.arn
  protocol  = "https"
  endpoint  = "https://levantine.io/hooks/aws-sns/${data.vault_kv_secret_v2.sns_hook.data["token"]}"
  # sns_receiver.py confirms the subscription itself (after checking the
  # signature), so Terraform need not wait for a human.
  endpoint_auto_confirms = true
}

# ------------------------------------------------------------ sources ----

resource "aws_ce_anomaly_monitor" "services" {
  name              = "all-services"
  monitor_type      = "DIMENSIONAL"
  monitor_dimension = "SERVICE"
}

resource "aws_ce_anomaly_subscription" "sns" {
  depends_on       = [aws_sns_topic_policy.cost_alerts]
  name             = "cost-anomaly-to-incident-agent"
  frequency        = "IMMEDIATE" # SNS delivery requires IMMEDIATE
  monitor_arn_list = [aws_ce_anomaly_monitor.services.arn]

  subscriber {
    type    = "SNS"
    address = aws_sns_topic.cost_alerts.arn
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
  depends_on   = [aws_sns_topic_policy.cost_alerts]
  name         = "monthly-total"
  budget_type  = "COST"
  limit_amount = var.monthly_budget_usd
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator       = "GREATER_THAN"
    threshold                 = 100
    threshold_type            = "PERCENTAGE"
    notification_type         = "ACTUAL"
    subscriber_sns_topic_arns = [aws_sns_topic.cost_alerts.arn]
  }

  notification {
    comparison_operator       = "GREATER_THAN"
    threshold                 = 100
    threshold_type            = "PERCENTAGE"
    notification_type         = "FORECASTED"
    subscriber_sns_topic_arns = [aws_sns_topic.cost_alerts.arn]
  }
}

output "cost_alerts_topic_arn" {
  value = aws_sns_topic.cost_alerts.arn
}
