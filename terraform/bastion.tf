# Получаем актуальный образ Ubuntu 22.04 из публичного каталога
data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2204-lts"
}

# ВМ Бастион
resource "yandex_compute_instance" "bastion" {
  name        = "bastion-host"
  description = "Bastion host for SSH access"
  
  hostname    = "bastion"
  
  platform_id = "standard-v3"
  
  zone = "ru-central1-a"
  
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
      image_id = data.yandex_compute_image.ubuntu.image_id
      size     = 10
      type     = "network-hdd"
    }
  }
  
  network_interface {
    subnet_id          = yandex_vpc_subnet.public-subnet.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.bastion-sg.id]
  }
  
  metadata = {
    ssh-keys = "ubuntu:${file("~/.ssh/id_yandex.pub")}"
  }
}

output "bastion_public_ip" {
  value = yandex_compute_instance.bastion.network_interface.0.nat_ip_address
}