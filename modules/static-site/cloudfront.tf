# Politiques gérées par AWS (on les lit, on ne les crée pas)
data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized" # cache long, compression gzip/brotli, respecte Cache-Control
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
