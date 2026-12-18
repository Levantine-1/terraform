variable "environment" {}
variable "region" {}

data "vault_generic_secret" "aws_delegation_creds" {
  path = "aws-delegate/static-creds/terraform_admin"  # rotated by Vault (aws-delegate/ engine) since 2026-12-18
}

provider "aws" {
  # NOTE: The delegation account is used for DNS subdomain delegation between the root account and the subdomain account
  alias = "delegate"
  region = var.region
  access_key = try(data.vault_generic_secret.aws_delegation_creds.data["access_key"], null)
  secret_key = try(data.vault_generic_secret.aws_delegation_creds.data["secret_key"], null)
}