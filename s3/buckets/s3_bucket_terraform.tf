variable "environment" {}

# I'm using environment variable from tfvars
# to create a unique bucket name as it needs to be globally unique
resource "aws_s3_bucket" "s3_bucket_terraform" {
  bucket = "${var.environment}-levantine-terraform-bucket"

  # Terraform never destroys this bucket (2026-12-31): any plan that would
  # fails. Only the owner deletes it, by hand, after removing this line on
  # purpose. On top of the bucket policy in s3_bucket_protection.tf.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "s3_bucket_terraform_versioning" {
  bucket = aws_s3_bucket.s3_bucket_terraform.id
  versioning_configuration {
    status = "Enabled"
  }
}