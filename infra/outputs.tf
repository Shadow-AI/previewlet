output "cloudfront_domain" {
  value = aws_cloudfront_distribution.previews_distro.domain_name
}