# VMs that stay on the original host (10.69.69.40). Single NIC on the
# internal LAN (vmbr1), same cloud-init pattern (automation user/key, static
# IP, virtio-scsi disk on SSD1TB). service (vm_id 103) is defined separately
# in service.tf since it's dual-NIC and has no dependencies.
locals {
  vms = {
    vmwarebastion  = { vm_id = 107, cores = 1, memory = 1024, disk_size = 8, ip_address = "192.168.1.10/24" }
    # Bumped from cores=2/memory=2048/disk_size=16: it hosts 9 concurrent
    # self-hosted GitHub Actions runners (one per app repo) plus their
    # Docker builds. The original sizing ran the disk out of space (each
    # runner install carries its own ~600MB externals/ copy, plus
    # per-repo terraform provider downloads and checkouts) and, combined
    # with only 2 cores, produced enough I/O/CPU contention that runners
    # flapped offline. cores/memory were first bumped to 8/16384 as an
    # emergency fix, then measured against real peak usage via Prometheus
    # (node_exporter) during the busiest observed concurrent-build window
    # -- CPU peaked at ~69.5% of 8 cores (~5.5 cores' worth), memory
    # peaked at only ~2GB -- and right-sized down to 6/4096 accordingly.
    # disk_size stays at 32: that one was a genuine, measured shortfall,
    # not a guess.
    #
    # memory 4096 -> 6144 (2026-08-22), again measured rather than guessed.
    # The 4096 figure was right when it was set -- peak was ~2GB then --
    # but a 10th runner (livecam) plus accumulated per-runner terraform
    # provider caches moved the floor. Prometheus over the following 7
    # days: peak used 3832MB of 3914 (97.9%) and minimum available memory
    # of 74MB, against an avg of only ~1GB, i.e. fine at rest and
    # exhausted under concurrent CI. That exhaustion is what produced
    # "timeout while waiting for plugin to start" / "Failed to load plugin
    # schemas" across several repos at once -- terraform couldn't fork its
    # provider plugins. The floor is now ~2.6GB before any job runs (10
    # idle runners alone hold ~1058MB resident, containers ~1077MB, of
    # which booking-movie-ticket is 785MB), leaving too little for more
    # than one concurrent terraform run. 6144 leaves ~3.5GB of headroom.
    # CPU and disk were checked at the same time and left alone: CPU
    # averages 1.2% of 6 cores (peaks are brief), and root sits at 66.7%
    # with a flat trend.
    #
    # data_disks (2026-12): a 4G disk for Home Assistant's persistent data
    # (config, SQLite history -- purged at 30 days -- and logs), mounted at
    # /opt/homeassistant by ansible roles/applications/homeassistant. Its own
    # disk so HA's data survives a rebuild of this host's root disk.
    #
    # Second data disk (2026-12): 5G for the LAN clipboard (scsi2, mounted at
    # /opt/clipboard by ansible roles/applications/clipboard). A disk of its
    # own is the hard 5 GB ceiling: the clipboard can never fill the root disk
    # the CI runners and other containers share.
    dockerhost1    = {
      vm_id = 105, cores = 6, memory = 6144, disk_size = 32, ip_address = "192.168.1.31/24",
      data_disks = [
        { datastore = "SSD1TB", size = 4 },
        { datastore = "SSD1TB", size = 5 },
      ]
    }
    # Automated incident triage (roles/applications/incident-agent): runs a
    # local LLM via Ollama plus the rule-based triage/escalation daemons that
    # respond to Alertmanager-generated Zammad tickets.
    #
    # Placed on this host rather than on `service` deliberately, even though
    # `service` is where the whole ops stack (Prometheus/Alertmanager/Loki/
    # Zammad) already lives: CPU inference is a sustained multi-core burn, and
    # `service` was right-sized against measured usage with headroom that a
    # resident model would eat. Measured before choosing (2026-08-23): this
    # host had 42GB of 62GB available at load 0.14 across 16 cores, while the
    # other hypervisor (fx8200) had only 7.4GB free at load 1.2 -- not a
    # candidate.
    #
    # 6144 rather than the ~4GB the model itself needs: the 3.8B model is
    # ~2.3GB resident, and the rest is headroom for Ollama's runtime, the
    # daemons, and diagnostic collection. Sizing is a starting estimate, not a
    # measurement -- unlike every other entry here it has no production
    # history behind it yet, so re-check it against real usage once this has
    # handled actual incidents.
    incident-agent = { vm_id = 106, cores = 4, memory = 6144, disk_size = 20, ip_address = "192.168.1.51/24" }
    # vault was hand-built (predates this module, never imported) --
    # brought under terraform now as part of closing that gap. Ansible's
    # hashicorp_vault/configure_hvault_server.yml already installs Vault
    # fully from scratch, so this is just the VM shell; init/unseal stays
    # a deliberately manual, human-driven step.
    vault          = { vm_id = 104, cores = 1, memory = 1024, disk_size = 8, ip_address = "192.168.1.41/24", startup_order = 3, startup_up_delay = 15 }
    # Immich photo library (ansible roles/applications/immich), being
    # evaluated (2026-12). 6GB is Immich's documented minimum, chosen
    # deliberately: this host's RAM is earmarked for other things, and a
    # slow first import is fine since it runs 24/7 -- the role keeps the
    # background-job concurrency low so browsing stays responsive.
    #
    # The two data disks are the photo pool, merged in the guest with
    # mergerfs (no redundancy, by choice -- a dead disk loses only its own
    # files): the whole otherwise-unused OCZ SSD (SSD240GB) plus 300G of
    # SSD1TB, 512G total. The user capped it there to leave SSD for future
    # VMs; it grows by adding a branch.
    #
    # Third data disk (2026-12-29): Immich's WARM tier, the whole WD Black
    # 1 TB HDD in the 3800XT (Proxmox LVM storage WD1TB). Tiers: flash (the
    # two above) -> this disk -> the cold array (NFS). immich-tier-mover in
    # ansible roles/applications/immich moves the oldest originals down a
    # tier when one passes 80% full.
    immich         = {
      vm_id = 116, cores = 4, memory = 6144, disk_size = 40, ip_address = "192.168.1.33/24",
      data_disks = [
        { datastore = "SSD240GB", size = 212 },
        { datastore = "SSD1TB", size = 300 },
        { datastore = "WD1TB", size = 925 },
      ]
    }
  }
}

