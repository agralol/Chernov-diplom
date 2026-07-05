# Дипломная работа по профессии «Системный администратор»

Выполнил: Чернов Вячеслав

Проект доступен по ссылке http://fordeploy.online/

## 1. Подготовка

### 1.1 Установка Terraform

Установил Terraform v1.15.5 (последняя стабильная версия):

```bash
wget https://releases.hashicorp.com/terraform/1.15.5/terraform_1.15.5_linux_amd64.zip
sudo unzip -o terraform_1.15.5_linux_amd64.zip -d /usr/local/bin/
terraform -version
```
![terraform version](./screenshot/1.jpg)

### 1.2 Создание сервисного аккаунта

Создал сервисный аккаунт для Terraform и сгенерировал SSH-ключ:

![service acc](./screenshot/2.jpg)

```bash
ssh-keygen -t ed25519 -f ~/.ssh/id_yandex -N "" -C "diploma-yandex-cloud"
```
### 1.3 Провайдер Terraform
Файл terraform/providers.tf:

```
provider "yandex" {
  service_account_key_file = "./authorized_key.json"
  cloud_id  = "<cloud_id>"
  folder_id = "<folder_id>"
  zone      = "ru-central1-a"
}
```
![ssh key](./screenshot/3.jpg)

![cat providers](./screenshot/4.jpg)

### 1.4 Сеть VPC и подсети
Создал VPC с публичной и двумя приватными подсетями в разных зонах (terraform/network.tf):

```
resource "yandex_vpc_network" "diploma-network" {
  name = "diploma-network"
}

resource "yandex_vpc_subnet" "public-subnet" {
  name           = "public-subnet"
  zone           = "ru-central1-a"
  v4_cidr_blocks = ["192.168.1.0/24"]
}

resource "yandex_vpc_subnet" "private-subnet-a" {
  name           = "private-subnet-a"
  zone           = "ru-central1-a"
  v4_cidr_blocks = ["192.168.2.0/24"]
  route_table_id = yandex_vpc_route_table.private-route-table.id
}

resource "yandex_vpc_subnet" "private-subnet-b" {
  name           = "private-subnet-b"
  zone           = "ru-central1-b"
  v4_cidr_blocks = ["192.168.3.0/24"]
  route_table_id = yandex_vpc_route_table.private-route-table.id
}
```
![Terraform apply](screenshot/5.jpg)

### 1.5 Security Groups

Настроил три группы безопасности:
- **bastion-sg** — только SSH (22) из интернета
- **private-sg** — SSH с бастиона, HTTP от ALB, ICMP
- **public-sg** — SSH, Zabbix (80), Kibana (5601), внутренние порты

```hcl
resource "yandex_vpc_security_group" "private-sg" {
  name       = "private-sg"
  network_id = yandex_vpc_network.diploma-network.id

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
}
```

![Security Groups](screenshot/6.jpg)

Полный код Security Groups — в файле terraform/network.tf.

### 1.6 NAT-шлюз

Настроил NAT Gateway для исходящего трафика из приватных подсетей:

```hcl
resource "yandex_vpc_gateway" "nat-gateway" {
  name = "nat-gateway"
  shared_egress_gateway {}
}

resource "yandex_vpc_route_table" "private-route-table" {
  name       = "private-route-table"
  network_id = yandex_vpc_network.diploma-network.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat-gateway.id
  }
}
``` 

![Security Groups](screenshot/7.jpg) 

![Gateway](screenshot/8.jpg)

### 1.7 Bastion Host

Создал бастион в публичной подсети с публичным IP:

``` 
resource "yandex_compute_instance" "bastion" {
  name     = "bastion-host"
  hostname = "bastion"
  zone     = "ru-central1-a"

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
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
```

![Bastion in console](screenshot/10.jpg)

Применил конфигурацию:
```bash
terraform init
terraform apply
```

![Bastion creation](screenshot/9.jpg)

Проверил подключение к бастиону:
```bash
ssh ubuntu@bastion
```
![Bastion](screenshot/11.jpg)

## 2. Веб-серверы

### 2.1 Создание ВМ web1 и web2

