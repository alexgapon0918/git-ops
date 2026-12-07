# www.team.goodloan.ai → 301 → https://team.goodloan.ai
#
# Purpose:
# After the GoDaddy → Route 53 NS flip (EXSTNGIMPL-197 Phase 1, 2026-04-29),
# `www.team.goodloan.ai` stops resolving on its own. The wildcard
# `*.goodloan.ai` matches a single label only (RFC 4592), so it does NOT
# cover two-label hosts like `www.team.goodloan.ai`. Previously this name
# was a GoDaddy-side 301-redirect to https://team.goodloan.ai. This file
# rebuilds that redirect AWS-natively so the hostname keeps working
# regardless of George's "drop or keep" decision on EXSTNGIMPL-197 audit Q2.
#
# Architecture decision — CloudFront Function (NOT S3 website endpoint):
#   The original plan called for an S3 bucket with website-redirect
#   configuration fronted by CloudFront. That approach requires public-read
#   on the bucket, which contradicts our "S3 public access blocked" baseline.
#   Instead, this file uses a CloudFront Function (viewer-request) that
#   emits the 301 directly. A noop S3 origin satisfies CloudFront's
#   "must declare an origin" requirement — the origin is never actually
#   fetched because the CFF returns a response at the viewer-request stage
#   before the origin is ever consulted.
#
# Cert scope note:
# The wildcard `*.goodloan.ai` cert (382250dc-…) does NOT cover
# www.team.goodloan.ai — verified via SAN inspection (RFC 6125 single-label
# wildcard rule). A dedicated single-name ACM cert is issued below.
#
# Refs: EXSTNGIMPL-197 ("Action 3 — Pre-build www.team.goodloan.ai redirect")
# Plan: /Users/andrewpanfilov/.claude/plans/analyse-and-plan-transition-purrfect-mist.md

# ─── CloudFront Function (viewer-request 301 emitter) ────────────────────────

resource "aws_cloudfront_function" "www_team_redirect" {
  name    = "www-team-goodloan-ai-redirect"
  runtime = "cloudfront-js-1.0"
  comment = "301 redirect www.team.goodloan.ai → https://team.goodloan.ai (EXSTNGIMPL-197)"
  publish = true
  code    = <<-EOT
    function handler(event) {
      var request = event.request;

      // Re-serialize querystring (CFF gives it as an object, not a raw string)
      var qs = '';
      var keys = Object.keys(request.querystring);
      if (keys.length > 0) {
        var parts = [];
        for (var i = 0; i < keys.length; i++) {
          var k = keys[i];
          var v = request.querystring[k];
          if (v.multiValue) {
            for (var j = 0; j < v.multiValue.length; j++) {
              parts.push(k + '=' + v.multiValue[j].value);
            }
          } else {
            parts.push(k + '=' + v.value);
          }
        }
        qs = '?' + parts.join('&');
      }

      var location = 'https://team.goodloan.ai' + request.uri + qs;

      return {
        statusCode: 301,
        statusDescription: 'Moved Permanently',
        headers: {
          'location': { value: location },
          'cache-control': { value: 'max-age=300' }
        }
      };
    }
  EOT
}

# ─── ACM cert for www.team.goodloan.ai (single-name, DNS-validated) ──────────

resource "aws_acm_certificate" "www_team" {
  domain_name       = "www.team.goodloan.ai"
  validation_method = "DNS"

  tags = {
    Name = "www.team.goodloan.ai"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "www_team_acm_validation" {
  for_each = {
    for dvo in aws_acm_certificate.www_team.domain_validation_options : dvo.domain_name => {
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
  zone_id         = local.goodloan_ai_zone_id
}

resource "aws_acm_certificate_validation" "www_team" {
  certificate_arn         = aws_acm_certificate.www_team.arn
  validation_record_fqdns = [for r in aws_route53_record.www_team_acm_validation : r.fqdn]

  # ACM DNS validation can take 5–30 minutes after the CNAME is published.
  # Explicit 30-min timeout prevents Atlantis-default mid-apply timeout.
  timeouts {
    create = "30m"
  }
}

# ─── CloudFront distribution (CFF-only; noop origin) ─────────────────────────

resource "aws_cloudfront_distribution" "www_team_redirect" {
  enabled         = true
  is_ipv6_enabled = true
  price_class     = "PriceClass_100"
  comment         = "301 redirect: www.team.goodloan.ai → https://team.goodloan.ai (EXSTNGIMPL-197)"
  aliases         = ["www.team.goodloan.ai"]

  # Noop S3 origin — CloudFront requires an origin to be declared, but the CFF
  # returns 301 at viewer-request before any origin fetch happens. Reuses the
  # existing prod hosting bucket purely to satisfy the schema.
  origin {
    origin_id   = "noop-s3-origin"
    domain_name = "goodloanaiwebappapp-20240524194442-hostingbucket-dev.s3.us-east-1.amazonaws.com"

    s3_origin_config {
      origin_access_identity = ""
    }
  }

  default_cache_behavior {
    target_origin_id       = "noop-s3-origin"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]

    # Short TTLs so a typo'd redirect target propagates fast.
    min_ttl     = 0
    default_ttl = 60
    max_ttl     = 300

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.www_team_redirect.arn
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.www_team.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }
}

# ─── Route 53 alias records (A + AAAA) ───────────────────────────────────────

resource "aws_route53_record" "www_team_alias_a" {
  zone_id = local.goodloan_ai_zone_id
  name    = "www.team.goodloan.ai"
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.www_team_redirect.domain_name
    zone_id                = aws_cloudfront_distribution.www_team_redirect.hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "www_team_alias_aaaa" {
  zone_id = local.goodloan_ai_zone_id
  name    = "www.team.goodloan.ai"
  type    = "AAAA"

  alias {
    name                   = aws_cloudfront_distribution.www_team_redirect.domain_name
    zone_id                = aws_cloudfront_distribution.www_team_redirect.hosted_zone_id
    evaluate_target_health = false
  }
}
