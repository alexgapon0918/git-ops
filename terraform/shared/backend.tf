# Shared resources backend configuration
# Manages cross-environment resources: ECR, KMS keys

terraform {
  backend "s3" {
    bucket         = "goodloan-terraform-state"
    key            = "shared/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "goodloan-terraform-locks"
    encrypt        = true
  }
}
