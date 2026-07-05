terraform {
  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
  }
}

provider "yandex" {
  service_account_key_file = "./authorized_key.json"
  cloud_id  = "b1gubskld8p15c3gsbh3"
  folder_id = "b1g0c4ev051p85jt236b"
  zone      = "ru-central1-a"
}
