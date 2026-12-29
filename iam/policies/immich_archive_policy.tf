# Upload-only access to the Immich archive bucket, for immich-s3-archive on
# the immich VM (ansible roles/applications/immich). Key owned by Vault
# (aws/static-creds/immich_archive).
#
# PutObject (with storage class DEEP_ARCHIVE) and ListBucket only. Listing
# names lets a rebuilt VM rebuild its "already uploaded" manifest instead of
# re-uploading everything. No GetObject/RestoreObject (can't read photos),
# no DeleteObject (can't destroy the copy).

resource "aws_iam_policy" "immich_archive_policy" {
  name        = "immich_archive_policy"
  description = "Upload-only access to the Immich archive bucket"
  policy      = <<EOF2
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": ["s3:PutObject"],
            "Resource": "arn:aws:s3:::prod-levantine-immich-archive/*"
        },
        {
            "Effect": "Allow",
            "Action": ["s3:ListBucket"],
            "Resource": "arn:aws:s3:::prod-levantine-immich-archive"
        }
    ]
}
EOF2
}

variable "groups_in_immich_archive_policy" {
  description = "List of groups to attach this policy to."
  type        = list(string)
  default     = ["immich_archive_group"]
}

resource "aws_iam_group_policy_attachment" "immich_archive_policy_group_attachment" {
  for_each   = { for group in var.groups_in_immich_archive_policy : group => group }
  group      = each.value
  policy_arn = aws_iam_policy.immich_archive_policy.arn
}
