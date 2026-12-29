environment          = "dev"
vpc_cidr             = "10.0.0.0/16"
azs                  = ["eu-west-3a", "eu-west-3b"]
public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24"]
private_subnet_cidrs = ["10.0.11.0/24", "10.0.12.0/24"]
# Front public permanent (S3 + CloudFront, quelques centimes par mois)
enable_static_site = true
enable_api_lambda  = true