# VMs migrated to the second host (10.69.69.41) via manual vzdump
# backup/restore, now brought back under terraform. Same vm_id/ip_address as
# before the migration -- only physical placement (node/provider/datastore)
# changed.
locals {
  vms_fx8200 = {
    pxdbc1    = { vm_id = 108, cores = 2, memory = 2048, disk_size = 16, ip_address = "192.168.1.61/24", startup_order = 1, startup_up_delay = 5 }
    pxdbc2    = { vm_id = 109, cores = 2, memory = 2048, disk_size = 16, ip_address = "192.168.1.62/24", startup_order = 1, startup_up_delay = 5 }
    pxdbc3    = { vm_id = 110, cores = 2, memory = 2048, disk_size = 16, ip_address = "192.168.1.63/24", startup_order = 1, startup_up_delay = 5 }
    proxysql  = { vm_id = 111, cores = 1, memory = 1024, disk_size = 8, ip_address = "192.168.1.71/24", startup_order = 2, startup_up_delay = 5 }
    # Bumped from cores=2: measured (not guessed) during the soft-DR test
    # rebuild -- `uptime` showed load average 5.65 on 2 cores (283%
    # overload) while DataGateway's 4 replicas started simultaneously
    # alongside the control plane's own etcd/apiserver/controller-manager/
    # scheduler, causing DNS/network syscalls to fail under scheduling
    # pressure (UnknownHostException crash-looping every replica). Same
    # class of issue as dockerhost1 earlier this session. Left at a modest
    # bump, not a big guess -- replica count (currently 4, in
    # dataGatewayK8Configs.yml) may also be worth reducing for what's
    # described as a low-traffic demo app; flagged, not changed here.
    kube-c-00 = { vm_id = 112, cores = 4, memory = 4096, disk_size = 20, ip_address = "192.168.1.80/24", startup_order = 3 }
    # kube-w-00/kube-w-01 scaled down (2026-08-17): this cluster only exists
    # as a portfolio tech demo (hosts DataGateway, a single low-traffic
    # Spring middleman service) -- it was idling at 3 full nodes with zero
    # workload deployed. kube-c-00 alone now runs the demo single-node (see
    # the control-plane untaint task in configure_control_plane.yml).
    # To restore the full 3-node demo state: uncomment these two lines,
    # uncomment the matching entries in ansible's production.ini
    # [DataGatewayK8Cluster] group, `terraform apply`, then re-run
    # roles/os_configs/kubernetes_clusters_baseline (or app.yml) to join
    # them.
    # kube-w-00 = { vm_id = 113, cores = 2, memory = 4096, disk_size = 20, ip_address = "192.168.1.90/24" }
    # kube-w-01 = { vm_id = 114, cores = 2, memory = 4096, disk_size = 20, ip_address = "192.168.1.91/24" }
    # theia was an ESXi-imported disk with no install automation; now a
    # fresh cloud-init VM provisioned by roles/applications/theia/install.yml.
    # Bumped to 16G from its original 10G since it's a fresh build anyway
    # (MariaDB + RabbitMQ + app need more headroom than the original had).
    theia = { vm_id = 200, cores = 1, memory = 2048, disk_size = 16, ip_address = "192.168.1.30/24" }
    # One docker host per hypervisor (2026-12): every site except livecam
    # runs here; livecam stays on dockerhost1 (3800XT) next to Frigate. Which
    # container lives where is `docker_host` in the ansible repo's
    # group_vars/DockerHosts. Sized from measurement: the eight containers
    # that moved used ~1.1GB together on dockerhost1 (booking-movie-ticket
    # alone ~785MB), and this host had >=8.9GB available over the prior 7
    # days -- 4GB leaves room for growth without crowding the Percona nodes.
    # Disk matches dockerhost1's; there are no CI runners here to fill it.
    # 6GB since 2026-12-29: Authentik (the home lab's sign-in service, ~1.3GB
    # with its Postgres) runs here too.
    dockerhost2 = { vm_id = 115, cores = 4, memory = 6144, disk_size = 32, ip_address = "192.168.1.32/24" }
  }
}

