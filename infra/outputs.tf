output "cloudfront_domain" {
  value = aws_cloudfront_distribution.previews_distro.domain_name
}

output "acm_domain_validations" {
  value = aws_acm_certificate.custom_domain.domain_validation_options
}