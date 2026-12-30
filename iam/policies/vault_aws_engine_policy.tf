# Identity of Vault's aws/ secrets engine (ansible
# roles/applications/hashicorp_vault/configure_aws_engines.yml). It can only
# manage access keys -- its own (rotate-root) and those of the users Vault
# rotates as static roles. Its key is created once by hand, handed to Vault,
# and immediately replaced by Vault, so no copy exists outside Vault.
resource "aws_iam_policy" "vault_aws_engine_policy" {
  name        = "vault_aws_engine_policy"
  description = "Vault AWS engine: manage access keys of Vault-managed users only"
  policy      = <<EOF2
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "ManageKeysOfVaultManagedUsers",
            "Effect": "Allow",
            "Action": [
                "iam:GetUser",
                "iam:ListAccessKeys",
                "iam:CreateAccessKey",
                "iam:DeleteAccessKey"
            ],
            "Resource": [
                "arn:aws:iam::975050308029:user/vault_aws_engine",
                "arn:aws:iam::975050308029:user/terraform_admin",
                "arn:aws:iam::975050308029:user/timelapse_backup",
                "arn:aws:iam::975050308029:user/config_backup",
                "arn:aws:iam::975050308029:user/ecr_reader",
                "arn:aws:iam::975050308029:user/security_reader",
                "arn:aws:iam::975050308029:user/incident_containment",
                "arn:aws:iam::975050308029:user/immich_archive",
                "arn:aws:iam::975050308029:user/frigate_archive",
                "arn:aws:iam::975050308029:user/ses_smtp"
            ]
        }
    ]
}
EOF2
}

variable "groups_in_vault_aws_engine_policy" {
  description = "List of groups to attach this policy to."
  type        = list(string)
  default     = ["vault_aws_engine_group"]
}

resource "aws_iam_group_policy_attachment" "vault_aws_engine_policy_group_attachment" {
  for_each = { for group in var.groups_in_vault_aws_engine_policy : group => group }
    group      = each.value
    policy_arn = aws_iam_policy.vault_aws_engine_policy.arn
}
