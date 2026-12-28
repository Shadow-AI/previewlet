data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

resource "aws_cloudfront_origin_access_control" "previews_access_control" {
  name                              = "previews_access"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "previews_distro" {
  enabled = true
  origin {
    domain_name              = aws_s3_bucket.previews.bucket_regional_domain_name
    origin_id                = "previews-bucket"
    origin_access_control_id = aws_cloudfront_origin_access_control.previews_access_control.id
  }

  default_cache_behavior {
    allowed_methods            = ["GET", "HEAD"]
    cached_methods             = ["GET", "HEAD"]
    target_origin_id           = "previews-bucket"
    viewer_protocol_policy     = "redirect-to-https"
    cache_policy_id            = data.aws_cloudfront_cache_policy.disabled.id
    response_headers_policy_id = aws_cloudfront_response_headers_policy.noindex.id
    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.router.arn
    }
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

resource "aws_cloudfront_response_headers_policy" "noindex" {
  name = "noindex-policy"

  custom_headers_config {
    items {
      header   = "X-Robots-tag"
      override = true
      value    = "noindex"
    }
  }
}

resource "aws_cloudfront_function" "router" {
  code    = file("${path.module}/functions/router.js")
  name    = "previewlet_router"
  runtime = "cloudfront-js-2.0"
  publish = true
}