Создал два веб-сервера в приватных подсетях (без публичного IP) в разных зонах доступности:
- **web1** — зона `ru-central1-a`, подсеть `192.168.2.0/24`
- **web2** — зона `ru-central1-b`, подсеть `192.168.3.0/24`

```hcl
## 2. Веб-серверы

### 2.1 Создание ВМ web1 и web2

Создал два веб-сервера в приватных подсетях (без публичного IP) в разных зонах доступности:
- **web1** — зона `ru-central1-a`, подсеть `192.168.2.0/24`
- **web2** — зона `ru-central1-b`, подсеть `192.168.3.0/24`

Обе ВМ прерываемые (preemptible) с гарантированной долей vCPU 20%:

```hcl
# Образ Ubuntu 22.04
data "yandex_compute_image" "ubuntu-web" {
  family = "ubuntu-2204-lts"
}

# ВМ web1 (зона A, приватная подсеть A)
resource "yandex_compute_instance" "web1" {
  name        = "web1"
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


  # ... аналогичная конфигурация для web2 ...
  
  network_interface {
    subnet_id          = yandex_vpc_subnet.private-subnet-b.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.private-sg.id]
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
```

Применил конфигурацию: terraform apply

![terraform apply](screenshot/12.jpg)
![ya cloud](screenshot/13.jpg)

### 2.2 Использование FQDN вместо IP-адресов
Получил FQDN серверов:
![fqdn](screenshot/14.jpg)

Проверяем подключение к web1:
![web1](screenshot/15.jpg)

К web2 так подключается без проблем.

## 3. Ansible (Настройка Nginx)

### 3.1 Установка Ansible и создание Inventory

Установил Ansible:
```bash
sudo apt install -y ansible
ansible --version
```

![Ansible version](screenshot/16.jpg)

Создал структуру папок:
```bash
mkdir -p ansible/{inventory,playbooks}
```
Создал inventory файл ansible/inventory/hosts.ini с использованием FQDN:

```ini
[webservers]
web1 ansible_host=web1.ru-central1.internal
web2 ansible_host=web2.ru-central1.internal

[webservers:vars]
ansible_user=ubuntu
ansible_ssh_private_key_file=~/.ssh/id_yandex
ansible_ssh_common_args='-o ProxyCommand="ssh -W %h:%p -q ubuntu@<BASTION_PUBLIC_IP>"'
```

### 3.2 Playbook для установки Nginx
Создал playbook ansible/playbooks/install_nginx.yml:

```yaml
- name: Install and configure Nginx
  hosts: webservers
  become: yes
  tasks:
    - name: Update apt cache
      apt:
        update_cache: yes
        cache_valid_time: 3600

    - name: Install Nginx
      apt:
        name: nginx
        state: present

    - name: Start and enable Nginx
      service:
        name: nginx
        state: started
        enabled: yes

    - name: Create custom index.html
      copy:
        content: "<h1>Welcome to {{ inventory_hostname }}</h1>"
        dest: /var/www/html/index.html
```
Запустил playbook:
```bash
ansible-playbook -i inventory/hosts.ini playbooks/install_nginx.yml
```
![Ansible playbook](screenshot/17.jpg)

Проверил работу Nginx:
```bash
ssh web1 "curl -s http://localhost"
ssh web2 "curl -s http://localhost"
```
![nginx curl](screenshot/18.jpg)

Полный код — в файле ansible/playbooks/install_nginx.yml

## 4. Application Load Balancer (ALB)

### 4.1 Создание ALB

Создал ALB для балансировки нагрузки между web1 и web2:

```hcl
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

# Группа бэкендов с health checks
resource "yandex_alb_backend_group" "web-bg" {
  name = "web-bg"

  http_backend {
    name             = "web-backend"
    weight           = 1
    port             = 80
    target_group_ids = [yandex_alb_target_group.web-tg.id]
    
    healthcheck {
      timeout             = "1s"
      interval            = "3s"
      healthy_threshold   = 2
      unhealthy_threshold = 3
      http_healthcheck    = { path = "/" }
    }
  }
}

# HTTP-роутер и виртуальный хост
resource "yandex_alb_http_router" "web-router" {
  name = "web-router"
}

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
        external_ipv4_address {}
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
```
Применяем

```bash
terraform apply
```

![nginx curl](screenshot/19.jpg)

![nginx curl](screenshot/20.jpg)

### 4.2 Проверка балансировки

Проверил работу балансировщика:
```bash
curl http://$(terraform output -raw alb_public_ip) && echo ""
```

![nginx curl](screenshot/21.jpg)

Полный код — в файле terraform/alb.tf.

## 5. Zabbix (Мониторинг)

### 5.1 Создание ВМ для Zabbix

Создал ВМ для системы мониторинга в приватной подсети:

```hcl
resource "yandex_compute_instance" "zabbix" {
  name        = "zabbix-server"
  hostname    = "zabbix"
  platform_id = "standard-v3"
  zone        = "ru-central1-a"

  scheduling_policy { preemptible = false }

  resources {
    cores         = 2
    memory        = 4
    core_fraction = 20
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private-subnet-a.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.private-sg.id]
  }
}

