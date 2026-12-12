terraform {
  required_version = "~> 1.13.0"
  
  required_providers {
    libvirt = {
      source = "dmacvicar/libvirt"
      version = "~> 0.9.9"
    }
    docker = {
      source = "kreuzwerker/docker"
      version = "~> 4.7.0"
    }
  }
}

