locals {
  frr_docker_path = "${path.root}/network/routers"
  frr_bind_path = "${path.root}/network/routers/frr"

  golden_image_path = abspath("${path.root}/image/alma10-golden-20261209.qcow2")

  ssh_pub_key = pathexpand(file("~/.ssh/lab_admin.pub"))
  cloud_init_user_data_path = abspath("${path.module}/cloud-init/user-data.yaml.tftpl")
  cloud_init_network_config_path = abspath("${path.module}/cloud-init/network-config.yaml.tftpl")
}
