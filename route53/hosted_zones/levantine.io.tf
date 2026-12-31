variable "levantine_io_hosted_zone_id" {}

# Create new hosted zone for TLD delegation
resource "aws_route53_zone" "levantine_io" {
  name = "${var.environment}.levantine.io"
}

# This configures the subdomain delegation on the account that owns the TLD
resource "aws_route53_record" "configure_subdomain_delegation_levantine_io" {
  provider = aws.delegate
  allow_overwrite = true
  name            = "${var.environment}.levantine.io"
  ttl             = 300
  type            = "NS"
  zone_id         = var.levantine_io_hosted_zone_id

  records = [
    aws_route53_zone.levantine_io.name_servers[0],
    aws_route53_zone.levantine_io.name_servers[1],
    aws_route53_zone.levantine_io.name_servers[2],
    aws_route53_zone.levantine_io.name_servers[3],
  ]
}

#################### ALL RECORDS BELOW SHOULD BE IN THE ACCOUNT THAT HOSTS THIS ENVIRONMENT ####################

## This record is now defined in the file that creates the instance
# resource "aws_route53_record" "configure_bastion_r53_record" {
#   zone_id = aws_route53_zone.levantine_io.zone_id
#   name    = "prod.levantine.io"
#   type    = "A"
#   ttl     = 300
#   records = ["54.187.93.242"]
# }

resource "aws_route53_record" "vmwarebastion_vpn_levantine_io" {
  zone_id = aws_route53_zone.levantine_io.zone_id
  name = "vmwarebastion.vpn.${var.environment}.levantine.io"
  type = "A"
  ttl = 300
  records = ["10.0.0.3"]
}

# This record is for the legacy "theia" project. Theia will not be receiving the CICD treatment so for now this is manually in here
resource "aws_route53_record" "configure_theia_r53_levantine_record" {
  provider = aws.delegate
  zone_id = var.levantine_io_hosted_zone_id
  name    = "theia.levantine.io"
  type    = "A"
  ttl     = 300
  records = ["54.70.96.91"]
}

# Immich (ansible roles/applications/immich), being evaluated (2026-12).
# immich: public, through the bastion like every other site. At home the
# router's DNS answers this same name with service (ansible
# group_vars/Router, router_local_names), as it does for livecam.
# immich-lan (the older home-only name): service's home-LAN address, like livecam-lan -- service
# terminates TLS and proxies to the immich VM, so viewing and uploading at
# home never crosses the bastion (no AWS egress). Renamed from pics /
# pics-lan on 2026-12-29 (still in evaluation, so no aliases kept).
# Both also need an OPNsense Unbound host override for clients on the
# internal network -- see the service_levantine_io comment below.
resource "aws_route53_record" "immich_levantine_io" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "immich.levantine.io"
  type     = "A"
  ttl      = 300
  records  = ["54.70.96.91"]
}

resource "aws_route53_record" "immich_lan_levantine_io" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "immich-lan.levantine.io"
  type     = "A"
  ttl      = 300
  # Must match the immich-lan vhost in ansible's roles/applications/immich.
  records  = ["10.69.69.50"]
}

# Home Assistant (ansible roles/applications/homeassistant): same pair as immich.
# ha: public, through the bastion, with a login. ha-lan: service's home-LAN
# address -- no login from the home network (HA's trusted_networks), and the
# real client IP survives the hops because HA trusts only the proxies.
# Both also need an OPNsense Unbound host override for internal clients.
resource "aws_route53_record" "ha_levantine_io" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "ha.levantine.io"
  type     = "A"
  ttl      = 300
  records  = ["54.70.96.91"]
}

resource "aws_route53_record" "ha_lan_levantine_io" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "ha-lan.levantine.io"
  type     = "A"
  ttl      = 300
  # Must match ha_lan_listen_address in ansible's roles/applications/homeassistant/lan_proxy.yml.
  records  = ["10.69.69.50"]
}

# LAN clipboard (ansible roles/applications/clipboard): home network only, no
# login. LAN name only, deliberately no public twin: service relays to the
# container on dockerhost1 and allows only 10.69.69.0/24, and the bastion
# refuses the name (lan_only_hosts in ansible group_vars/Nginx). Also needs an
# OPNsense Unbound host override for internal clients.
resource "aws_route53_record" "clipboard_levantine_io" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "clipboard.levantine.io"
  type     = "A"
  ttl      = 300
  records  = ["10.69.69.50"]
}

