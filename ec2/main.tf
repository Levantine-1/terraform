# Load IAM resources from separate files
variable "environment" {}
variable "region" {}
variable "levantine_io_hosted_zone_id" {}

# Add a default key for ansible to bootstrap later
resource "aws_key_pair" "automation_key_pair" {
  key_name   = "automation"
  public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPedFFHSOxvgavdOpvzk5xgZmMW7z6fuiS0gSo37+/2T automation-2026-12"

  # AWS never returns the public key material on describe/refresh for an
  # existing key pair, so after import terraform always sees it as "unset"
  # and wants to replace the key -- which would break every host trusting
  # this key. The fingerprint match already proves it's the same key.
  lifecycle {
    ignore_changes = [public_key]
  }
}

module "aws_security_groups" {
  source = "./security_groups"
}

# 2024-04-17
# NOTE: Due to some jank in the variables.tf file, if you're running this for a new/empty env you'll need to:
# 1: Comment out the EC2 module
# 2: Run the terraform
# 3: Then uncomment the EC2 module
# 4: Run terraform again.
# This is because the hosted zone ids and security group IDs are not available until the first run.
# IDK, go easy on me ¯\_(ツ)_/¯  This is my first time using really Terraform

module "aws_ec2" {
  source = "./instances"
  environment = var.environment
  region = var.region
  levantine_io_hosted_zone_id = var.levantine_io_hosted_zone_id
}