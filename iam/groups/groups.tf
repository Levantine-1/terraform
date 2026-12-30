# Define IAM groups
variable "groups" {
  default = [
    "terraform_admin_group",
    "terraform_thisper_group",
    "terraform_theia_group",
    "terraform_portfolio_group",
    "terraform_datagateway_group",
    "terraform_processmining_group",
    "terraform_pet-care_group",
    "terraform_dental-care_group",
    "terraform_education-platform_group",
    "terraform_real-estate_group",
    "terraform_booking-movie-ticket_group",
    "terraform_livecam_group",
    "timelapse_backup_group",
    "config_backup_group",
    "vault_aws_engine_group",
    "ecr_reader_group",
    "security_reader_group",
    "incident_containment_group",
    "immich_archive_group",
    "ses_smtp_group",
    # Appended last: groups are keyed by position.
    "frigate_archive_group"
  ]
}

resource "aws_iam_group" "groups" {
  for_each = { for idx, group in var.groups : idx => group }
  name     = each.value
}
