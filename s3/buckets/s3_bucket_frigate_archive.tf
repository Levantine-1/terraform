# Frigate's exports, off-site (2026-12-30): every clip someone deliberately
# exported from Frigate, uploaded within ~15 minutes as S3 Glacier Deep
# Archive objects (~$0.001/GB/month). Frigate runs on a 2 TB disk that is
# being used until it fails, and the cold array only copies exports once a
# night, so until now a new export existed on that disk alone for hours.
# The uploader is frigate-s3-archive on the frigate VM (ansible
# roles/applications/frigate).
#
# Same shape as the Immich archive (s3_bucket_immich_archive.tf): append-only,
# the writer (iam/policies/frigate_archive_policy.tf) can PutObject and list
# names, nothing else; protected like the other important buckets
# (s3_bucket_protection.tf). Restores use the owner's SSO admin role.
resource "aws_s3_bucket" "s3_bucket_frigate_archive" {
  bucket = "${var.environment}-levantine-frigate-archive"

  # Terraform never destroys this bucket (2026-12-31): any plan that would
  # fails. Only the owner deletes it, by hand, after removing this line on
  # purpose. On top of the bucket policy in s3_bucket_protection.tf.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "s3_bucket_frigate_archive_versioning" {
  bucket = aws_s3_bucket.s3_bucket_frigate_archive.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "s3_bucket_frigate_archive_public_access" {
  bucket                  = aws_s3_bucket.s3_bucket_frigate_archive.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "s3_bucket_frigate_archive_encryption" {
  bucket = aws_s3_bucket.s3_bucket_frigate_archive.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Only housekeeping: nothing ever expires. Uploads interrupted mid-way don't
# leave billable parts behind.
resource "aws_s3_bucket_lifecycle_configuration" "s3_bucket_frigate_archive_lifecycle" {
  depends_on = [aws_s3_bucket_versioning.s3_bucket_frigate_archive_versioning]
  bucket     = aws_s3_bucket.s3_bucket_frigate_archive.id

  rule {
    id     = "abort-incomplete-uploads"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }

  # Created before the bucket joins s3_bucket_protection.tf (whose policy
  # denies lifecycle changes to terraform_admin). AWS stores the rule without
  # the empty filter block, which is otherwise a permanent no-op diff.
  lifecycle {
    ignore_changes = [rule[0].filter]
  }
}
