# Read-only security visibility, for the CloudTrail poller on `service`
# (ansible roles/applications/security_monitoring, added 2026-12-19 after the
# 2026-12-17 key leak). Its key is a Vault static role (aws/static-creds/
# security_reader), rendered by Vault Agent.
#
# Everything here is free: CloudTrail Event history (LookupEvents, the
# 90-day management-event log every account has without a trail), the list
# of enabled regions, Access Analyzer findings, and the IAM credential report.
# Nothing here can change anything.
#
# freetier:GetFreeTierUsage (2026-12-29) is not security but the same kind of
# free, read-only visibility: the egress tracker on `service` (ansible
# roles/applications/monitoring/files/egress-tracker.py) reads the account's
# month-to-date data-transfer-out against the 100 GB free allowance with it.

resource "aws_iam_policy" "security_reader_policy" {
  name        = "security_reader_policy"
  description = "Read CloudTrail Event history, Access Analyzer findings and the IAM credential report"
  policy      = <<EOF2
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "ReadSecurityEvents",
            "Effect": "Allow",
            "Action": [
                "cloudtrail:LookupEvents",
                "ec2:DescribeRegions",
                "access-analyzer:ListAnalyzers",
                "access-analyzer:ListFindings",
                "access-analyzer:GetFinding",
                "iam:GenerateCredentialReport",
                "iam:GetCredentialReport"
            ],
            "Resource": "*"
        },
        {
            "Sid": "ReadFreeTierUsage",
            "Effect": "Allow",
            "Action": ["freetier:GetFreeTierUsage"],
            "Resource": "*"
        }
    ]
}
EOF2
}

variable "groups_in_security_reader_policy" {
  description = "List of groups to attach this policy to."
  type        = list(string)
  default     = ["security_reader_group"]
}

resource "aws_iam_group_policy_attachment" "security_reader_policy_group_attachment" {
  for_each = { for group in var.groups_in_security_reader_policy : group => group }
    group      = each.value
    policy_arn = aws_iam_policy.security_reader_policy.arn
}
