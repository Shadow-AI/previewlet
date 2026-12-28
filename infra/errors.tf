# Shown when a preview, or a file in it, doesn't exist.
resource "aws_s3_object" "not_found" {
  bucket        = aws_s3_bucket.previews.id
  key           = "_errors/404.html"
  source        = "${path.module}/pages/404.html"
  source_hash   = filemd5("${path.module}/pages/404.html")
  content_type  = "text/html; charset=utf-8"
  cache_control = "no-cache"
}
