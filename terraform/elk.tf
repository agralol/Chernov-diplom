# Data source для Ubuntu 22.04
data "yandex_compute_image" "ubuntu_2204_lts" {
  family = "ubuntu-2204-lts"
}

# ВМ для ELK Stack (приватная подсеть, доступ через Bastion)
resource "yandex_compute_instance" "elk" {
  name        = "elk-server"
  hostname    = "elk"
  platform_id = "standard-v3"
  zone        = "ru-central1-a"

  scheduling_policy {
    preemptible = false
  }

  resources {
    cores         = 2
    memory        = 4
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu_2204_lts.image_id
      size     = 30
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.public-subnet.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.public-sg.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${file("~/.ssh/id_yandex.pub")}"
  }
}

output "elk_private_ip" {
  value = yandex_compute_instance.elk.network_interface.0.ip_address
}