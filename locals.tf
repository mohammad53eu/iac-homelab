locals {
  frr_docker_path = "${path.root}/network/routers"
  frr_bind_path = "${path.root}/network/routers/frr"

  golden_image_path = abspath("${path.root}/image/alma10-golden-20261209.qcow2")

  ssh_pubkey_path = "~/.ssh/lab_admin.pub"
}
