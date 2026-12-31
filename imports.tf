# Adopt, never recreate (2026-12-31). If Terraform's state were ever lost or
# rebuilt from scratch, these make `terraform plan` import the existing
# buckets -- the family's photos, footage exports, backups, the timelapse
# archive and the state bucket itself -- instead of trying to create new
# ones. With state intact they are no-ops. The buckets also carry
# prevent_destroy (s3/buckets/*.tf) and the owner-only deletion policy
# (s3/buckets/s3_bucket_protection.tf).
import {
  to = module.s3_resources.module.s3_buckets.aws_s3_bucket.s3_bucket_immich_archive
  id = "prod-levantine-immich-archive"
}
import {
  to = module.s3_resources.module.s3_buckets.aws_s3_bucket.s3_bucket_frigate_archive
  id = "prod-levantine-frigate-archive"
}
import {
  to = module.s3_resources.module.s3_buckets.aws_s3_bucket.s3_bucket_config_backups
  id = "prod-levantine-config-backups"
}
import {
  to = module.s3_resources.module.s3_buckets.aws_s3_bucket.s3_bucket_timelapse
  id = "prod-levantine-timelapse-archive"
}
import {
  to = module.s3_resources.module.s3_buckets.aws_s3_bucket.s3_bucket_terraform
  id = "prod-levantine-terraform-bucket"
}
