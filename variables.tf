variable "bridge_name" {}
variable "sw_network_name" {}


variable "docker_image_name" {}
variable "docker_container_name" {}
variable "docker_container_hostname" {}

# config needed for each VM
variable "vms" {
  type = map(object({
    # vm spec
    memory = number
    vcpu = number

    # cloud init
    user_data = object({
      name = string
      ssh_pub_key = optional(string)
    })

    network_config = object({
      interface_mac = string
      address = list(string)
      portgroup = string
      # if not specified default to services
      nameservers = optional(list(string), ["10.10.50.10"])
    })
  }))
}
