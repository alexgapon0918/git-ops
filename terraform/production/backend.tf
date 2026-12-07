# Production environment backend configuration
# State stored in S3 with DynamoDB locking

terraform {
  backend "s3" {
    bucket         = "goodloan-terraform-state"
    key            = "production/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "goodloan-terraform-locks"
    encrypt        = true
  }
}
