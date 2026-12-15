terraform {
  required_version = ">= 1.6.0"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.66.0"
    }
  }
}

provider "proxmox" {
  endpoint  = var.proxmox_api_url
  api_token = var.proxmox_api_token
  insecure  = var.proxmox_insecure

  ssh {
    agent    = var.proxmox_ssh_password == "" ? true : false
    username = var.proxmox_ssh_user
    password = var.proxmox_ssh_password != "" ? var.proxmox_ssh_password : null
  }
}

variable "proxmox_api_url" { type = string }
variable "proxmox_api_token" {
  type      = string
  sensitive = true
}
variable "proxmox_insecure" {
  type    = bool
  default = true
}
variable "proxmox_ssh_user" {
  type    = string
  default = "root"
}
variable "proxmox_ssh_password" {
  type      = string
  sensitive = true
  default   = ""
}

variable "pve_node" { type = string }
variable "pm_iso_storage" { default = "local" }
variable "disk_storage" { default = "vmdata" }

variable "vm_id" { type = number }
variable "vm_name" { default = "db-pgsql-01" }
variable "vm_cores" { default = 4 }
variable "vm_ram" { default = 8192 }   # 8 ГБ ОЗУ для нормального кэша Postgres
variable "vm_disk" { default = 50 }    # 50 ГБ диск под базу и бэкапы

variable "vm_ip" { type = string }
variable "vm_gateway" { type = string }
variable "vlan_id" { type = number }
variable "dns_server" { default = "192.168.22.251" }
variable "vm_password" {
  type      = string
  sensitive = true
}
variable "admin_ssh_cidrs" { type = list(string) }

resource "proxmox_virtual_environment_file" "cloud_init" {
  content_type = "snippets"
  datastore_id = var.pm_iso_storage
  node_name    = var.pve_node

  source_raw {
    file_name = "${var.vm_name}.yaml"
    data = templatefile("${path.module}/cloud-init.yaml.tftpl", {
      hostname        = var.vm_name
      vm_password     = var.vm_password
      admin_ssh_cidrs = var.admin_ssh_cidrs
    })
  }
}

resource "proxmox_virtual_environment_vm" "vm" {
  name      = var.vm_name
  node_name = var.pve_node
  vm_id     = var.vm_id

  cpu {
    cores = var.vm_cores
    type  = "host"
  }

  memory {
    dedicated = var.vm_ram
  }

  serial_device {}

  disk {
    datastore_id = var.disk_storage
    file_id      = "${var.pm_iso_storage}:iso/debian-13-genericcloud-amd64.img"
    interface    = "virtio0"
    size         = var.vm_disk
    discard      = "on"
  }

  network_device {
    bridge  = "vmbr0"
    vlan_id = var.vlan_id
  }

  initialization {
    ip_config {
      ipv4 {
        address = var.vm_ip
        gateway = var.vm_gateway
      }
    }
    dns {
      servers = [var.dns_server]
    }
    user_data_file_id = proxmox_virtual_environment_file.cloud_init.id
  }
}

output "vm_ip" {
  value = split("/", var.vm_ip)[0]
}
