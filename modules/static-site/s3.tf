# Bucket PRIVÉ : seul CloudFront peut le lire (voir la bucket policy plus bas).
# bucket_prefix : AWS ajoute un suffixe unique (les noms de bucket sont uniques au monde).
resource "aws_s3_bucket" "site" {
  bucket_prefix = "${var.name}-portfolio-front-"
  # Le contenu est reconstruit depuis le dépôt Git : on peut vider le bucket au destroy.
  force_destroy = true
}

# Interdit toute ouverture publique, même par erreur (ACL ou policy publique)
resource "aws_s3_bucket_public_access_block" "site" {
  bucket                  = aws_s3_bucket.site.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Désactive les ACL : les droits passent uniquement par les policies IAM / bucket
resource "aws_s3_bucket_ownership_controls" "site" {
  bucket = aws_s3_bucket.site.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Chiffrement au repos SSE-S3. Pas de clé KMS : contenu public par nature (un site web).
#trivy:ignore:AWS-0132
resource "aws_s3_bucket_server_side_encryption_configuration" "site" {
  bucket = aws_s3_bucket.site.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Seule MA distribution CloudFront (via OAC) peut lire les objets
data "aws_iam_policy_document" "site" {
  statement {
    sid       = "AllowCloudFrontOAC"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.site.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.site.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "site" {
  bucket = aws_s3_bucket.site.id
  policy = data.aws_iam_policy_document.site.json

  depends_on = [aws_s3_bucket_public_access_block.site]
}

# --- Fichiers du site ---
locals {
  content_types = {
    html = "text/html; charset=utf-8"
    css  = "text/css; charset=utf-8"
    js   = "application/javascript"
    svg  = "image/svg+xml"
    png  = "image/png"
    ico  = "image/x-icon"
  }
  site_files = fileset(var.source_dir, "**/*.{html,css,js,svg,png,ico}")
}

resource "aws_s3_object" "site" {
  for_each = local.site_files

  bucket        = aws_s3_bucket.site.id
  key           = each.value
  source        = "${var.source_dir}/${each.value}"
  etag          = filemd5("${var.source_dir}/${each.value}") # fichier modifié => nouvel upload
  content_type  = local.content_types[reverse(split(".", each.value))[0]]
  cache_control = "public, max-age=${var.html_cache_seconds}"
}
