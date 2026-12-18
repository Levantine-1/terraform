# Write-only access to the config-backups bucket, for the nightly Vault and
# OPNsense backup jobs on `service` (ansible roles/applications/vault_backup
# and roles/applications/opnsense).
#
# No GetObject and no DeleteObject: the jobs only ever upload, so a
# compromised `service` can neither read the backups nor destroy their
# history (the bucket is versioned). Restores use admin credentials.

resource "aws_iam_policy" "config_backup_policy" {
  name        = "config_backup_policy"
  description = "Write-only uploads to the config-backups bucket"
  policy      = <<EOF2
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": ["s3:PutObject"],
            "Resource": "arn:aws:s3:::prod-levantine-config-backups/*"
        }
    ]
}
EOF2
}

variable "groups_in_config_backup_policy" {
  description = "List of groups to attach this policy to."
  type        = list(string)
  default     = ["config_backup_group"]
}

resource "aws_iam_group_policy_attachment" "config_backup_policy_group_attachment" {
  for_each = { for group in var.groups_in_config_backup_policy : group => group }
    group      = each.value
    policy_arn = aws_iam_policy.config_backup_policy.arn
}
