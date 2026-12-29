module "vpc" {
  source = "../modules/vpc"

  name                 = var.environment
  cidr_block           = var.vpc_cidr
  azs                  = var.azs
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  enable_nat_gateway   = var.enable_nat_gateway
}
# Démo EC2 : ALB + Auto Scaling Group. Désactivée par défaut (ALB facturé à l'heure).
module "web" {
  source = "../modules/web-asg"
  count  = var.enable_web_demo ? 1 : 0

  name               = var.environment
  vpc_id             = module.vpc.vpc_id
  public_subnet_ids  = module.vpc.public_subnet_ids
  private_subnet_ids = module.vpc.private_subnet_ids
  image              = var.web_image
}

# Front statique : S3 privé + CloudFront (HTTPS). Quasi gratuit : allumé en permanence en dev.
module "static_site" {
  source = "../modules/static-site"
  count  = var.enable_static_site ? 1 : 0

  name              = var.environment
  source_dir        = "${path.module}/../app/front"
  api_origin_domain = var.enable_api_lambda ? module.api_lambda[0].function_url_domain : null
}

# API en Lambda, servie par CloudFront sous /api/*. Paquet créé par make lambda-package.
module "api_lambda" {
  source = "../modules/api-lambda"
  count  = var.enable_api_lambda ? 1 : 0

  name                        = var.environment
  package_path                = "${path.module}/../build/lambda.zip"
  cloudfront_distribution_arn = module.static_site[0].distribution_arn
}
