terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.66"
    }
  }
}

variable "proxmox_endpoint" {
  default = "https://10.69.69.40:8006/"
}

variable "proxmox_node" {
  default = "pve"
}

# Second, separate (non-clustered) Proxmox host. It also reports node name
# "pve" (the OS default) -- the two hosts are only distinguishable by which
# API endpoint you're talking to, so this is a genuinely separate provider
# instance, not just a different node_name on the same one.
variable "proxmox_endpoint_host2" {
  default = "https://10.69.69.41:8006/"
}

variable "proxmox_node_host2" {
  default = "pve"
}

# Same automation user/key every host in this fleet already trusts
# (matches aws_key_pair.automation_key_pair in the ec2 module)
# The 1Password break-glass key, also in every fresh VM's cloud-init so a
# new VM is reachable even if `service` (and its machine key) is gone.
variable "breakglass_ssh_public_key" {
  default = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICIlGk1F9Yazz96NOvvTFovoOfzMnw0YU8gXh6AX5gks homelab-breakglass"
}

# Replaced 2026-12-18 (the old RSA key was in the leaked KV dump). Existing
# VMs ignore cloud-init key changes (lifecycle below) -- their keys are
# managed by ansible roles/os_configs/users.yml; only fresh VMs use this.
variable "automation_ssh_public_key" {
  default = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPedFFHSOxvgavdOpvzk5xgZmMW7z6fuiS0gSo37+/2T automation-2026-12"
}

# Proxmox token is stored in Vault (kv/data/proxmox/api_token), same pattern
# as the AWS credentials -- the vault_token var/provider is inherited from
# the root module.
data "vault_generic_secret" "proxmox_token" {
  path = "kv/proxmox/api_token"
}

# The provider needs direct node SSH access too: some disk operations (e.g.
# converting a downloaded image onto LVM-backed storage like SSD1TB, which
# isn't file-based) have no Proxmox API equivalent, so the provider falls
# back to SSH-ing into the node itself.
data "vault_generic_secret" "proxmox_node_ssh" {
  path = "kv/proxmox/node_ssh"
}

provider "proxmox" {
  endpoint  = var.proxmox_endpoint
  api_token = "${data.vault_generic_secret.proxmox_token.data["token_id"]}=${data.vault_generic_secret.proxmox_token.data["token_secret"]}"
  insecure  = true

  ssh {
    agent    = false
    username = data.vault_generic_secret.proxmox_node_ssh.data["username"]
    password = data.vault_generic_secret.proxmox_node_ssh.data["password"]
  }
}

# Credentials for the second host, same pattern as above (mirrors the
# aws.delegate alias pattern used in ec2/instances and route53/hosted_zones
# for the subdomain-delegation AWS account).
data "vault_generic_secret" "proxmox_token_host2" {
  path = "kv/proxmox/host2/api_token"
}

data "vault_generic_secret" "proxmox_node_ssh_host2" {
  path = "kv/proxmox/host2/node_ssh"
}

provider "proxmox" {
  alias     = "host2"
  endpoint  = var.proxmox_endpoint_host2
  api_token = "${data.vault_generic_secret.proxmox_token_host2.data["token_id"]}=${data.vault_generic_secret.proxmox_token_host2.data["token_secret"]}"
  insecure  = true

  ssh {
    agent    = false
    username = data.vault_generic_secret.proxmox_node_ssh_host2.data["username"]
    password = data.vault_generic_secret.proxmox_node_ssh_host2.data["password"]
  }
}
