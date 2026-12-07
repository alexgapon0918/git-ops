# Staging environment backend configuration
# State stored in S3 with DynamoDB locking

terraform {
  backend "s3" {
    bucket         = "goodloan-terraform-state"
    key            = "staging/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "goodloan-terraform-locks"
    encrypt        = true
  }
}
