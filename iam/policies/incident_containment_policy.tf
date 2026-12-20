# Containment for the incident agent (ansible roles/applications/
# incident-agent, `contain` tool; added 2026-12-19, cost containment
# 2026-12-20). It can switch access keys off (or back on), see what EC2 and
# Lambda are running, stop instances and freeze Lambda functions: every
# action reversible ("stop, don't delete", the owner's choice). No create,
# no delete, no policy changes, no S3. The bastion (tag Name=Bastion) is
# never stopped. Its key is a Vault static role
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
        },
        {
            "Sid": "SeeWhatIsRunning",
            "Effect": "Allow",
            "Action": [
                "ec2:DescribeRegions",
                "ec2:DescribeInstances",
                "lambda:ListFunctions",
                "lambda:GetFunction"
            ],
            "Resource": "*"
        },
        {
            "Sid": "StopSpendReversibly",
            "Effect": "Allow",
            "Action": [
                "ec2:StopInstances",
                "ec2:StartInstances",
                "lambda:PutFunctionConcurrency",
                "lambda:DeleteFunctionConcurrency"
            ],
            "Resource": "*"
        },
        {
            "Sid": "NeverTheBastion",
            "Effect": "Deny",
            "Action": ["ec2:StopInstances"],
            "Resource": "*",
            "Condition": {"StringEquals": {"ec2:ResourceTag/Name": "Bastion"}}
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
