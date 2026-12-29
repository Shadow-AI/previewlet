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

  # S3 answers 403, not 404, for a missing file, because CloudFront can't list the bucket.
  custom_error_response {
    error_code            = 403
    response_code         = 404
    response_page_path    = "/${aws_s3_object.not_found.key}"
    error_caching_min_ttl = 0
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.validate.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }
  aliases = ["*.${var.domain}"]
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
  code    = <<-EOT
const SPA_REPOS = ${jsonencode([for name, attr in var.applied_repos : name if attr.spa])};
${file("${path.module}/functions/router.js")}
EOT
  name    = "previewlet_router"
  runtime = "cloudfront-js-2.0"
  publish = true
}

resource "aws_acm_certificate" "custom_domain" {
  domain_name       = "*.${var.domain}"
  validation_method = "DNS"
  region            = "us-east-1"

  # CloudFront can't lose its certificate, so make the new one first.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_acm_certificate_validation" "validate" {
  certificate_arn = aws_acm_certificate.custom_domain.arn
  region          = "us-east-1"
}
