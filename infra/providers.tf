provider "aws" {
  region = var.aws_region
  default_tags {
    tags = {
      Project   = "previewlet"
      ManagedBy = "terraform"
    }
  }
}