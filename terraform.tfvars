bridge_name = "ovsbr0"
sw_network_name = "ovs-sw0"


docker_image_name = "frr:local"
docker_container_name = "frr"
docker_container_hostname = "R-HQ"


vms = {

  "core" = { 
    vcpu = 2,
    memory = 2048

    user_data = {
      name = "core-user"
    }

    network_config = {
      interface_mac = "52:54:00:10:10:10"
      address = ["10.10.10.10/24"]
      portgroup = "vlan-10"
    }
  }


  "app" = { 
    vcpu = 2,
    memory = 2048,

    user_data = {
      name = "app-user"
    }

    network_config = {
      interface_mac = "52:54:00:10:20:10"
      address = ["10.10.20.10/24"]
      portgroup = "vlan-20"

    }
  }
  

  "dmz" = { 
    vcpu = 2,
    memory = 2048

    user_data = {
      name = "dmz-user"
    }

    network_config = {
      interface_mac = "52:54:00:10:30:10"
      address = ["10.10.30.10/24"]
      portgroup = "vlan-30"
    }
  }


  "mgmt" = { 
    vcpu = 2,
    memory = 2048 

    user_data = {
      name = "mgmt-user"
    }

    network_config = {
      interface_mac = "52:54:00:10:40:10"
      address = ["10.10.40.10/24"]
      portgroup = "vlan-40"
    }
  }


  "services" = {
    vcpu = 2,
    memory = 2048

    user_data = {
      name = "services-user"
    }

    network_config = {
      interface_mac = "52:54:00:10:50:10"
      address = ["10.10.50.10/24"]
      portgroup = "vlan-50"
      nameservers = ["1.1.1.1"]
    }
  }
}
