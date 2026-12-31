# Immich's off-site copy (2026-12-28): every original photo/video, plus the
# latest Immich database dump, uploaded within ~15 minutes of arriving, as
# S3 Glacier Deep Archive objects (~$0.001/GB/month). The uploader on the
# immich VM (ansible roles/applications/immich, immich-s3-archive) reads
# only Immich's flash pool, never the cold array.
#
# Append-only by design: deleting a photo in Immich does not delete it here.
# The writer (iam/policies/immich_archive_policy.tf) can PutObject and list
# names, nothing else -- no GetObject/RestoreObject, so a stolen key can't
# read the photos, and no delete. Protected like the other important buckets
# (s3_bucket_protection.tf). Restores use the owner's SSO admin role:
# RestoreObject (Bulk, ~48h, ~$0.0025/GB) then download (~$0.09/GB egress).
resource "aws_s3_bucket" "s3_bucket_immich_archive" {
  bucket = "${var.environment}-levantine-immich-archive"
  # Never set this to true: it lets a destroy empty the bucket first.
  force_destroy = false

  # Terraform never destroys this bucket (2026-12-31): any plan that would
  # fails. Only the owner deletes it, by hand, after removing this line on
  # purpose. On top of the bucket policy in s3_bucket_protection.tf.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "s3_bucket_immich_archive_versioning" {
  bucket = aws_s3_bucket.s3_bucket_immich_archive.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "s3_bucket_immich_archive_public_access" {
  bucket                  = aws_s3_bucket.s3_bucket_immich_archive.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "s3_bucket_immich_archive_encryption" {
  bucket = aws_s3_bucket.s3_bucket_immich_archive.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Only housekeeping: nothing ever expires. Uploads interrupted mid-way don't
# leave billable parts behind.
resource "aws_s3_bucket_lifecycle_configuration" "s3_bucket_immich_archive_lifecycle" {
  depends_on = [aws_s3_bucket_versioning.s3_bucket_immich_archive_versioning]
  bucket     = aws_s3_bucket.s3_bucket_immich_archive.id

  rule {
    id     = "abort-incomplete-uploads"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }

  # Set once by the owner (SSO, CloudShell) and imported: the bucket policy
  # denies lifecycle changes to terraform_admin. AWS stores the rule without
  # the empty filter block, which is otherwise a permanent no-op diff.
  lifecycle {
    ignore_changes = [rule[0].filter]
  }
}
