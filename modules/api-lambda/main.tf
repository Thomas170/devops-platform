locals {
  function_name = "${var.name}-portfolio-api"
}

# --- Rôle d'exécution : ce que la Lambda a le droit de faire (ici : écrire ses logs) ---
data "aws_iam_policy_document" "lambda_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = local.function_name
  assume_role_policy = data.aws_iam_policy_document.lambda_trust.json
}

resource "aws_iam_role_policy_attachment" "logs" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Créé à l'avance pour fixer la rétention (sinon Lambda le crée, avec des logs gardés à vie)
resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = 14
}

# --- La fonction ---
resource "aws_lambda_function" "api" {
  function_name = local.function_name
  role          = aws_iam_role.lambda.arn
  runtime       = "python3.13"
  architectures = ["arm64"] # Graviton : moins cher que x86
  handler       = "lambda_handler.handler"
  filename      = var.package_path
  memory_size   = var.memory_size
  timeout       = var.timeout

  # Terraform crée la fonction ; le CODE se déploie ensuite avec make lambda-deploy.
  # Sans ça, chaque plan (CI, détection du drift) aurait besoin du zip, qui n'est pas commité.
  lifecycle {
    ignore_changes = [filename, source_code_hash]
  }

  depends_on = [aws_cloudwatch_log_group.lambda, aws_iam_role_policy_attachment.logs]
}

# URL HTTPS propre à la fonction, protégée par IAM : seul CloudFront (OAC) peut l'appeler
resource "aws_lambda_function_url" "api" {
  function_name      = aws_lambda_function.api.function_name
  authorization_type = "AWS_IAM"
}

# Autorise MA distribution CloudFront (et elle seule) à appeler la Function URL...
resource "aws_lambda_permission" "cloudfront_url" {
  statement_id           = "AllowCloudFrontFunctionUrl"
  action                 = "lambda:InvokeFunctionUrl"
  function_name          = aws_lambda_function.api.function_name
  principal              = "cloudfront.amazonaws.com"
  source_arn             = var.cloudfront_distribution_arn
  function_url_auth_type = "AWS_IAM"
}

# ...et à invoquer la fonction (exigé en plus pour les Function URL récentes)
resource "aws_lambda_permission" "cloudfront_invoke" {
  statement_id  = "AllowCloudFrontInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "cloudfront.amazonaws.com"
  source_arn    = var.cloudfront_distribution_arn
}
