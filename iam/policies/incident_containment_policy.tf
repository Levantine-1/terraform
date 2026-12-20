# Containment for the incident agent (ansible roles/applications/
# incident-agent, `contain` tool, action deactivate_aws_key; added
# 2026-12-19). When a security alert shows an access key used from an
# unknown IP, the agent switches that key off. It can list keys and set them
# Inactive (or back to Active, for the owner's recovery), and nothing else:
# no create, no delete, no policy changes. Its key is a Vault static role
# (aws/static-creds/incident_containment).

resource "aws_iam_policy" "incident_containment_policy" {
  name        = "incident_containment_policy"
  description = "Incident agent: deactivate (or reactivate) IAM user access keys, nothing else"
  policy      = <<EOF2
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "ToggleAccessKeys",
            "Effect": "Allow",
            "Action": [
                "iam:ListUsers",
                "iam:ListAccessKeys",
                "iam:GetAccessKeyLastUsed",
                "iam:UpdateAccessKey"
            ],
            "Resource": "*"
        }
    ]
}
EOF2
}

variable "groups_in_incident_containment_policy" {
  description = "List of groups to attach this policy to."
  type        = list(string)
  default     = ["incident_containment_group"]
}

resource "aws_iam_group_policy_attachment" "incident_containment_policy_group_attachment" {
  for_each = { for group in var.groups_in_incident_containment_policy : group => group }
    group      = each.value
    policy_arn = aws_iam_policy.incident_containment_policy.arn
}
