# levantine.io's own mail: Google Workspace (2026-12-30). Until now the apex
# had MX records only -- no SPF, no DKIM, no DMARC -- so mail from
# @levantine.io (people's Workspace mail, and from now on Authentik's, sent
# through Workspace's SMTP relay; ansible roles/applications/authentik)
# was easy to mark as spam or refuse.
#
#   SPF    the apex: Google's servers may send for levantine.io. Nothing
#          else sends as @levantine.io (checked: Authentik was the only
#          sender, via SES, whose own SPF lives on mail.levantine.io).
#   DKIM   google._domainkey: the public key from Admin console > Apps >
#          Google Workspace > Gmail > Authenticate email. Set
#          google_workspace_dkim to its TXT value, apply, then press "Start
#          authentication" there.
#   DMARC  monitor only (p=none): receivers check SPF/DKIM but are never
#          asked to reject. Tighten to quarantine once DKIM is confirmed.

variable "google_workspace_dkim" {
  description = "The google._domainkey TXT value from the Workspace admin console (empty: not published yet)"
  type        = string
  default     = ""
}

resource "aws_route53_record" "levantine_io_spf" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "levantine.io"
  type     = "TXT"
  ttl      = 3600
  records  = ["v=spf1 include:_spf.google.com ~all"]
}

resource "aws_route53_record" "levantine_io_dmarc" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "_dmarc.levantine.io"
  type     = "TXT"
  ttl      = 3600
  records  = ["v=DMARC1; p=none"]
}

# Route53 caps one TXT string at 255 characters; a 2048-bit key is longer,
# so it is split into quoted chunks ("" joins them back in the record).
resource "aws_route53_record" "levantine_io_google_dkim" {
  provider = aws.delegate
  count    = var.environment == "prod" && var.google_workspace_dkim != "" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "google._domainkey.levantine.io"
  type     = "TXT"
  ttl      = 3600
  records  = [join("\"\"", regexall(".{1,255}", replace(var.google_workspace_dkim, "\"", "")))]
}
