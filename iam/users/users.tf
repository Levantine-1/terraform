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
             "ecr_reader"
    ]
}

# Create IAM Users and Access Keys
resource "aws_iam_user" "create_users" {
  for_each = { for idx, user in var.users : idx => user }
  name     = each.value
}

# Users whose access keys Vault owns and rotates (aws/ engine static roles,
# ansible roles/applications/hashicorp_vault/configure_aws_engines.yml).
# Terraform creates the user, never a key: consumers read
# aws/static-creds/<user>. The keys that existed before 2026-12-18 were
# removed from state (not destroyed) so Vault could adopt them.
locals {
  vault_managed_users = [
    "terraform_admin",
    "timelapse_backup",
    "config_backup",
    "vault_aws_engine",
    "ecr_reader",
  ]
}

resource "aws_iam_access_key" "create_access_keys" {
  for_each = {
    for idx, u in aws_iam_user.create_users : idx => u
    if !contains(local.vault_managed_users, u.name)
  }
  user = each.value.name

  # Rotate with `terraform apply -replace=...`: the new key is created (and
  # written to Vault below) before the old one is deleted, so consumers that
  # read Vault at run time never see a gap. IAM allows two keys per user.
  lifecycle {
    create_before_destroy = true
  }
}

# Store every Terraform-made key in Vault at kv/aws/iam_access_keys/<user>.
# AWS only returns a key's secret when the key is created, so this relies on
# every key having been created (or rotated with -replace) by terraform --
# true since the 2026-12-17 full rotation after the dental-care key leak.
# Never `terraform import` an access key: its secret would be null here and
# this would overwrite the working Vault entry with an empty one.
resource "vault_generic_secret" "store_new_service_access_keys" {
  for_each = {
    for idx, key in aws_iam_access_key.create_access_keys :
    aws_iam_user.create_users[idx].name => key
  }

  path = "kv/aws/iam_access_keys/${each.key}"
  data_json = jsonencode({
    access_key = each.value.id
    secret_key = each.value.secret
  })
}
