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
    add = ["NET_ADMIN", "NET_RAW", "SYS_ADMIN"]
  }

  network_mode = "none"
}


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
}


resource "libvirt_volume" "vm_disk" {
  name = var.vm_name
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
  name = "${var.vm_name}-cloudinit"

  meta_data = yamlencode({
    instance-id    = var.vm_name
    local-hostname = var.vm_name
  })

  user_data = <<-EOF
    #cloud-config
    users:
      - name: someone
        lock_passwd: false
        plain_text_passwd: "123"
        sudo: ALL=(ALL) NOPASSWD:ALL
        shell: /bin/bash
        ssh_authorized_keys:
          - ${trimspace(file(pathexpand(local.ssh_pubkey_path)))}
  EOF

  network_config = <<-EOF
    version: 2
    ethernets:
      eth0:
        match: {macaddress: "${var.interface_mac}"}
        set-name: eth0
        addresses: [10.0.0.10/24]
        routes: [{to: 0.0.0.0/0, via: 10.0.0.1}]
        nameservers: {addresses: [10.0.0.1]}
  EOF
}


resource "libvirt_volume" "init_iso" {
  name = "${var.vm_name}-cloudinit.iso"
  pool = "default"
  create = {
    content = { url = libvirt_cloudinit_disk.init.path }
  }
}


resource "libvirt_domain" "vm" {
  name = "${var.vm_name}"
  type = "kvm"
  memory = 2048
  memory_unit = "MiB"
  vcpu = 2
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
        source = { volume = { pool = "default", volume = libvirt_volume.vm_disk.name } }
        target = { dev = "vda", bus = "virtio" }
      },
      {
        device = "cdrom"
        driver = { name = "qemu", type = "raw" }
        source = { volume = { pool = "default", volume = libvirt_volume.init_iso.name } }
        target = { dev = "sda", bus = "sata" }
      }
    ]
    
    interfaces = [
      {
        type   = "network"
        model  = { type = "virtio" }
        source = { network = { network = var.sw_network_name } }
        mac = {
          address = var.interface_mac
        }
      }
    ]

    serials = [
      { type = "pty", target = { port = 0, type = "isa-serial" } }, # for `virsh console`
    ]
  }
}
