
### Созадем корзину
resource "yandex_storage_bucket" "my_bucket" {
  bucket = var.bucket_name
}

### Грузим файл в корзину
resource "yandex_storage_object" "image_file" {
  bucket = yandex_storage_bucket.my_bucket.id
  key    = "my_picture.jpg"
  source = "./image.jpg"
  acl    = "public-read"                        # для публичного доступа
}

### Получаем ссылку  на картинку в консоли 
#output "public_url" {
#  value = "https://${yandex_storage_bucket.my_bucket.id}.storage.yandexcloud.net/${yandex_storage_object.image_file.key}"
#}

### Готовим сеть
resource "yandex_vpc_network" "web_net" {
  name = "web-net"
}

resource "yandex_vpc_subnet" "web_sub" {
  name           = "web-sub"
  zone           = var.default_zone
  network_id     = yandex_vpc_network.web_net.id
  v4_cidr_blocks = ["10.128.0.0/24"]
}

resource "yandex_vpc_security_group" "web_sg" {
  name        = "web-sg"
  network_id  = yandex_vpc_network.web_net.id

  ingress {
    protocol    = "tcp"
    port        = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    protocol          = "tcp"
    port              = 80
    predefined_target = "loadbalancer_healthchecks"
  }

  egress {
    protocol       = "any"
    from_port      = 0
    to_port        = 65535
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

### IG c 3-мя ВМ
resource "yandex_compute_instance_group" "lamp_ig" {
  name        = "lamp-ig"
  service_account_id = var.service_account_id

  allocation_policy {
    zones = [var.default_zone]
  }

  scale_policy {
    fixed_scale {
      size = 3
    }
  }

  deploy_policy {
    max_expansion     = 1
    max_unavailable   = 1
    ###startup_duration  = 60
    startup_duration  = 180
  }

  load_balancer {
    target_group_name = "lamp-tg"   # https://yandex.cloud/en/docs/terraform/resources/compute_instance_group
  }

  instance_template {
  platform_id = "standard-v3"

    resources {
      cores  = 2
      memory = 2
      core_fraction = 20
    }

    scheduling_policy {
      preemptible = true
    }

    boot_disk {
      initialize_params {
        image_id = "fd827b91d99psvq5fjit"
        size     = 3
      }
    }

    network_interface {
      subnet_ids = [yandex_vpc_subnet.web_sub.id]
      nat       = true
      security_group_ids = [yandex_vpc_security_group.web_sg.id] 
    }

    metadata = {
      user-data = <<-EOF
        #!/bin/bash
        apt-get update
        apt-get install -y apache2
        echo "<html><body style='text-align:center;'><h1 style='color: blue;'>Welcome to LAMP Group (Preemptible)</h1><img src='https://tdi-20261122.storage.yandexcloud.net/my_picture.jpg'></body></html>" > /var/www/html/index.html
      EOF
    }
  }

  health_check {
    tcp_options {
      port = 80
    }
  }

}

### Балансировщик

resource "yandex_lb_network_load_balancer" "web_nlb" {
  name = "web-nlb"
  type = "external"

  listener {
    name = "http"
    port = 80

    external_address_spec {
      ip_version = "ipv4"
    }
  }

  attached_target_group {

    target_group_id = yandex_compute_instance_group.lamp_ig.load_balancer[0].target_group_id

    healthcheck {
      name                = "http-check"
      interval            = 2
      timeout             = 1
      unhealthy_threshold = 2
      healthy_threshold   = 2

      http_options {
        port = 80
        path = "/"
      }
    }
  }
}

### Выводим ип
#output "nlb_ip" {
#  value = yandex_lb_network_load_balancer.web_nlb.listener[0].external_address_spec[0].address
#}
output "nlb_ip" {
  value = one([
    for l in yandex_lb_network_load_balancer.web_nlb.listener :
    one(l.external_address_spec[*].address)
  ])
}

###output "public_url" {
###  value = "https://${yandex_storage_bucket.my_bucket.id}.storage.yandexcloud.net/${yandex_storage_object.image_file.key}"
###}
