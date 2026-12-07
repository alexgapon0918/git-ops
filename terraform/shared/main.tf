# Shared resources configuration
# Creates cross-environment resources: ECR repositories, KMS keys, Route53

# Get current AWS account ID
data "aws_caller_identity" "current" {}

# ECR repositories (shared across environments)
module "ecr" {
  source = "../modules/ecr"
}

# Route53 hosted zone for gdln-app.com (created automatically by domain registration)
data "aws_route53_zone" "main" {
  name         = "gdln-app.com"
  private_zone = false
}

# Domain registration for gdln-app.com (manages contacts, auto-renew, privacy)
resource "aws_route53domains_registered_domain" "main" {
  domain_name = "gdln-app.com"
  auto_renew  = true

  admin_contact {
    first_name        = "Admin"
    last_name         = "GoodLoan"
    contact_type      = "COMPANY"
    organization_name = "GoodLoan.ai"
    address_line_1    = "30 E Padonia Rd Suite 303"
    city              = "Timonium"
    state             = "MD"
    country_code      = "US"
    zip_code          = "21093"
    phone_number      = "+1.2023812211"
    email             = "info@goodloan.ai"
  }

  registrant_contact {
    first_name        = "Admin"
    last_name         = "GoodLoan"
    contact_type      = "COMPANY"
    organization_name = "GoodLoan.ai"
    address_line_1    = "30 E Padonia Rd Suite 303"
    city              = "Timonium"
    state             = "MD"
    country_code      = "US"
    zip_code          = "21093"
    phone_number      = "+1.2023812211"
    email             = "info@goodloan.ai"
  }

  tech_contact {
    first_name        = "Admin"
    last_name         = "GoodLoan"
    contact_type      = "COMPANY"
    organization_name = "GoodLoan.ai"
    address_line_1    = "30 E Padonia Rd Suite 303"
    city              = "Timonium"
    state             = "MD"
    country_code      = "US"
    zip_code          = "21093"
    phone_number      = "+1.2023812211"
    email             = "info@goodloan.ai"
  }

  admin_privacy      = true
  registrant_privacy = true
  tech_privacy       = true
}

# ACM certificate for *.gdln-app.com
resource "aws_acm_certificate" "wildcard" {
  domain_name               = "gdln-app.com"
  subject_alternative_names = ["*.gdln-app.com"]
  validation_method         = "DNS"

  tags = {
    Name = "gdln-app.com-wildcard"
  }

  lifecycle {
    create_before_destroy = true
  }
}

# DNS validation records for ACM certificate
resource "aws_route53_record" "acm_validation" {
  for_each = {
    for dvo in aws_acm_certificate.wildcard.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  }

  allow_overwrite = true
  name            = each.value.name
  records         = [each.value.record]
  ttl             = 60
  type            = each.value.type
  zone_id         = data.aws_route53_zone.main.zone_id
}

# Wait for certificate validation
resource "aws_acm_certificate_validation" "wildcard" {
  certificate_arn         = aws_acm_certificate.wildcard.arn
  validation_record_fqdns = [for record in aws_route53_record.acm_validation : record.fqdn]
}

# KMS key for SOPS - Staging
resource "aws_kms_key" "sops_staging" {
  description             = "SOPS encryption key for staging secrets"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  tags = {
    Name        = "goodloan-staging-sops-key"
    Environment = "staging"
  }
}

resource "aws_kms_alias" "sops_staging" {
  name          = "alias/goodloan-staging-sops-key"
  target_key_id = aws_kms_key.sops_staging.key_id
}

# KMS key for SOPS - Production
resource "aws_kms_key" "sops_production" {
  description             = "SOPS encryption key for production secrets"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  tags = {
    Name        = "goodloan-production-sops-key"
    Environment = "production"
  }
}

resource "aws_kms_alias" "sops_production" {
  name          = "alias/goodloan-production-sops-key"
  target_key_id = aws_kms_key.sops_production.key_id
}

# Outputs
output "aws_account_id" {
  description = "AWS account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "backend_repository_url" {
  description = "Backend ECR repository URL"
  value       = module.ecr.backend_repository_url
}

output "calculations_repository_url" {
  description = "Calculations ECR repository URL"
  value       = module.ecr.calculations_repository_url
}

output "sops_staging_key_arn" {
  description = "SOPS staging KMS key ARN"
  value       = aws_kms_key.sops_staging.arn
}

output "sops_production_key_arn" {
  description = "SOPS production KMS key ARN"
  value       = aws_kms_key.sops_production.arn
}

output "route53_zone_id" {
  description = "Route53 zone ID for gdln-app.com"
  value       = data.aws_route53_zone.main.zone_id
}

output "route53_nameservers" {
  description = "Route53 nameservers"
  value       = data.aws_route53_zone.main.name_servers
}

output "acm_certificate_arn" {
  description = "ACM wildcard certificate ARN"
  value       = aws_acm_certificate.wildcard.arn
}
