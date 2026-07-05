# Образ Ubuntu 22.04
data "yandex_compute_image" "ubuntu-web" {
  family = "ubuntu-2204-lts"
}

# ВМ web1 (зона A, приватная подсеть A)
resource "yandex_compute_instance" "web1" {
  name        = "web1"
  description = "Web server 1"
  hostname    = "web1"
  platform_id = "standard-v3"
  zone        = "ru-central1-a"

  scheduling_policy {
    preemptible = false
  }

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu-web.image_id
      size     = 10
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private-subnet-a.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.private-sg.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${file("~/.ssh/id_yandex.pub")}"
  }
}

# ВМ web2 (зона B, приватная подсеть B)
resource "yandex_compute_instance" "web2" {
  name        = "web2"
  description = "Web server 2"
  hostname    = "web2"
  platform_id = "standard-v3"
  zone        = "ru-central1-b"

  scheduling_policy {
    preemptible = false
  }

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu-web.image_id
      size     = 10
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private-subnet-b.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.private-sg.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${file("~/.ssh/id_yandex.pub")}"
  }
}

output "web1_private_ip" {
  value = yandex_compute_instance.web1.network_interface.0.ip_address
}

output "web2_private_ip" {
  value = yandex_compute_instance.web2.network_interface.0.ip_address
}

output "web1_fqdn" {
  value = yandex_compute_instance.web1.fqdn
}

output "web2_fqdn" {
  value = yandex_compute_instance.web2.fqdn
}