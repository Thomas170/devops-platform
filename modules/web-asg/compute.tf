# AMI Amazon Linux 2023 ARM la plus récente, publiée par AWS dans SSM Parameter Store.
# (insecure_value : la valeur n'est pas secrète, ça évite de la masquer dans le plan)
data "aws_ssm_parameter" "al2023_arm64" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

# La recette de chaque instance
resource "aws_launch_template" "app" {
  name_prefix   = "${var.name}-web-"
  image_id      = data.aws_ssm_parameter.al2023_arm64.insecure_value
  instance_type = var.instance_type

  vpc_security_group_ids = [aws_security_group.app.id]

  iam_instance_profile {
    arn = aws_iam_instance_profile.instance.arn
  }

  # IMDSv2 obligatoire (jeton de session) ; hop limit 1 : les conteneurs
  # ne peuvent pas lire les identifiants de l'instance.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Disque racine chiffré
  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = 8
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  user_data = base64encode(templatefile("${path.module}/user_data.sh.tftpl", {
    image    = var.image
    app_port = var.app_port
  }))

  # Les instances créées par l'ASG ne reçoivent pas les default_tags du provider
  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${var.name}-web" }
  }

  update_default_version = true
}

# Garde N instances en vie, réparties sur les AZ privées, inscrites dans le target group
resource "aws_autoscaling_group" "app" {
  name                = "${var.name}-web-asg"
  min_size            = var.min_size
  max_size            = var.max_size
  desired_capacity    = var.desired_capacity
  vpc_zone_identifier = var.private_subnet_ids
  target_group_arns   = [aws_lb_target_group.app.arn]

  # Remplace aussi les instances dont l'APPLI ne répond plus (pas seulement la VM)
  health_check_type = "ELB"
  # Laisse le temps au user_data (Docker + pull) avant de juger l'instance
  health_check_grace_period = 300

  launch_template {
    id      = aws_launch_template.app.id
    version = aws_launch_template.app.latest_version
  }

  # Nouvelle version du launch template => remplacement progressif, sans coupure
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
  }
}

# Scaling automatique : vise 50 % de CPU moyen sur le groupe
resource "aws_autoscaling_policy" "cpu" {
  name                   = "${var.name}-web-cpu-50"
  autoscaling_group_name = aws_autoscaling_group.app.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 50
  }
}