# LAN file browser (ansible roles/applications/filebrowser) over the cold
# array: home network only, same pattern as clipboard above (service relays,
# bastion refuses the name via lan_only_hosts). Needs an OPNsense override too.
resource "aws_route53_record" "files_levantine_io" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "files.levantine.io"
  type     = "A"
  ttl      = 300
  records  = ["10.69.69.50"]
}

# service's ops dashboard, reachable at its LAN IP -- same pattern as
# create_splunk_vpn_record (ec2/instances/bastion.tf): a public DNS name
# resolving to a 192.168.1.x address, never intended to be reachable from
# outside the house. Gives it a real hostname for a proper TLS cert
# (roles/os_configs/deploySSLCerts.yml's *.levantine.io wildcard already
# covers it) instead of a bare-IP plain-HTTP page.
#
# This record alone is not enough to resolve from inside the house. OPNsense's
# Unbound already has two host overrides under bare levantine.io (livecam,
# livecam-lan -- see roles/applications/opnsense/backups/config.xml), which
# makes levantine.io a local zone there. Confirmed live (2026-08-23):
# local_zone_type is "transparent", which per Unbound's own semantics should
# fall through to real recursion for any name not explicitly listed -- but
# empirically service.levantine.io returned NOERROR/NODATA from OPNsense's
# resolver even though the real Route53 record resolved correctly and
# immediately via a public resolver (8.8.8.8), and waiting out a plausible
# negative-cache TTL didn't fix it either. The reliable fix -- proven by
# livecam-lan already working the same way -- is an explicit Unbound host
# override for the new name too
# (roles/applications/opnsense/files/add_dns_host_override.py <name> <ip>
# --domain levantine.io), not just the Route53 record. Any future bare
# *.levantine.io record needs that same second step, or it resolves fine
# from outside the house and nowhere inside it.
resource "aws_route53_record" "service_levantine_io" {
  provider = aws.delegate
  count    = var.environment == "prod" ? 1 : 0
  zone_id  = var.levantine_io_hosted_zone_id
  name     = "service.levantine.io"
  type     = "A"
  ttl      = 300
  # Home-LAN address (net0/eth0, 10.69.69.0/24), not the internal VLAN
  # address (192.168.1.50) -- reachable directly from devices on the home LAN
  # without a hop through OPNsense. eth0 is DHCP from the home OpenWrt router
  # (10.69.69.1 -- not OPNsense; this subnet is OPNsense's WAN side), pinned
  # by a static lease for eth0's MAC bc:24:11:52:91:25 -> .50, outside the
  # router's 100-149 pool. Was a floating lease until 2026-11-09, when a power
  # outage moved it .133 -> .134 and silently broke every LAN entrance here.
  # Must match livecam/terraform/route53_records.tf (livecam-lan) and
  # livecam_lan_listen_address in ansible's roles/applications/livecam/lan_proxy.yml.
  #
  # Since 2026-12-31 the PUBLIC answer is the AWS bastion, like immich: the
  # home page works from anywhere (ansible group_vars/Nginx edge_routes,
  # behind its Authentik gate; Vault's /v1/ is not published). At home the
  # router still answers 10.69.69.50 (group_vars/Router router_local_names),
  # in the lab OPNsense's override does, and the Proxmox hosts ask the router
  # first. Everything above about the .50 lease still applies to those.
  records = ["54.70.96.91"]
}

# Proxmox hypervisors by name (Vault plan, phase 4): public A records with
# home-LAN addresses, like service.levantine.io above. Proxmox resolves via
# 1.1.1.1 and the desktop via the home router, so neither sees OPNsense's
# Unbound overrides for these names (which already exist, same IPs). The
# names let the web UIs (https://<name>:8006) carry certificates from
# Vault's internal CA, which Proxmox renews itself over ACME
# (ansible roles/applications/hashicorp_vault/proxmox_acme.yml).
resource "aws_route53_record" "proxmox_hosts" {
  for_each = var.environment == "prod" ? {
    "3800xt.internal.levantine.io" = "10.69.69.40"
    "fx8200.internal.levantine.io" = "10.69.69.41"
  } : {}
  provider = aws.delegate
  zone_id  = var.levantine_io_hosted_zone_id
  name     = each.key
  type     = "A"
  ttl      = 300
  records  = [each.value]
}
