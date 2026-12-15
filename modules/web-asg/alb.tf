# Projet sans nom de domaine : ALB public en HTTP seulement.
# En production : listener 443 avec un certificat ACM, et redirection 80 -> 443.
#trivy:ignore:AWS-0053
resource "aws_lb" "app" {
  name               = "${var.name}-web-alb"
  load_balancer_type = "application"
  internal           = false
  security_groups    = [aws_security_group.alb.id]
  subnets            = var.public_subnet_ids

  drop_invalid_header_fields = true
}

# La liste des instances de l'API, et comment vérifier leur santé
resource "aws_lb_target_group" "app" {
  name        = "${var.name}-web-tg"
  port        = var.app_port
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "instance"

  # Temps laissé aux requêtes en cours avant de retirer une instance (défaut : 300 s)
  deregistration_delay = 30

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

# Le guichet : écoute sur 80 et transfère (forward) vers le target group
#trivy:ignore:AWS-0054
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}