resource "proxmox_virtual_environment_vm" "vms" {
  for_each = { for k, v in local.vms : k => v if !contains(local.protected_vms, k) }

  name      = each.key
  node_name = var.proxmox_node
  vm_id     = each.value.vm_id
  # Auto-start on hypervisor boot -- see service.tf's on_boot comment for
  # why (2026-08-20 fleet-wide outage from a host reboot). A `retired` VM is
  # kept but stopped, and stays off after a reboot (set `retired = true` in
  # its map entry; delete the entry to destroy it).
  on_boot   = !lookup(each.value, "retired", false)
  started   = !lookup(each.value, "retired", false)
  # Boot order within this host (2026-11-11): dependencies first, so
  # VMs stop racing OPNsense/DNS/Vault (3800XT) and Galera (FX8200)
  # after an outage. Per-VM startup_order/startup_up_delay in the maps
  # above; everything else is 10. Cross-host ordering is handled by
  # fleet-recovery on service (roles/applications/fleet_recovery).
  startup {
    order    = lookup(each.value, "startup_order", 10)
    up_delay = lookup(each.value, "startup_up_delay", 0)
  }

  agent {
    enabled = false
  }

  cpu {
    cores = each.value.cores
    # host, not the default qemu64: qemu64 hides modern instruction
    # extensions (SSE4.x, AVX, AVX2) from the guest even though the
    # physical host supports them. Broke a live container (processmining
    # crash-looping: "NumPy was built with baseline optimizations
    # (X86_V2) but your machine doesn't support (X86_V2)"). Safe here
    # since each Proxmox host runs standalone, not clustered -- no live
    # migration to a different CPU model to worry about.
    #
    # Applied and confirmed on dockerhost1, and since 2026-08-23 on
    # opnsense and service too (via `qm set --cpu host` + a
    # scheduled stop/start on the hypervisor directly for each, not
    # `terraform apply` -- opnsense specifically has other, riskier drift
    # that a whole-resource apply would have picked up along with it; see
    # opnsense.tf).
    #
    # Still NOT applied to `vault`: `terraform plan` shows it as drift
    # (real: qemu64, declared: host) because reconciling it means stopping
    # the secrets store, and unlike the others, Vault does not auto-unseal
    # (Shamir, confirmed via /v1/sys/seal-status) -- it will come back up
    # sealed and stay that way until someone runs `vault operator unseal`
    # three times with the key shares. That is a "get the unseal keys out"
    # action, not a "wait for it to boot" one, so it is deliberately left
    # for a moment when that is convenient rather than done in passing.
    type = "host"
  }

  memory {
    dedicated = each.value.memory
  }

  scsi_hardware = "virtio-scsi-pci"

  disk {
    datastore_id = "SSD1TB"
    file_id      = proxmox_download_file.debian_cloud_image.id
    interface    = "scsi0"
    size         = each.value.disk_size
    file_format  = "raw"
  }

  # Optional extra data disks (scsi1, scsi2, ...) from a VM's `data_disks`
  # list -- e.g. immich's photo-pool branches. VMs without the key get none.
  # backup = false: these hold bulk data with their own backup (not vzdump).
  dynamic "disk" {
    for_each = lookup(each.value, "data_disks", [])
    content {
      datastore_id = disk.value.datastore
      interface    = "scsi${disk.key + 1}"
      size         = disk.value.size
      file_format  = "raw"
      backup       = false
    }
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
        address = each.value.ip_address
        gateway = "192.168.1.1"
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
      # These VMs' disks predate this module (weren't created by terraform),
      # so imported state has no file_id -- ignoring it stops terraform
      # trying to "fix" that by destroying and recreating the disk. Only
      # affects updates to the existing disk; a genuinely fresh VM created
      # by this resource still gets file_id at creation time as normal.
      disk[0].file_id,
    ]
  }
}

