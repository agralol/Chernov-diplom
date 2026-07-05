# VPC сеть
resource "yandex_vpc_network" "diploma-network" {
  name = "diploma-network"
}

# Публичная подсеть (зона A)
resource "yandex_vpc_subnet" "public-subnet" {
  name           = "public-subnet"
  network_id     = yandex_vpc_network.diploma-network.id
  zone           = "ru-central1-a"
  v4_cidr_blocks = ["192.168.1.0/24"]
}

# Публичная подсеть B (зона B) - для ALB
resource "yandex_vpc_subnet" "public-subnet-b" {
  name           = "public-subnet-b"
  network_id     = yandex_vpc_network.diploma-network.id
  zone           = "ru-central1-b"
  v4_cidr_blocks = ["192.168.4.0/24"]
}

# Приватная подсеть A (зона A)
resource "yandex_vpc_subnet" "private-subnet-a" {
  name           = "private-subnet-a"
  network_id     = yandex_vpc_network.diploma-network.id
  zone           = "ru-central1-a"
  v4_cidr_blocks = ["192.168.2.0/24"]
  route_table_id = yandex_vpc_route_table.private-route-table.id 
}

# Приватная подсеть B (зона B)
resource "yandex_vpc_subnet" "private-subnet-b" {
  name           = "private-subnet-b"
  network_id     = yandex_vpc_network.diploma-network.id
  zone           = "ru-central1-b"
  v4_cidr_blocks = ["192.168.3.0/24"]
  route_table_id = yandex_vpc_route_table.private-route-table.id 
}

# Security Group для бастиона
resource "yandex_vpc_security_group" "bastion-sg" {
  name        = "bastion-sg"
  description = "Security group for bastion host"
  network_id  = yandex_vpc_network.diploma-network.id

  ingress {
    protocol       = "TCP"
    description    = "SSH from anywhere"
    port           = 22
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    protocol       = "ANY"
    description    = "Allow all outbound"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# Security Group для приватных серверов
resource "yandex_vpc_security_group" "private-sg" {
  name        = "private-sg"
  description = "Security group for private servers"
  network_id  = yandex_vpc_network.diploma-network.id

  ingress {
    description    = "Allow Zabbix Agent from private subnet"
    from_port      = 10050
    to_port        = 10050
    protocol       = "tcp"
    v4_cidr_blocks = ["192.168.0.0/16"]
  }

  ingress {
    description    = "Allow Logstash Beats from private subnet"
    from_port      = 5044
    to_port        = 5044
    protocol       = "tcp"
    v4_cidr_blocks = ["192.168.0.0/16"]
  }

  ingress {
    protocol       = "TCP"
    description    = "SSH from bastion"
    port           = 22
    v4_cidr_blocks = ["192.168.1.0/24"]
  }

  ingress {
    protocol       = "TCP"
    description    = "HTTP from ALB"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    protocol       = "ICMP"
    description    = "ICMP"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    protocol       = "ANY"
    description    = "Allow all outbound"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# Security Group для публичных серверов (Zabbix, Kibana)
resource "yandex_vpc_security_group" "public-sg" {
  name        = "public-sg"
  description = "Security group for public servers"
  network_id  = yandex_vpc_network.diploma-network.id

  ingress {
    description    = "SSH from anywhere"
    from_port      = 22
    to_port        = 22
    protocol       = "tcp"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description    = "Zabbix Web UI"
    from_port      = 80
    to_port        = 80
    protocol       = "tcp"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description    = "Kibana Web UI"
    from_port      = 5601
    to_port        = 5601
    protocol       = "tcp"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description    = "Zabbix Agent from private subnet"
    from_port      = 10050
    to_port        = 10050
    protocol       = "tcp"
    v4_cidr_blocks = ["192.168.0.0/16"]
  }

  ingress {
    description    = "Zabbix Server from private subnet"
    from_port      = 10051
    to_port        = 10051
    protocol       = "tcp"
    v4_cidr_blocks = ["192.168.0.0/16"]
  }

  ingress {
    description    = "Elasticsearch from private subnet"
    from_port      = 9200
    to_port        = 9200
    protocol       = "tcp"
    v4_cidr_blocks = ["192.168.0.0/16"]
  }

  ingress {
    description    = "Logstash from private subnet"
    from_port      = 5044
    to_port        = 5044
    protocol       = "tcp"
    v4_cidr_blocks = ["192.168.0.0/16"]
  }

  ingress {
    description    = "ICMP"
    protocol       = "ICMP"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description    = "Allow all outbound"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}


# NAT Gateway
resource "yandex_vpc_gateway" "nat-gateway" {
  name = "nat-gateway"
  shared_egress_gateway {}
}

# Таблица маршрутизации
resource "yandex_vpc_route_table" "private-route-table" {
  name       = "private-route-table"
  network_id = yandex_vpc_network.diploma-network.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat-gateway.id
  }
}

# Статический IP для ALB
resource "yandex_vpc_address" "alb-static-ip" {
  name = "alb-static-ip"
  external_ipv4_address {
    zone_id = "ru-central1-a"
  }
}

output "alb_static_ip" {
  value = yandex_vpc_address.alb-static-ip.external_ipv4_address[0].address
}

output "network_id" {
  value = yandex_vpc_network.diploma-network.id
}

output "public_subnet_id" {
  value = yandex_vpc_subnet.public-subnet.id
}

output "private_subnet_id_a" {
  value = yandex_vpc_subnet.private-subnet-a.id
}

output "private_subnet_id_b" {
  value = yandex_vpc_subnet.private-subnet-b.id
}

output "bastion_sg_id" {
  value = yandex_vpc_security_group.bastion-sg.id
}

output "private_sg_id" {
  value = yandex_vpc_security_group.private-sg.id
}

output "public_subnet_id_b" {
  value = yandex_vpc_subnet.public-subnet-b.id
}