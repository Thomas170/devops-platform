data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "tfstate" {
  # Le nom d'un bucket doit être unique dans le monde entier
  bucket = "${data.aws_caller_identity.current.account_id}-tfstate-${var.region}"

  lifecycle {
    prevent_destroy = true # évite de supprimer le state par erreur
  }
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration {
    status = "Enabled" # garde l'historique du state
  }
}

# Risque accepté (Trivy AWS-0132) : SSE-S3 suffit ici. Bucket privé, versionné, accès limité
# au rôle de CI, pas de donnée sensible. Une clé KMS (environ 1 $/mois + droits IAM) se
# justifierait sur un compte de production.
#trivy:ignore:AWS-0132
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

module "github_oidc" {
  source = "../modules/github-oidc"

  github_owner     = "Thomas170"
  github_owner_id  = "64987340"
  github_repo      = "devops-platform"
  github_repo_id   = "1476516227"
  state_bucket_arn = aws_s3_bucket.tfstate.arn
}