variable "user_group_associations" {
  description = "Map of user names to a list of group names."
  type        = map(list(string))
  default     = {
    # <USER> = ["<GROUP1>", "<GROUP2>", "<GROUPX", ...]
    terraform_admin                 = ["terraform_admin_group"],
    terraform_thisper               = ["terraform_thisper_group"],
    terraform_theia                 = ["terraform_theia_group"],
    terraform_portfolio             = ["terraform_portfolio_group"],
    terraform_datagateway           = ["terraform_datagateway_group"],
    terraform_processmining         = ["terraform_processmining_group"],
    "terraform_pet-care"             = ["terraform_pet-care_group"],
    "terraform_dental-care"          = ["terraform_dental-care_group"],
    "terraform_education-platform"   = ["terraform_education-platform_group"],
    "terraform_real-estate"          = ["terraform_real-estate_group"],
    "terraform_booking-movie-ticket" = ["terraform_booking-movie-ticket_group"],
    "terraform_livecam"              = ["terraform_livecam_group"],
    "timelapse_backup"               = ["timelapse_backup_group"],
    "config_backup"                  = ["config_backup_group"],
    "vault_aws_engine"               = ["vault_aws_engine_group"],
    "ecr_reader"                     = ["ecr_reader_group"],
    "security_reader"                = ["security_reader_group"],
    "incident_containment"           = ["incident_containment_group"],
    "immich_archive"                 = ["immich_archive_group"],
    "frigate_archive"                = ["frigate_archive_group"],
    "ses_smtp"                       = ["ses_smtp_group"],
    # Add more user-group associations as needed
  }
}

resource "aws_iam_user_group_membership" "user_group_membership" {
  for_each = var.user_group_associations

  user  = each.key
  groups = each.value
}