# Define IAM users

variable "users" {
  type    = list(string)
  default = ["terraform_admin",
             "terraform_thisper",
             "terraform_theia",
             "terraform_portfolio",
             "terraform_datagateway",
             "terraform_processmining",
             "terraform_pet-care",
             "terraform_dental-care",
             "terraform_education-platform",
             "terraform_real-estate",
             "terraform_booking-movie-ticket",
             "terraform_livecam",
             # Not a terraform runner: the nightly timelapse backup on
             # `service`. Appended last on purpose -- this list is keyed by
             # index, so inserting anywhere else would renumber (and so
             # destroy/recreate) every user after it.
             "timelapse_backup",
             # Write-only uploader for the config-backups bucket (Vault and
             # OPNsense backups on `service`). Appended last, same reason.
             "config_backup",
             # Vault (aws/ engine) identity and the ECR pull user, both with keys
             # owned by Vault. Appended last, same reason as above.
             "vault_aws_engine",
             "ecr_reader",
             # Security monitoring (2026-12-19), keys owned by Vault. Appended
             # last, same reason as above.
             #   security_reader: read-only, for the CloudTrail poller on
             #     `service` (ansible roles/applications/security_monitoring).
             #   incident_containment: can only switch access keys off, for
             #     the incident agent's `contain` tool (deactivate_aws_key).
             "security_reader",
             "incident_containment",
             # Upload-only Immich archive writer (2026-12-28), key owned by
             # Vault. Appended last, same reason as above.
             "immich_archive",
             # SES sender for Authentik's email (2026-12-29), key owned by
             # Vault. Appended last, same reason as above.
             "ses_smtp",
             # Upload-only Frigate export archive writer (2026-12-30), key
             # owned by Vault. Appended last, same reason as above.
             "frigate_archive"
    ]
}

# Create IAM Users (no keys, see below)
resource "aws_iam_user" "create_users" {
  for_each = { for idx, user in var.users : idx => user }
  name     = each.value
}

# No access keys in Terraform (since 2026-12-18). Vault owns every key that
# still exists, as static roles of its AWS engines (ansible
# roles/applications/hashicorp_vault/configure_aws_engines.yml):
#   terraform_admin, timelapse_backup, config_backup, ecr_reader, and the
#   engine's own vault_aws_engine. Consumers read aws/static-creds/<user>.
# The eleven terraform_<app> users have no keys at all: CI pushes to ECR
# through GitHub OIDC roles (iam/oidc) and image pulls use ecr_reader.
# Their users stay only because their groups and policies hang off them.