output "zabbix_private_ip" {
  value = yandex_compute_instance.zabbix.network_interface.0.ip_address
}
```

```bash
terraform apply
```

![nginx curl](screenshot/22.jpg)

### 5.2 Playbook для установки Zabbix

Создал playbook для установки MySQL, Zabbix Server, Nginx + PHP-FPM:

```yaml
- name: Install Zabbix Server with MySQL and Nginx
  hosts: zabbix
  become: yes
  
  tasks:
    - name: Install Zabbix repository and packages
      apt:
        name:
          - zabbix-server-mysql
          - zabbix-frontend-php
          - zabbix-agent
          - mysql-server
          - nginx
          - php-fpm
          - php-mysql
        state: present

    - name: Create Zabbix database
      shell: |
        mysql -e "CREATE DATABASE zabbix CHARACTER SET utf8mb4;"
        mysql -e "CREATE USER zabbix@localhost IDENTIFIED BY 'zabbix123';"
        mysql -e "GRANT ALL ON zabbix.* TO zabbix@localhost;"
        zcat /usr/share/zabbix-sql-scripts/mysql/server.sql.gz | mysql zabbix

    - name: Configure Zabbix Server DB password
      lineinfile:
        path: /etc/zabbix/zabbix_server.conf
        regexp: '^# DBPassword='
        line: 'DBPassword=zabbix123'

    - name: Create Nginx config for Zabbix
      copy:
        dest: /etc/nginx/sites-available/zabbix
        content: |
          server {
              listen 80;
              root /usr/share/zabbix;
              location ~ \.php$ {
                  fastcgi_pass 127.0.0.1:9000;
                  include fastcgi_params;
              }
          }

    - name: Start and enable services
      service:
        name: "{{ item }}"
        state: started
        enabled: yes
      loop:
        - zabbix-server
        - zabbix-agent
        - php8.1-fpm
        - nginx
```
Полный код — в файле install_zabbix.yml

Запустил playbook:
```bash
ansible-playbook -i inventory/hosts.ini playbooks/install_zabbix.yml
```
![nginx curl](screenshot/23.jpg)

### 5.3 Веб-интерфейс Zabbix

(На время сдачи работы zabbix будет доступен по http://111.88.245.54/zabbix.php порт будет открыт)
Открыл http://localhost:8080, прошёл мастер установки (пароль БД: zabbix123).

Вошёл: Admin / zabbix

![nginx curl](screenshot/24.jpg)

![nginx curl](screenshot/24.1.jpg)

## 6. ELK Stack (Логирование)

### 6.1 Создание ВМ для ELK

Создал ВМ для сбора и анализа логов в приватной подсети:

```hcl
data "yandex_compute_image" "ubuntu_2204_lts" {
  family = "ubuntu-2204-lts"
}

resource "yandex_compute_instance" "elk" {
  name        = "elk-server"
  hostname    = "elk"
  platform_id = "standard-v3"
  zone        = "ru-central1-a"

  scheduling_policy { preemptible = false }

  resources {
    cores         = 2
    memory        = 4
    core_fraction = 20
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private-subnet-a.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.private-sg.id]
  }
}

