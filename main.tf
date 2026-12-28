resource "docker_image" "frr-image" {
  name = "frr:local"
  build {
    context = local.frr_docker_path
    dockerfile = "Dockerfile"
  }
}


# volume for the bind mount
resource "docker_volume" "frr-volume" {
  name = "frr-vol"
  
  driver = "local"
  driver_opts = {
    type = "none"
    o = "bind"
    device = abspath(local.frr_bind_path)
  }
}


resource "docker_container" "frr-container" {
  name = var.docker_container_name
  image = docker_image.frr-image.image_id
  hostname = var.docker_container_hostname

  mounts {
    # type volume not bind so the copy happens: frr config get copied to the empty existing dir
    # on host specified on first create, this way frr can read its config and it persists
    type = "volume"
    source = docker_volume.frr-volume.name
    target = "/etc/frr"
  }

  # permessions for frr daemons
  capabilities {
    add = ["CAP_NET_ADMIN", "CAP_NET_RAW", "CAP_SYS_ADMIN"]
  }

  network_mode = "none"
}

# the switch's bridge
resource "libvirt_network" "ovs" {
  name = var.sw_network_name
  autostart = true

  forward = {
    mode = "bridge"
  }
  
  bridge = {
    name = var.bridge_name
  }

  virtual_port = {
    params = {
      open_v_switch = {}
    }
  }

  # vlan
  port_groups = [ 
    {
      name = "vlan-10"
      vlan = {
        tags = [{
          id = 10
        }]
      }
    },
    {
      name = "vlan-20"
      vlan = {
        tags = [{
          id = 20
        }]
      }
    },
    {
      name = "vlan-30"
      vlan = {
        tags = [{
          id = 30
        }]
      }
    },
    {
      name = "vlan-40"
      vlan = {
        tags = [{
          id = 40
        }]
      }
    },
    {
      name = "vlan-50"
      vlan = {
        tags = [{
          id = 50
        }]
      }
    }
  ]
}


resource "libvirt_volume" "vm_disk" {
  for_each = var.vms
  name = "${each.key}-volume"

  pool = "default"
  capacity = 10 * 1024 * 1024 * 1024 # 10 GiB
  target = {
    format = {
      type = "qcow2"
    }
  }

  backing_store = {
    path = local.golden_image_path
    format = { type = "qcow2" }
  }
}


resource "libvirt_cloudinit_disk" "init" {
  for_each = var.vms
  name = "${each.key}-cloudinit"

  meta_data = yamlencode({
    instance-id = each.key
    local-hostname = each.key
  })

  user_data = templatefile( local.cloud_init_user_data_path, {
    username = each.value.user_data.name
    ssh_pub_key = local.ssh_pub_key
  })

  network_config = templatefile( local.cloud_init_network_config_path, {
    interface_mac = each.value.network_config.interface_mac
    address = each.value.network_config.address
    gateway = cidrhost(each.value.network_config.address[0], 1)
    nameservers = each.value.network_config.nameservers
  })
}


resource "libvirt_volume" "init_iso" {
  for_each = var.vms
  name = "${each.key}-cloudinit.iso"
  pool = "default"
  create = {
    content = { url = libvirt_cloudinit_disk.init[each.key].path }
  }
}


resource "libvirt_domain" "vm" {
  for_each = var.vms
  name = "${each.key}"
  type = "kvm"
  memory = each.value.memory
  memory_unit = "MiB"
  vcpu = each.value.vcpu
  cpu = {
    mode = "host-passthrough"
  }
  os = {
    type = "hvm"
  }
  features = {
    acpi = true
  }
  running = true

  
  devices = {
    disks = [
      {
        driver = { name = "qemu", type = "qcow2" }
        source = { volume = { pool = "default", volume = libvirt_volume.vm_disk[each.key].name } }
        target = { dev = "vda", bus = "virtio" }
      },
      {
        device = "cdrom"
        driver = { name = "qemu", type = "raw" }
        source = { volume = { pool = "default", volume = libvirt_volume.init_iso[each.key].name }}
        target = { dev = "sda", bus = "sata" }
      }
    ]
    
    interfaces = [

      # the network interface of the vm
      {
        type   = "network"
        model  = { type = "virtio" }
        source = { 
          network = { 
            network = var.sw_network_name
            port_group = each.value.network_config.portgroup 
          }
        }
        mac = {
          address = each.value.network_config.interface_mac
        }
      }
    ]

    # for `virsh console`
    serials = [
      { type = "pty", target = { port = 0, type = "isa-serial" } },
    ]
  }
}
