# Outgoing email for the home lab's sign-in service (Authentik, ansible
# roles/applications/authentik): invitations, password/passkey recovery,
# "new user waiting for approval". Key owned by Vault
# (aws/static-creds/ses_smtp); the playbook turns it into an SES SMTP
# password. Send only, and only as no-reply@levantine.io.

resource "aws_iam_policy" "ses_smtp_policy" {
  name        = "ses_smtp_policy"
  description = "Send email through SES as no-reply@levantine.io"
  policy      = <<EOF2
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": ["ses:SendRawEmail", "ses:SendEmail"],
            "Resource": "*",
            "Condition": {
                "StringEquals": {"ses:FromAddress": "no-reply@levantine.io"}
            }
        }
    ]
}
EOF2
}

variable "groups_in_ses_smtp_policy" {
  description = "List of groups to attach this policy to."
  type        = list(string)
  default     = ["ses_smtp_group"]
}

resource "aws_iam_group_policy_attachment" "ses_smtp_policy_group_attachment" {
  for_each   = { for group in var.groups_in_ses_smtp_policy : group => group }
  group      = each.value
  policy_arn = aws_iam_policy.ses_smtp_policy.arn
}