# VMs that hold data Terraform must never destroy (2026-12-31): immich (the
# family's photos, on its data disks; off-site copy in S3), dockerhost1 (Home
# Assistant's and the clipboard's disks) and vault (the secrets store). They
# are the same map entries as above, only created by `vms_protected`, which
# carries prevent_destroy (lifecycle can't be per-instance, hence two
# resources with one body). rebuild_fleet.sh never targets them either.
locals {
  protected_vms = ["immich", "dockerhost1", "vault"]
}

moved {
  from = proxmox_virtual_environment_vm.vms["immich"]
  to   = proxmox_virtual_environment_vm.vms_protected["immich"]
}
moved {
  from = proxmox_virtual_environment_vm.vms["dockerhost1"]
  to   = proxmox_virtual_environment_vm.vms_protected["dockerhost1"]
}
moved {
  from = proxmox_virtual_environment_vm.vms["vault"]
  to   = proxmox_virtual_environment_vm.vms_protected["vault"]
}

resource "proxmox_virtual_environment_vm" "vms_protected" {
  for_each = { for k, v in local.vms : k => v if contains(local.protected_vms, k) }

  name      = each.key
  node_name = var.proxmox_node
  vm_id     = each.value.vm_id
  # Auto-start on hypervisor boot -- see service.tf's on_boot comment for
  # why (2026-08-20 fleet-wide outage from a host reboot). A `retired` VM is
  # kept but stopped, and stays off after a reboot (set `retired = true` in
  # its map entry; delete the entry to destroy it).
  on_boot   = !lookup(each.value, "retired", false)
  started   = !lookup(each.value, "retired", false)
  # Boot order within this host (2026-11-11): dependencies first, so
  # VMs stop racing OPNsense/DNS/Vault (3800XT) and Galera (FX8200)
  # after an outage. Per-VM startup_order/startup_up_delay in the maps
  # above; everything else is 10. Cross-host ordering is handled by
  # fleet-recovery on service (roles/applications/fleet_recovery).
  startup {
    order    = lookup(each.value, "startup_order", 10)
    up_delay = lookup(each.value, "startup_up_delay", 0)
  }

  agent {
    enabled = false
  }

  cpu {
    cores = each.value.cores
    # host, not the default qemu64: qemu64 hides modern instruction
    # extensions (SSE4.x, AVX, AVX2) from the guest even though the
    # physical host supports them. Broke a live container (processmining
    # crash-looping: "NumPy was built with baseline optimizations
    # (X86_V2) but your machine doesn't support (X86_V2)"). Safe here
    # since each Proxmox host runs standalone, not clustered -- no live
    # migration to a different CPU model to worry about.
    #
    # Applied and confirmed on dockerhost1, and since 2026-08-23 on
    # opnsense and service too (via `qm set --cpu host` + a
    # scheduled stop/start on the hypervisor directly for each, not
    # `terraform apply` -- opnsense specifically has other, riskier drift
    # that a whole-resource apply would have picked up along with it; see
    # opnsense.tf).
    #
    # Still NOT applied to `vault`: `terraform plan` shows it as drift
    # (real: qemu64, declared: host) because reconciling it means stopping
    # the secrets store, and unlike the others, Vault does not auto-unseal
    # (Shamir, confirmed via /v1/sys/seal-status) -- it will come back up
    # sealed and stay that way until someone runs `vault operator unseal`
    # three times with the key shares. That is a "get the unseal keys out"
    # action, not a "wait for it to boot" one, so it is deliberately left
    # for a moment when that is convenient rather than done in passing.
    type = "host"
  }

  memory {
    dedicated = each.value.memory
  }

  scsi_hardware = "virtio-scsi-pci"

  disk {
    datastore_id = "SSD1TB"
    file_id      = proxmox_download_file.debian_cloud_image.id
    interface    = "scsi0"
    size         = each.value.disk_size
    file_format  = "raw"
  }

  # Optional extra data disks (scsi1, scsi2, ...) from a VM's `data_disks`
  # list -- e.g. immich's photo-pool branches. VMs without the key get none.
  # backup = false: these hold bulk data with their own backup (not vzdump).
  dynamic "disk" {
    for_each = lookup(each.value, "data_disks", [])
    content {
      datastore_id = disk.value.datastore
      interface    = "scsi${disk.key + 1}"
      size         = disk.value.size
      file_format  = "raw"
      backup       = false
    }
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
        address = each.value.ip_address
        gateway = "192.168.1.1"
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
    # Never destroyed by Terraform (2026-12-31): these hold data. A plan that
    # would destroy one (a removed map entry, a change forcing replacement,
    # `terraform destroy`) fails instead. To really remove one, move it back
    # out of local.protected_vms on purpose first.
    prevent_destroy = true
    ignore_changes = [
      # SSH keys of existing VMs are ansible-managed (users.yml).
      initialization[0].user_account,
      network_device[0].mac_address,
      # These VMs' disks predate this module (weren't created by terraform),
      # so imported state has no file_id -- ignoring it stops terraform
      # trying to "fix" that by destroying and recreating the disk. Only
      # affects updates to the existing disk; a genuinely fresh VM created
      # by this resource still gets file_id at creation time as normal.
      disk[0].file_id,
    ]
  }
}

