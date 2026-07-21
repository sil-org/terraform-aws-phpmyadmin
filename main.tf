/*
 * Create target group for ALB
 */
resource "aws_alb_target_group" "phpmyadmin" {
  name = replace(
    "tg-pma-${var.app_name}-${var.app_env}",
    "/(.{0,32})(.*)/",
    "$1",
  )
  port                 = 80
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  deregistration_delay = 30

  stickiness {
    type = "lb_cookie"
  }
}

/*
 * Create listener rule for hostname routing to new target group
 */
resource "aws_alb_listener_rule" "phpmyadmin" {
  listener_arn = var.alb_https_listener_arn
  priority     = var.alb_listener_priority

  action {
    type             = "forward"
    target_group_arn = aws_alb_target_group.phpmyadmin.arn
  }

  condition {
    host_header {
      values = ["${var.subdomain}.${var.cloudflare_domain}"]
    }
  }

  lifecycle {
    replace_triggered_by = [aws_alb_target_group.phpmyadmin]
  }
}

module "ecsservice" {
  source  = "sil-org/ecs-service/aws"
  version = "~> 1.0"

  cluster_id         = var.ecs_cluster_id
  service_name       = "pma-${var.app_name}"
  service_env        = var.app_env
  container_def_json = jsonencode(local.task_def)
  desired_count      = var.enable ? 1 : 0
  ecsServiceRole_arn = var.ecsServiceRole_arn

  load_balancer = [{
    target_group_arn = aws_alb_target_group.phpmyadmin.arn
    container_name   = "phpMyAdmin"
    container_port   = 80
  }]
}


/*
 * Create Cloudflare DNS record
*/
resource "cloudflare_dns_record" "pmadns" {
  count = var.enable ? 1 : 0

  zone_id = data.cloudflare_zone.domain.id
  name    = var.subdomain
  content = var.alb_dns_name
  type    = "CNAME"
  proxied = true
  ttl     = 1
}

moved {
  from = cloudflare_record.pmadns
  to   = cloudflare_dns_record.pmadns
}

data "cloudflare_zone" "domain" {
  filter = {
    name = var.cloudflare_domain
  }
}

locals {
  task_def = [{
    cpu    = tonumber(var.cpu)
    memory = tonumber(var.memory)
    image  = "phpmyadmin/phpmyadmin:latest"
    name   = "phpMyAdmin"
    portMappings = [
      {
        containerPort = 80
      },
    ],
    environment = [
      {
        name  = "PMA_HOST"
        value = var.rds_address
      },
      {
        name  = "PMA_ABSOLUTE_URI"
        value = "https://${var.subdomain}.${var.cloudflare_domain}/"
      },
      {
        name  = "MAX_EXECUTION_TIME"
        value = var.max_execution_time
      },
      {
        name  = "MEMORY_LIMIT"
        value = var.memory_limit
      },
      {
        name  = "PMA_SSL"
        value = var.pma_ssl
      },
      {
        name  = "PMA_SSL_CA_BASE64"
        value = var.pma_ssl_ca_base64
      },
      {
        name  = "UPLOAD_LIMIT"
        value = var.upload_limit
      },
    ]
  }]
}
