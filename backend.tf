terraform {
  required_version = ">= 1.5.0, < 2.0.0"

  # Backend settings are passed at init time:
  #   terraform init -backend-config=backend-dev.hcl
  backend "s3" {}
}
