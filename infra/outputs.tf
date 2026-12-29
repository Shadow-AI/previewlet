output "cloudfront_domain" {
  value = aws_cloudfront_distribution.previews_distro.domain_name
}

output "acm_domain_validations" {
  value = aws_acm_certificate.custom_domain.domain_validation_options
}

output "roles" {
  value     = { for name, role in aws_iam_role.deploy : name => role.arn }
  sensitive = true
}

output "bucket_name" {
  value = aws_s3_bucket.previews.bucket
}