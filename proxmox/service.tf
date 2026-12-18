# service is the control plane -- terraform, ansible, and this whole repo
# clone live here. It's deliberately the only VM with no dependencies on
# anything else in this config, and dual-NIC (net0 external on vmbr0, net1
# internal static on vmbr1) so it's directly reachable from outside the
# internal VM LAN without needing another host as a relay hop -- this is
# what makes it viable as the control plane/orchestrator.
#
# net0 is left on dhcp (not statically pinned) deliberately: this VM
# already has cloud-init network management disabled
# (99-disable-network-config.cfg, from the cloud-init-reset incident), so a
# declared ip_config here is never actually applied by the guest -- it would
# just be permanent drift in terraform's view of reality. If a stable
# address is needed later, set a DHCP static reservation for this VM's MAC
# on the router/OPNsense instead of fighting cloud-init here.
resource "proxmox_virtual_environment_vm" "service" {
  name      = "service"
  node_name = var.proxmox_node
  vm_id     = 103
  # Auto-start on hypervisor boot -- service is the control plane, and a
  # host reboot with on_boot=false left the entire fleet down until this
  # was noticed and every VM started by hand (2026-08-20 incident).
  on_boot   = true
  # Never let terraform reboot this VM to apply a change: terraform itself
  # runs here, so a provider-initiated reboot mid-apply would kill the run
  # with the S3 state lock held and state possibly unwritten. A change that
  # needs a reboot stays pending until a deliberate one.
  reboot_after_update = false
  # After opnsense (1), pi-hole (2) and vault (3), before the rest (10) --
  # see vms.tf's startup comment. It runs fleet-recovery once it's up.
  startup {
    order    = 4
    up_delay = 30
  }

  agent {
    enabled = false
  }

  cpu {
    cores = 4
    # host, not the default qemu64 -- see proxmox/vms.tf's matching
    # comment for why (a live container elsewhere in the fleet was
    # crash-looping from missing CPU instruction extensions). Applied for
    # real 2026-08-23 via `qm set --cpu host` + stop/start on the
    # hypervisor directly, issued from outside this VM specifically
    # because it cannot cleanly stop-and-restart itself as part of a
    # script running on itself.
    type = "host"
  }

  memory {
    dedicated = 6144
  }

  scsi_hardware = "virtio-scsi-pci"

  # Resized 2 core/2GB/16GB -> 4 core/6GB/50GB to host the ops stack
  # directly on service instead of separate VMs: Semaphore UI, Prometheus/
  # Grafana/Alertmanager/Loki, and Zammad (no Elasticsearch -- unnecessary
  # for a low ticket volume homelab, and the single biggest resource cost).
  disk {
    datastore_id = "SSD1TB"
    file_id      = proxmox_download_file.debian_cloud_image_service.id
    interface    = "scsi0"
    size         = 50
    file_format  = "raw"
  }

  # No timelapse disk any more (2026-12). It was a 500G scsi1 disk sized for
  # a decade of local frames; S3 Deep Archive is now the archive and only the
  # last 30 days stay locally (~450 MB, on the root disk above), each older
  # day deleted only once S3 itself confirms it. The SSD1TB space went to
  # Immich. See ansible roles/applications/timelapse (install.yml and
  # migrate_to_root_disk.yml).

  network_device {
    bridge = "vmbr0"
  }

  network_device {
    bridge = "vmbr1"
  }

  operating_system {
    type = "l26"
  }

  serial_device {}

  vga {
    type = "serial0"
  }

  initialization {
    datastore_id = "SSD1TB"

    ip_config {
      ipv4 {
        address = "dhcp"
      }
    }

    ip_config {
      ipv4 {
        address = "192.168.1.50/24"
      }
    }

    dns {
      servers = ["1.1.1.1"]
    }

    user_account {
      username = "automation"
      keys     = [var.automation_ssh_public_key, var.breakglass_ssh_public_key]
    }
  }

  lifecycle {
    ignore_changes = [
      # SSH keys of existing VMs are ansible-managed (users.yml).
      initialization[0].user_account,
      network_device[0].mac_address,
      network_device[1].mac_address,
      # This VM's disk wasn't created by terraform (predates this module),
      # so imported state has no file_id -- ignoring it stops terraform
      # trying to "fix" that by destroying and recreating the disk. Only
      # affects updates to the existing disk; a genuinely fresh VM created
      # by this resource still gets file_id at creation time as normal.
      disk[0].file_id,
      # Purely cosmetic: the provider wants to write computed defaults
      # (timeout/trim/type) into state for this already-matching block.
      # Not worth it -- any apply against this resource stops the VM
      # (confirmed: even this no-op diff triggered a stop/start), which
      # wipes non-persistent DNS/hosts state and forces a re-run of
      # configure_DNS_Resolver.yml + configureHostFile.yml to recover.
      agent,
    ]
  }
}
