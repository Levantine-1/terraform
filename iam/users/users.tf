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
             "config_backup"
    ]
}

# Create IAM Users and Access Keys
resource "aws_iam_user" "create_users" {
  for_each = { for idx, user in var.users : idx => user }
  name     = each.value
}

resource "aws_iam_access_key" "create_access_keys" {
  for_each = aws_iam_user.create_users
  user     = each.value.name

  # Rotate with `terraform apply -replace=...`: the new key is created (and
  # written to Vault below) before the old one is deleted, so consumers that
  # read Vault at run time never see a gap. IAM allows two keys per user.
  lifecycle {
    create_before_destroy = true
  }
}

# Store every user's access key in Vault at kv/aws/iam_access_keys/<user>.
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
