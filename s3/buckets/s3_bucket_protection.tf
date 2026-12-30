# Protection for the data the owner cares about (2026-12-20): Vault backups,
# Terraform state, the timelapse archive, and (2026-12-28) the Immich archive. Free: bucket policies only.
#
# Versioning is already on for all three, so an overwrite or a plain delete
# can always be undone from an older version. What a stolen key could still
# do is destroy that history. This denies, to EVERY principal except the
# owner's SSO admin role (signed in with OTP):
#   - permanently deleting an object version, or the bucket;
#   - suspending versioning, or a lifecycle rule that expires everything;
#   - replication to another account (exfiltration);
#   - changing or removing this policy;
#   - SSE-C uploads, the "re-encrypt with a key only the attacker has"
#     ransomware trick. Nothing of ours uses SSE-C.
#
# Consequence for Terraform: terraform_admin is a machine key too, so after
# the first apply it can no longer change these policies, the lifecycle rule
# or versioning on these buckets. Make such a change with the SSO admin role:
#   aws sso login, then AWS_PROFILE=<sso profile> terraform apply ...
# The S3 lifecycle engine itself is not affected (config-backups keeps
# expiring old versions after 30 days, as designed).

locals {
  protected_buckets = {
    config_backups = aws_s3_bucket.s3_bucket_config_backups.id
    terraform      = aws_s3_bucket.s3_bucket_terraform.id
    timelapse      = aws_s3_bucket.s3_bucket_timelapse.id
    immich_archive = aws_s3_bucket.s3_bucket_immich_archive.id
    frigate_archive = aws_s3_bucket.s3_bucket_frigate_archive.id
  }
  # IAM Identity Center's admin permission set, as the owner (knguyen).
  owner_sso_role_pattern = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/aws-reserved/sso.amazonaws.com/*AWSReservedSSO_AdministratorAccess_*"
}

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket_policy" "protect" {
  for_each = local.protected_buckets
  bucket   = each.value
  # The policy denies terraform_admin the very settings below, so it must be
  # created after them. Without this, the immich_archive bucket's first apply
  # (2026-12-28) put the policy on first and its versioning and lifecycle then
  # needed the owner's SSO role.
  depends_on = [
    aws_s3_bucket_versioning.s3_bucket_immich_archive_versioning,
    aws_s3_bucket_lifecycle_configuration.s3_bucket_immich_archive_lifecycle,
    aws_s3_bucket_versioning.s3_bucket_frigate_archive_versioning,
    aws_s3_bucket_lifecycle_configuration.s3_bucket_frigate_archive_lifecycle,
  ]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "NoHistoryDestructionExceptOwner"
        Effect    = "Deny"
        Principal = "*"
        Action = [
          "s3:DeleteObjectVersion",
          "s3:DeleteBucket",
          "s3:PutBucketVersioning",
          "s3:PutLifecycleConfiguration",
          "s3:PutReplicationConfiguration",
          "s3:PutBucketPolicy",
          "s3:DeleteBucketPolicy",
          "s3:PutBucketObjectLockConfiguration",
        ]
        Resource = [
          "arn:aws:s3:::${each.value}",
          "arn:aws:s3:::${each.value}/*",
        ]
        Condition = {
          ArnNotLike = { "aws:PrincipalArn" = local.owner_sso_role_pattern }
        }
      },
      {
        Sid       = "NoCustomerKeyEncryption"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:PutObject"
        Resource  = "arn:aws:s3:::${each.value}/*"
        Condition = {
          Null = { "s3:x-amz-server-side-encryption-customer-algorithm" = "false" }
        }
      },
    ]
  })
}
