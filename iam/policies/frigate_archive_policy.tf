# Upload-only access to the Frigate archive bucket, for frigate-s3-archive on
# the frigate VM (ansible roles/applications/frigate). Key owned by Vault
# (aws/static-creds/frigate_archive).
#
# PutObject (with storage class DEEP_ARCHIVE) and ListBucket only. Listing
# names lets a rebuilt VM rebuild its "already uploaded" manifest instead of
# re-uploading everything. No GetObject/RestoreObject (can't read clips),
# no DeleteObject (can't destroy the copy).

resource "aws_iam_policy" "frigate_archive_policy" {
  name        = "frigate_archive_policy"
  description = "Upload-only access to the Frigate archive bucket"
  policy      = <<EOF2
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": ["s3:PutObject"],
            "Resource": "arn:aws:s3:::prod-levantine-frigate-archive/*"
        },
        {
            "Effect": "Allow",
            "Action": ["s3:ListBucket"],
            "Resource": "arn:aws:s3:::prod-levantine-frigate-archive"
        }
    ]
}
EOF2
}

variable "groups_in_frigate_archive_policy" {
  description = "List of groups to attach this policy to."
  type        = list(string)
  default     = ["frigate_archive_group"]
}

resource "aws_iam_group_policy_attachment" "frigate_archive_policy_group_attachment" {
  for_each   = { for group in var.groups_in_frigate_archive_policy : group => group }
  group      = each.value
  policy_arn = aws_iam_policy.frigate_archive_policy.arn
}
