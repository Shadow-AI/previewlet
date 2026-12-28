resource "aws_s3_bucket" "previews" {
  bucket_prefix = "previewlet-"
}

resource "aws_s3_bucket_public_access_block" "previews_public_block" {
  bucket                  = aws_s3_bucket.previews.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "previews_retention" {
  bucket = aws_s3_bucket.previews.id
  dynamic "rule" {
    for_each = var.applied_repos
    content {
      id     = rule.key # repo name
      status = "Enabled"
      filter {
        prefix = "${rule.key}/pr-"
      }
      expiration {
        days = rule.value["expiry_days"]
      }
    }
  }
}