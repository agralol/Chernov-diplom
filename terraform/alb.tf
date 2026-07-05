# Целевая группа
resource "yandex_alb_target_group" "web-tg" {
  name = "web-tg"

  target {
    subnet_id  = yandex_vpc_subnet.private-subnet-a.id
    ip_address = yandex_compute_instance.web1.network_interface.0.ip_address
  }

  target {
    subnet_id  = yandex_vpc_subnet.private-subnet-b.id
    ip_address = yandex_compute_instance.web2.network_interface.0.ip_address
  }
}

# Группа бэкендов
resource "yandex_alb_backend_group" "web-bg" {
  name = "web-bg"

  http_backend {
    name             = "web-backend"
    weight           = 1
    port             = 80
    target_group_ids = [yandex_alb_target_group.web-tg.id]
    
    load_balancing_config {
      panic_threshold = 90
    }

    healthcheck {
      timeout  = "1s"
      interval = "3s"
      healthy_threshold = 2
      unhealthy_threshold = 3
      http_healthcheck { path = "/" }
    }
  }
}

# HTTP-роутер
resource "yandex_alb_http_router" "web-router" {
  name = "web-router"
}

# Виртуальный хост
resource "yandex_alb_virtual_host" "web-vhost" {
  name           = "web-vhost"
  http_router_id = yandex_alb_http_router.web-router.id

  route {
    name = "web-route"
    http_route {
      http_route_action {
        backend_group_id = yandex_alb_backend_group.web-bg.id
      }
    }
  }
}

# Балансировщик
resource "yandex_alb_load_balancer" "web-lb" {
  name       = "web-lb"
  network_id = yandex_vpc_network.diploma-network.id

  allocation_policy {
    location {
      zone_id   = "ru-central1-a"
      subnet_id = yandex_vpc_subnet.public-subnet.id
    }
    location {
      zone_id   = "ru-central1-b"
      subnet_id = yandex_vpc_subnet.public-subnet-b.id
    }
  }

  listener {
    name = "http-listener"
    endpoint {
      address {
        external_ipv4_address {
          address = yandex_vpc_address.alb-static-ip.external_ipv4_address[0].address
        }
      }
      ports = [80]
    }
    http {
      handler {
        http_router_id = yandex_alb_http_router.web-router.id
      }
    }
  }
}

output "alb_public_ip" {
  value = yandex_alb_load_balancer.web-lb.listener.0.endpoint.0.address.0.external_ipv4_address.0.address
}