output "elk_private_ip" {
  value = yandex_compute_instance.elk.network_interface.0.ip_address
}
```

```bash
terraform apply
```

![nginx curl](screenshot/25.jpg)

### 6.2 Playbook для установки ELK Stack

Установил Elasticsearch, Logstash и Kibana через Ansible:

```yaml
- name: Install ELK Stack
  hosts: elk
  become: yes
  
  vars:
    elk_version: "7.17.9"

  tasks:
    - name: Install Elasticsearch
      apt:
        name: "elasticsearch={{ elk_version }}"
        state: present

    - name: Install Logstash
      apt:
        name: "logstash={{ elk_version }}"
        state: present

    - name: Install Kibana
      apt:
        name: "kibana={{ elk_version }}"
        state: present

    - name: Configure Kibana
      lineinfile:
        path: /etc/kibana/kibana.yml
        line: "server.host: \"0.0.0.0\""

    - name: Start and enable services
      service:
        name: "{{ item }}"
        state: started
        enabled: yes
      loop:
        - elasticsearch
        - logstash
        - kibana
```

Запустил:

```bash
ansible-playbook -i inventory/hosts.ini playbooks/install_elk.yml
```

![nginx curl](screenshot/26.jpg)

### 6.3 Настройка Filebeat на web-серверах

Установил Filebeat на web1 и web2 для отправки логов Nginx в Logstash:

```yaml
- name: Install Filebeat on web servers
  hosts: webservers
  become: yes
  
  tasks:
    - name: Install Filebeat
      apt:
        name: filebeat-7.17.9
        state: present

    - name: Configure Filebeat
      copy:
        dest: /etc/filebeat/filebeat.yml
        content: |
          filebeat.inputs:
          - type: log
            enabled: true
            paths:
              - /var/log/nginx/*.log
          
          output.logstash:
            hosts: ["192.168.1.14:5044"]

    - name: Start Filebeat
      service:
        name: filebeat
        state: started
        enabled: yes
```

Запустил:

```bash
ansible-playbook -i inventory/hosts.ini playbooks/install_filebeat.yml
```

![nginx curl](screenshot/27.jpg)

### 6.4 Проверка работы Kibana

(На время сдачи работы zabbix будет доступен по http://51.250.65.120:5601 порт будет открыт)

Подключился через SSH-туннель:
```bash
ssh -L 5601:elk.ru-central1.internal:5601 -J ubuntu@<BASTION_IP> ubuntu@elk
```

Открыл http://localhost:5601, создал index pattern filebeat-*.

Логи с web1 и web2 успешно собираются в Kibana:

![nginx curl](screenshot/28.jpg)

Полный код — в файлах:
ansible/playbooks/install_elk.yml
ansible/playbooks/install_filebeat.yml

### 7. Установка Zabbix Agent на серверы

## 7.1 Playbook для установки Zabbix Agent
Установил Zabbix Agent на web1, web2 и elk для отправки метрик (CPU, RAM, Disk, сеть) на Zabbix Server:

```yaml
---
- name: Install and configure Zabbix Agent on servers
  hosts: webservers:elk
  become: yes
  gather_facts: yes

  vars:
    zabbix_server_ip: "192.168.2.14"

  tasks:
    - name: Update apt cache
      apt:
        update_cache: yes
        cache_valid_time: 3600

    - name: Install prerequisites
      apt:
        name:
          - wget
          - gnupg2
        state: present

    - name: Add Zabbix repository
      shell: |
        wget https://repo.zabbix.com/zabbix/6.0/ubuntu/pool/main/z/zabbix-release/zabbix-release_6.0-4+ubuntu22.04_all.deb
        dpkg -i zabbix-release_6.0-4+ubuntu22.04_all.deb
        apt update
      args:
        creates: /etc/apt/sources.list.d/zabbix.list

    - name: Install Zabbix Agent
      apt:
        name: zabbix-agent
        state: present

    - name: Configure Zabbix Agent
      lineinfile:
        path: /etc/zabbix/zabbix_agentd.conf
        regexp: "{{ item.regexp }}"
        line: "{{ item.line }}"
      loop:
        - { regexp: '^Server=', line: 'Server={{ zabbix_server_ip }}' }
        - { regexp: '^ServerActive=', line: 'ServerActive={{ zabbix_server_ip }}' }
        - { regexp: '^Hostname=', line: 'Hostname={{ inventory_hostname }}' }
      notify: Restart Zabbix Agent

  handlers:
    - name: Restart Zabbix Agent
      service:
        name: zabbix-agent
        state: restarted
        enabled: yes
```
Запустил:

```
ansible-playbook -i inventory/hosts.ini playbooks/install_zabbix_agent.yml
```

![nginx curl](screenshot/29.jpg)

### 7.2 Добавление хостов в Zabbix

Подключился к веб-интерфейсу Zabbix через SSH-туннель:

```bash
ssh -L 8080:192.168.2.14:80 -J ubuntu@93.77.190.94 ubuntu@192.168.2.14
```

Открыл http://localhost:8080, вошёл как Admin / zabbix.
Добавил три хоста через Configuration → Hosts → Create host:

![nginx curl](screenshot/30.jpg)

![nginx curl](screenshot/31.jpg)

### 7.3 Добавление триггеров в Zabbix

Добавляем триггер на CPU util для web 1

![nginx curl](screenshot/35.jpg)

![nginx curl](screenshot/36.jpg)

Так же добавляем для web 2

![nginx curl](screenshot/37.jpg)

### 7.4 Проверка метрик

После добавления хостов Zabbix начал получать метрики:

CPU utilization — загрузка процессора
Memory usage — использование оперативной памяти
Disk space — свободное место на дисках

Дашборд с USE-метриками (CPU, RAM, Disk, Network, HTTP)

![nginx curl](screenshot/38.jpg)
![nginx curl](screenshot/40.jpg)

Полный код — в файле ansible/playbooks/install_zabbix_agent.yml.

## 8. Snapshot Schedule (Автоматические бэкапы)

### 8.1 Создание расписания снапшотов

Создал расписание автоматических снимков дисков для всех виртуальных машин через консоль Yandex Cloud:

**Параметры расписания:**
- **Имя:** `daily-backup`
- **Частота:** каждый день в 00:00
- **Хранение:** последние 7 снимков
- **Диски:** все диски ВМ (web1, web2, bastion, zabbix-server, elk-server)

Настройка расписания:
![Snapshot Schedule list](screenshot/32.jpg)

Расписание активно:
![Snapshot Schedule list](screenshot/34.jpg)

### 8.2 Диски в расписании

В расписание добавлены диски всех критичных ВМ:
- **web1** — 10 ГБ
- **web2** — 10 ГБ
- **bastion-host** — 10 ГБ
- **zabbix-server** — 20 ГБ
- **elk-server** — 30 ГБ

Обзор расписания с дисками:
![Snapshot Schedule overview](screenshot/33.jpg)

## 9. Данные по серверам

### 9.1 Учётные данные
Zabbix:
Логин: Admin
Пароль: zabbix
База данных Zabbix (MySQL):
Пользователь: zabbix
Пароль: zabbix123

### 9.2 IP-адреса серверов

**bastion-host**
- Приватный IP: `192.168.1.11`
- Публичный IP: `89.169.151.170`
- Зона: `ru-central1-a`

**web1**
- Приватный IP: `192.168.2.23`
- Публичный IP: `—` (приватная подсеть)
- Зона: `ru-central1-a`

**web2**
- Приватный IP: `192.168.3.11`
- Публичный IP: `—` (приватная подсеть)
- Зона: `ru-central1-b`

**zabbix-server**
- Приватный IP: `192.168.2.14`
- Публичный IP: `—` (приватная подсеть)
- Зона: `ru-central1-a`

**elk-server**
- Приватный IP: `192.168.1.14`
- Публичный IP: `—` (приватная подсеть)
- Зона: `ru-central1-a`

**ALB (Application Load Balancer)**
- Приватный IP: `—`
- Публичный IP: `111.88.240.202` (статический) либо fordeploy.online
- Зона: `multi-zone` (ru-central1-a + ru-central1-b)

Для ALB создан статический ip и привязан домен fordeploy.online

Чернов В.О.