resource "proxmox_virtual_environment_vm" "vms_fx8200" {
  provider = proxmox.host2
  for_each = local.vms_fx8200

  name      = each.key
  node_name = var.proxmox_node_host2
  vm_id     = each.value.vm_id
  # Auto-start on hypervisor boot -- see service.tf's on_boot comment for
  # why (2026-08-20 fleet-wide outage from a host reboot).
  on_boot   = true
  # Boot order within this host (2026-11-11): dependencies first, so
  # VMs stop racing OPNsense/DNS/Vault (3800XT) and Galera (FX8200)
  # after an outage. Per-VM startup_order/startup_up_delay in the maps
  # above; everything else is 10. Cross-host ordering is handled by
  # fleet-recovery on service (roles/applications/fleet_recovery).
  startup {
    order    = lookup(each.value, "startup_order", 10)
    up_delay = lookup(each.value, "startup_up_delay", 0)
  }

  agent {
    enabled = false
  }

  cpu {
    cores = each.value.cores
    # host, not the default qemu64: qemu64 hides modern instruction
    # extensions (SSE4.x, AVX, AVX2) from the guest even though the
    # physical host supports them. Broke a live container (processmining
    # crash-looping: "NumPy was built with baseline optimizations
    # (X86_V2) but your machine doesn't support (X86_V2)"). Safe here
    # since each Proxmox host runs standalone, not clustered -- no live
    # migration to a different CPU model to worry about.
    type = "host"
  }

  memory {
    dedicated = each.value.memory
  }

  scsi_hardware = "virtio-scsi-pci"

  disk {
    datastore_id = "local-lvm"
    file_id      = proxmox_download_file.debian_cloud_image_host2.id
    interface    = "scsi0"
    size         = each.value.disk_size
    file_format  = "raw"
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
    datastore_id = "local-lvm"

    ip_config {
      ipv4 {
        address = each.value.ip_address
        gateway = "192.168.1.1"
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
      # Proxmox auto-assigns the MAC on creation -- don't fight over it.
      network_device[0].mac_address,
    ]
  }
}
