# Private home for secret-bearing backups made on `service`: the Vault
# snapshot and the OPNsense config. Until 2026-12-17 both were committed to
# the public ansible repo (the Vault dump only behind an 8-character
# ansible-vault password, the OPNsense config in plain text).
#
# Each backup overwrites one fixed key; versioning keeps every earlier copy
# and the lifecycle rule expires them after 30 days. The writer
# (iam/policies/config_backup_policy.tf) can only PutObject, so a compromised
# `service` can neither read nor wipe the history.
resource "aws_s3_bucket" "s3_bucket_config_backups" {
  bucket = "${var.environment}-levantine-config-backups"

  # Terraform never destroys this bucket (2026-12-31): any plan that would
  # fails. Only the owner deletes it, by hand, after removing this line on
  # purpose. On top of the bucket policy in s3_bucket_protection.tf.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "s3_bucket_config_backups_versioning" {
  bucket = aws_s3_bucket.s3_bucket_config_backups.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "s3_bucket_config_backups_public_access" {
  bucket                  = aws_s3_bucket.s3_bucket_config_backups.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "s3_bucket_config_backups_encryption" {
  bucket = aws_s3_bucket.s3_bucket_config_backups.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "s3_bucket_config_backups_lifecycle" {
  depends_on = [aws_s3_bucket_versioning.s3_bucket_config_backups_versioning]
  bucket     = aws_s3_bucket.s3_bucket_config_backups.id

  rule {
    id     = "keep-30-days-of-history"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 30
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}
