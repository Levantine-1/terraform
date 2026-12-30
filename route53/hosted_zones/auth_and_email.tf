# The home lab's sign-in service (Authentik, ansible roles/applications/
# authentik), 2026-12-29. One login for every app; see ansible docs/sso.md.
#
# auth.levantine.io: public, through the bastion like every other site (the
# family signs in from anywhere). At home the router's DNS answers the same
# name with service (ansible group_vars/Router, router_local_names), so a
# sign-in at home never crosses AWS. Also needs an OPNsense host override for
# the lab network (add_dns_host_override.py auth 192.168.1.50 --domain
# levantine.io).
resource "aws_route53_record" "auth_levantine_io" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "auth.levantine.io"
  type     = "A"
  ttl      = 300
  records  = ["54.70.96.91"]
}

# --- Outgoing email: Amazon SES, sending as no-reply@levantine.io ----------
# Invitations, passkey/password recovery and "new user waiting for approval".
# The identity lives in this (main) account, next to the ses_smtp IAM user;
# its DNS records live in the zone account.
#
# levantine.io's own mail stays with Google Workspace; its apex SPF, DKIM and
# DMARC are in google_workspace_email.tf (since 2026-12-30, when Authentik
# moved to Workspace's SMTP relay and SES went unused). Mail passes DMARC alignment through SES's DKIM signature on
# levantine.io, and SPF is checked against the custom MAIL FROM subdomain
# mail.levantine.io, so no apex SPF record is needed.
resource "aws_sesv2_email_identity" "levantine_io" {
  count          = var.environment == "prod" ? 1 : 0
  email_identity = "levantine.io"

  dkim_signing_attributes {
    next_signing_key_length = "RSA_2048_BIT"
  }
}

resource "aws_route53_record" "ses_dkim" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 3 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "${aws_sesv2_email_identity.levantine_io[0].dkim_signing_attributes[0].tokens[count.index]}._domainkey.levantine.io"
  type     = "CNAME"
  ttl      = 1800
  records  = ["${aws_sesv2_email_identity.levantine_io[0].dkim_signing_attributes[0].tokens[count.index]}.dkim.amazonses.com"]
}

resource "aws_sesv2_email_identity_mail_from_attributes" "levantine_io" {
  count                  = var.environment == "prod" ? 1 : 0
  email_identity         = aws_sesv2_email_identity.levantine_io[0].email_identity
  mail_from_domain       = "mail.levantine.io"
  behavior_on_mx_failure = "USE_DEFAULT_VALUE"
}

resource "aws_route53_record" "ses_mail_from_mx" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "mail.levantine.io"
  type     = "MX"
  ttl      = 1800
  records  = ["10 feedback-smtp.${var.region}.amazonses.com"]
}

resource "aws_route53_record" "ses_mail_from_spf" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "mail.levantine.io"
  type     = "TXT"
  ttl      = 1800
  records  = ["v=spf1 include:amazonses.com ~all"]
}
