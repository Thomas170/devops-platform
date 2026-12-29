# Politiques gérées par AWS (on les lit, on ne les crée pas)
data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized" # cache long, compression gzip/brotli, respecte Cache-Control
}

# Pour l'API : aucun cache (réponses dynamiques), et tout transmettre sauf l'en-tête Host
# (la Function URL n'accepte que son propre nom de domaine).
data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_origin_request_policy" "all_viewer_except_host" {
  name = "Managed-AllViewerExceptHostHeader"
}

data "aws_cloudfront_response_headers_policy" "security" {
  name = "Managed-SecurityHeadersPolicy" # HSTS, X-Frame-Options, X-Content-Type-Options...
}

# OAC : l'identité avec laquelle CloudFront signe ses requêtes vers S3
resource "aws_cloudfront_origin_access_control" "site" {
  name                              = "${var.name}-portfolio-front"
  description                       = "Acces de CloudFront au bucket du front"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# Même principe pour la Lambda : CloudFront signe ses appels à la Function URL
resource "aws_cloudfront_origin_access_control" "api" {
  count = var.api_origin_domain == null ? 0 : 1

  name                              = "${var.name}-portfolio-api"
  description                       = "Acces de CloudFront a la Function URL de l API"
  origin_access_control_origin_type = "lambda"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# Pas de WAF (environ 5 $/mois minimum) : site statique sans formulaire ni donnée sensible.
# Certificat CloudFront par défaut (*.cloudfront.net) : AWS y impose sa propre politique TLS,
# minimum_protocol_version n'est réglable qu'avec un certificat ACM sur un domaine à soi.
#trivy:ignore:AWS-0011
#trivy:ignore:AWS-0013
resource "aws_cloudfront_distribution" "site" {
  enabled             = true
  comment             = "${var.name} - portfolio devops-platform"
  default_root_object = "index.html"
  is_ipv6_enabled     = true
  http_version        = "http2and3"
  price_class         = "PriceClass_100" # edges Europe + Amérique du Nord : les moins chers

  origin {
    origin_id                = "s3-site"
    domain_name              = aws_s3_bucket.site.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.site.id
  }

  # Origine de l'API (uniquement si une API est fournie)
  dynamic "origin" {
    for_each = var.api_origin_domain == null ? [] : [var.api_origin_domain]

    content {
      origin_id                = "lambda-api"
      domain_name              = origin.value
      origin_access_control_id = aws_cloudfront_origin_access_control.api[0].id

      custom_origin_config {
        http_port              = 80
        https_port             = 443
        origin_protocol_policy = "https-only"
        origin_ssl_protocols   = ["TLSv1.2"]
      }
    }
  }

  # /api/* -> Lambda, sans cache. Évalué AVANT le comportement par défaut.
  dynamic "ordered_cache_behavior" {
    for_each = var.api_origin_domain == null ? [] : [1]

    content {
      path_pattern               = "/api/*"
      target_origin_id           = "lambda-api"
      viewer_protocol_policy     = "redirect-to-https"
      allowed_methods            = ["GET", "HEAD", "OPTIONS"]
      cached_methods             = ["GET", "HEAD"]
      compress                   = true
      cache_policy_id            = data.aws_cloudfront_cache_policy.disabled.id
      origin_request_policy_id   = data.aws_cloudfront_origin_request_policy.all_viewer_except_host.id
      response_headers_policy_id = data.aws_cloudfront_response_headers_policy.security.id
    }
  }

  # Comportement par défaut : tout le site vient de S3, mis en cache sur les edges
  default_cache_behavior {
    target_origin_id           = "s3-site"
    viewer_protocol_policy     = "redirect-to-https" # http:// => https://
    allowed_methods            = ["GET", "HEAD"]
    cached_methods             = ["GET", "HEAD"]
    compress                   = true
    cache_policy_id            = data.aws_cloudfront_cache_policy.optimized.id
    response_headers_policy_id = data.aws_cloudfront_response_headers_policy.security.id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
