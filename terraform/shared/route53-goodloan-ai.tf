# Route 53 hosted zone + records for goodloan.ai (legacy stack)
#
# History:
# - Domain registered at GoDaddy (registrant: George Kartozia, expires 2027-11-15).
# - DNS migrated from GoDaddy → Route 53 on 2026-04-29 (EXSTNGIMPL-197).
# - Phase 1 (DNS): records imported via change-batch.json before being adopted here via
#   `import {}` blocks. Source of truth is now Terraform.
# - Phase 2 (registrar): NOT yet executed. Domain still registered at GoDaddy. When the
#   registrar transfer completes, add an `aws_route53domains_registered_domain` resource
#   for goodloan.ai (mirroring the gdln-app.com pattern in main.tf).
#
# Zone ID: Z01230593K9CBLDBTTAP0
# Nameservers (these go into GoDaddy "Cambiar servidores de nombres" at NS flip):
#   ns-1725.awsdns-23.co.uk
#   ns-1313.awsdns-36.org
#   ns-901.awsdns-48.net
#   ns-66.awsdns-08.com
#
# AWS resources referenced:
# - CloudFront distribution E230GTDTWOSOQ5 (d2puzi3gndyi8i.cloudfront.net) — apex/www/wildcard target
# - EB env goodloan-env5 ALB (awseb--AWSEB-iyXvkoiMELoA-1532828364.us-east-1.elb.amazonaws.com) — team.goodloan.ai target
# - SES identity goodloan.ai (us-east-1) — DKIM CNAMEs + MAIL FROM (mail.goodloan.ai)
# - ACM certs b18e1391-…/4dc6a760-… — validation CNAMEs needed for 13-month auto-renewal

# ─── Hosted zone ──────────────────────────────────────────────────────────────

resource "aws_route53_zone" "goodloan_ai" {
  name    = "goodloan.ai"
  comment = "Migrated from GoDaddy 2026-04-29 EXSTNGIMPL-197"
}

import {
  to = aws_route53_zone.goodloan_ai
  id = "Z01230593K9CBLDBTTAP0"
}

locals {
  goodloan_ai_zone_id = aws_route53_zone.goodloan_ai.zone_id

  # CloudFront distributions (looked up via data source for clarity / drift detection)
  goodloan_ai_cloudfront_dns     = "d2puzi3gndyi8i.cloudfront.net"
  goodloan_ai_cloudfront_zone_id = "Z2FDTNDATAQYW2" # CloudFront's well-known global hosted-zone ID

  # EB env goodloan-env5 ALB (us-east-1) — lowercase to match live R53 state
  # (the AWS provider's DiffSuppressFunc on alias.name normalizes case, but
  # writing the storage form keeps `terraform plan` visually clean).
  goodloan_ai_eb_alb_dns     = "awseb--awseb-iyxvkoimeloa-1532828364.us-east-1.elb.amazonaws.com"
  goodloan_ai_eb_alb_zone_id = "Z35SXDOTRQ7X7K" # us-east-1 ALB hosted-zone ID

  # Default TTL for records during cutover window. Bump to 3600 in a follow-up PR
  # once Phase 1 has soaked ~7 days.
  goodloan_ai_ttl = 300
}

# ─── Apex (goodloan.ai) ───────────────────────────────────────────────────────

resource "aws_route53_record" "goodloan_ai_apex_a" {
  zone_id = local.goodloan_ai_zone_id
  name    = "goodloan.ai"
  type    = "A"

  alias {
    name                   = local.goodloan_ai_cloudfront_dns
    zone_id                = local.goodloan_ai_cloudfront_zone_id
    evaluate_target_health = false
  }
}

import {
  to = aws_route53_record.goodloan_ai_apex_a
  id = "Z01230593K9CBLDBTTAP0_goodloan.ai_A"
}

resource "aws_route53_record" "goodloan_ai_apex_aaaa" {
  zone_id = local.goodloan_ai_zone_id
  name    = "goodloan.ai"
  type    = "AAAA"

  alias {
    name                   = local.goodloan_ai_cloudfront_dns
    zone_id                = local.goodloan_ai_cloudfront_zone_id
    evaluate_target_health = false
  }
}

import {
  to = aws_route53_record.goodloan_ai_apex_aaaa
  id = "Z01230593K9CBLDBTTAP0_goodloan.ai_AAAA"
}

# TODO(EXSTNGIMPL-197 Phase 2): Remove `include:secureserver.net` from the apex SPF
# below once `email.goodloan.ai` forwarding is migrated off GoDaddy. That include
# is GoDaddy's outbound mail relay — after Phase 2 transfer it becomes a dead
# include AND keeps GoDaddy IPs SPF-authorized to send as `goodloan.ai`. Track in
# the Phase 2 runbook section of docs/EXSTNGIMPL-197 plan.
resource "aws_route53_record" "goodloan_ai_apex_txt" {
  zone_id = local.goodloan_ai_zone_id
  name    = "goodloan.ai"
  type    = "TXT"
  ttl     = local.goodloan_ai_ttl

  records = [
    "apple-domain-verification=XbdxNEEYVdX03Htb",
    "google-site-verification=ancXOD68Ah7Ue-til7jpjDdZrLnRA9LzMswouYfmnbo",
    "NETORG16238285.onmicrosoft.com",
    "v=spf1 a:dispatch-us.ppe-hosted.com include:secureserver.net -all",
  ]
}

import {
  to = aws_route53_record.goodloan_ai_apex_txt
  id = "Z01230593K9CBLDBTTAP0_goodloan.ai_TXT"
}

resource "aws_route53_record" "goodloan_ai_apex_mx" {
  zone_id = local.goodloan_ai_zone_id
  name    = "goodloan.ai"
  type    = "MX"
  ttl     = local.goodloan_ai_ttl

  # Proofpoint Essentials (filter-only — forwards to MS365 or AWS WorkMail; pending confirmation)
  records = [
    "10 mx1-us1.ppe-hosted.com.",
    "20 mx2-us1.ppe-hosted.com.",
  ]
}

import {
  to = aws_route53_record.goodloan_ai_apex_mx
  id = "Z01230593K9CBLDBTTAP0_goodloan.ai_MX"
}

# ─── www, team — ALIAS records to AWS resources ───────────────────────────────

resource "aws_route53_record" "goodloan_ai_www_a" {
  zone_id = local.goodloan_ai_zone_id
  name    = "www.goodloan.ai"
  type    = "A"

  alias {
    name                   = local.goodloan_ai_cloudfront_dns
    zone_id                = local.goodloan_ai_cloudfront_zone_id
    evaluate_target_health = false
  }
}

import {
  to = aws_route53_record.goodloan_ai_www_a
  id = "Z01230593K9CBLDBTTAP0_www.goodloan.ai_A"
}

resource "aws_route53_record" "goodloan_ai_www_aaaa" {
  zone_id = local.goodloan_ai_zone_id
  name    = "www.goodloan.ai"
  type    = "AAAA"

  alias {
    name                   = local.goodloan_ai_cloudfront_dns
    zone_id                = local.goodloan_ai_cloudfront_zone_id
    evaluate_target_health = false
  }
}

import {
  to = aws_route53_record.goodloan_ai_www_aaaa
  id = "Z01230593K9CBLDBTTAP0_www.goodloan.ai_AAAA"
}

resource "aws_route53_record" "goodloan_ai_team_a" {
  zone_id = local.goodloan_ai_zone_id
  name    = "team.goodloan.ai"
  type    = "A"

  # Sales CRM (Django on Elastic Beanstalk goodloan-env5)
  alias {
    name                   = local.goodloan_ai_eb_alb_dns
    zone_id                = local.goodloan_ai_eb_alb_zone_id
    evaluate_target_health = true
  }
}

import {
  to = aws_route53_record.goodloan_ai_team_a
  id = "Z01230593K9CBLDBTTAP0_team.goodloan.ai_A"
}

# ─── Wildcard ─────────────────────────────────────────────────────────────────

resource "aws_route53_record" "goodloan_ai_wildcard_cname" {
  zone_id = local.goodloan_ai_zone_id
  # AWS Route 53 stores the wildcard literally as "\052" (octal). The TF AWS
  # provider doesn't auto-normalize "*" ↔ "\052" on import, so we write the
  # storage form here to keep terraform plan zero-diff.
  name = "\\052.goodloan.ai"
  type = "CNAME"
  ttl  = local.goodloan_ai_ttl
  # Trailing dot matters: R53 stores CNAME values exactly as written via the API.
  # change-batch.json submitted with trailing dot, so live state has it.
  records = ["${local.goodloan_ai_cloudfront_dns}."]
}

import {
  to = aws_route53_record.goodloan_ai_wildcard_cname
  id = "Z01230593K9CBLDBTTAP0_\\052.goodloan.ai_CNAME"
}

# ─── Third-party service CNAMEs (replicated verbatim from GoDaddy) ────────────

resource "aws_route53_record" "goodloan_ai_app_cname" {
  zone_id = local.goodloan_ai_zone_id
  name    = "app.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["whitelabel.ludicrous.cloud."]
}

import {
  to = aws_route53_record.goodloan_ai_app_cname
  id = "Z01230593K9CBLDBTTAP0_app.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_links_cname" {
  zone_id = local.goodloan_ai_zone_id
  name    = "links.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["brand.ludicrous.cloud."]
}

import {
  to = aws_route53_record.goodloan_ai_links_cname
  id = "Z01230593K9CBLDBTTAP0_links.goodloan.ai_CNAME"
}

# WARNING: targets GoDaddy email forwarding (emaildot.godaddy.com).
# Will go dark on Phase 2 registrar transfer to Route 53 Domains.
# Audit pending: confirm whether `email.goodloan.ai` has active mailboxes
# (EXSTNGIMPL-197 open question Q5). If yes, migrate provider before Phase 2.
resource "aws_route53_record" "goodloan_ai_email_cname" {
  zone_id = local.goodloan_ai_zone_id
  name    = "email.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["emaildot.godaddy.com."]
}

import {
  to = aws_route53_record.goodloan_ai_email_cname
  id = "Z01230593K9CBLDBTTAP0_email.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_email_mg_cname" {
  zone_id = local.goodloan_ai_zone_id
  name    = "email.mg.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["mailgun.org."]
}

import {
  to = aws_route53_record.goodloan_ai_email_mg_cname
  id = "Z01230593K9CBLDBTTAP0_email.mg.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_em954_cname" {
  zone_id = local.goodloan_ai_zone_id
  name    = "em954.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["u44439154.wl155.sendgrid.net."]
}

import {
  to = aws_route53_record.goodloan_ai_em954_cname
  id = "Z01230593K9CBLDBTTAP0_em954.goodloan.ai_CNAME"
}

# ─── Microsoft 365 / Lync legacy CNAMEs ───────────────────────────────────────
# autodiscover → MS365 (active). Below 5 (lyncdiscover/msoid/sip CNAMEs +
# 2 SRVs) all target *.online.lync.com which Microsoft retired mid-2025 and
# now resolve to black holes. Imported here to preserve byte-exact migration
# from GoDaddy; retire in a follow-up PR per
# https://goodloan.atlassian.net/browse/EXSTNGIMPL-210 (filed 2026-04-29).

resource "aws_route53_record" "goodloan_ai_autodiscover_cname" {
  zone_id = local.goodloan_ai_zone_id
  name    = "autodiscover.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["autodiscover.outlook.com."]
}

import {
  to = aws_route53_record.goodloan_ai_autodiscover_cname
  id = "Z01230593K9CBLDBTTAP0_autodiscover.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_lyncdiscover_cname" {
  zone_id = local.goodloan_ai_zone_id
  name    = "lyncdiscover.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["webdir.online.lync.com."]
}

import {
  to = aws_route53_record.goodloan_ai_lyncdiscover_cname
  id = "Z01230593K9CBLDBTTAP0_lyncdiscover.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_msoid_cname" {
  zone_id = local.goodloan_ai_zone_id
  name    = "msoid.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["clientconfig.microsoftonline-p.net."]
}

import {
  to = aws_route53_record.goodloan_ai_msoid_cname
  id = "Z01230593K9CBLDBTTAP0_msoid.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_sip_cname" {
  zone_id = local.goodloan_ai_zone_id
  name    = "sip.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["sipdir.online.lync.com."]
}

import {
  to = aws_route53_record.goodloan_ai_sip_cname
  id = "Z01230593K9CBLDBTTAP0_sip.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_sip_tls_srv" {
  zone_id = local.goodloan_ai_zone_id
  name    = "_sip._tls.goodloan.ai"
  type    = "SRV"
  ttl     = local.goodloan_ai_ttl
  records = ["100 1 443 sipdir.online.lync.com."]
}

import {
  to = aws_route53_record.goodloan_ai_sip_tls_srv
  id = "Z01230593K9CBLDBTTAP0__sip._tls.goodloan.ai_SRV"
}

resource "aws_route53_record" "goodloan_ai_sip_federationtls_srv" {
  zone_id = local.goodloan_ai_zone_id
  name    = "_sipfederationtls._tcp.goodloan.ai"
  type    = "SRV"
  ttl     = local.goodloan_ai_ttl
  records = ["100 1 5061 sipfed.online.lync.com."]
}

import {
  to = aws_route53_record.goodloan_ai_sip_federationtls_srv
  id = "Z01230593K9CBLDBTTAP0__sipfederationtls._tcp.goodloan.ai_SRV"
}

# ─── SendGrid DKIM ────────────────────────────────────────────────────────────

resource "aws_route53_record" "goodloan_ai_sendgrid_dkim_s1" {
  zone_id = local.goodloan_ai_zone_id
  name    = "s1._domainkey.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["s1.domainkey.u44439154.wl155.sendgrid.net."]
}

import {
  to = aws_route53_record.goodloan_ai_sendgrid_dkim_s1
  id = "Z01230593K9CBLDBTTAP0_s1._domainkey.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_sendgrid_dkim_s2" {
  zone_id = local.goodloan_ai_zone_id
  name    = "s2._domainkey.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["s2.domainkey.u44439154.wl155.sendgrid.net."]
}

import {
  to = aws_route53_record.goodloan_ai_sendgrid_dkim_s2
  id = "Z01230593K9CBLDBTTAP0_s2._domainkey.goodloan.ai_CNAME"
}

# ─── SES domain identity + DKIM CNAMEs (3 selectors) ──────────────────────────
# All three selectors are issued by AWS SES. The third (mdmjdab…) was misconfigured
# at GoDaddy (double-FQDN typo) — fixed in this Route 53 zone (correct record name).

resource "aws_route53_record" "goodloan_ai_ses_dkim_1" {
  zone_id = local.goodloan_ai_zone_id
  name    = "wzhhllaclvpk2iay2jaxam4mpigxsmpj._domainkey.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["wzhhllaclvpk2iay2jaxam4mpigxsmpj.dkim.amazonses.com."]
}

import {
  to = aws_route53_record.goodloan_ai_ses_dkim_1
  id = "Z01230593K9CBLDBTTAP0_wzhhllaclvpk2iay2jaxam4mpigxsmpj._domainkey.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_ses_dkim_2" {
  zone_id = local.goodloan_ai_zone_id
  name    = "q5vb4znnpbqwqmqjuidjyomxv6bywgbo._domainkey.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["q5vb4znnpbqwqmqjuidjyomxv6bywgbo.dkim.amazonses.com."]
}

import {
  to = aws_route53_record.goodloan_ai_ses_dkim_2
  id = "Z01230593K9CBLDBTTAP0_q5vb4znnpbqwqmqjuidjyomxv6bywgbo._domainkey.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_ses_dkim_3" {
  zone_id = local.goodloan_ai_zone_id
  name    = "mdmjdab53zkjxxnntpkfihvxcptqe3zh._domainkey.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["mdmjdab53zkjxxnntpkfihvxcptqe3zh.dkim.amazonses.com."]
}

import {
  to = aws_route53_record.goodloan_ai_ses_dkim_3
  id = "Z01230593K9CBLDBTTAP0_mdmjdab53zkjxxnntpkfihvxcptqe3zh._domainkey.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_amazonses_txt" {
  zone_id = local.goodloan_ai_zone_id
  name    = "_amazonses.goodloan.ai"
  type    = "TXT"
  ttl     = local.goodloan_ai_ttl
  records = ["4AU9r2ZcPpAwFMes2LWVCS/iFurm/FS6R8Yb21L0qW0="]
}

import {
  to = aws_route53_record.goodloan_ai_amazonses_txt
  id = "Z01230593K9CBLDBTTAP0__amazonses.goodloan.ai_TXT"
}

# ─── SES MAIL FROM (mail.goodloan.ai) ─────────────────────────────────────────
# Configured at SES but missing from GoDaddy — fixed here. After NS flip these go live
# and SES MailFromDomainStatus flips Failed → Success.

resource "aws_route53_record" "goodloan_ai_mail_mx" {
  zone_id = local.goodloan_ai_zone_id
  name    = "mail.goodloan.ai"
  type    = "MX"
  ttl     = local.goodloan_ai_ttl
  records = ["10 feedback-smtp.us-east-1.amazonses.com."]
}

import {
  to = aws_route53_record.goodloan_ai_mail_mx
  id = "Z01230593K9CBLDBTTAP0_mail.goodloan.ai_MX"
}

resource "aws_route53_record" "goodloan_ai_mail_txt" {
  zone_id = local.goodloan_ai_zone_id
  name    = "mail.goodloan.ai"
  type    = "TXT"
  ttl     = local.goodloan_ai_ttl
  records = ["v=spf1 include:amazonses.com ~all"]
}

import {
  to = aws_route53_record.goodloan_ai_mail_txt
  id = "Z01230593K9CBLDBTTAP0_mail.goodloan.ai_TXT"
}

# ─── ACM wildcard cert (idle reserve) ─────────────────────────────────────────
# Cert 382250dc-02cd-4a6d-b634-448169aac250 (`goodloan.ai` + `*.goodloan.ai`,
# ISSUED, expires 2027-02-26) is currently idle — InUseBy=[],
# RenewalEligibility=INELIGIBLE. Its DNS validation was satisfied externally and
# is not represented in this file. If the cert is ever re-issued, run:
#   aws acm describe-certificate --region us-east-1 \
#     --certificate-arn arn:aws:acm:us-east-1:281759638442:certificate/382250dc-02cd-4a6d-b634-448169aac250 \
#     --query 'Certificate.DomainValidationOptions[].[DomainName,ResourceRecord]'
# and add the returned validation CNAME(s) to this file.

# ─── ACM DNS-validation CNAMEs (REQUIRED for 13-month auto-renewal) ───────────
# Cert b18e1391-… (goodloan.ai + www) — InUse: CloudFront E230GTDTWOSOQ5
# Cert 4dc6a760-… (team.goodloan.ai)   — InUse: EB ALB

resource "aws_route53_record" "goodloan_ai_acm_validation_apex" {
  zone_id = local.goodloan_ai_zone_id
  name    = "_047d6838b9972d771be6623154434e92.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["_cdeddb7a56e7971264188c5acb7cbc71.mhbtsbpdnt.acm-validations.aws."]
}

import {
  to = aws_route53_record.goodloan_ai_acm_validation_apex
  id = "Z01230593K9CBLDBTTAP0__047d6838b9972d771be6623154434e92.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_acm_validation_www" {
  zone_id = local.goodloan_ai_zone_id
  name    = "_4ce5bb10d2069f826b1ca60c4b958c64.www.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["_7f7fa80ba37647f2d82fd77687c724c6.zfyfvmchrl.acm-validations.aws."]
}

import {
  to = aws_route53_record.goodloan_ai_acm_validation_www
  id = "Z01230593K9CBLDBTTAP0__4ce5bb10d2069f826b1ca60c4b958c64.www.goodloan.ai_CNAME"
}

resource "aws_route53_record" "goodloan_ai_acm_validation_team" {
  zone_id = local.goodloan_ai_zone_id
  name    = "_9a05955d73ffb69720465e66fdaf9c8a.team.goodloan.ai"
  type    = "CNAME"
  ttl     = local.goodloan_ai_ttl
  records = ["_f539d50f20a3344d8a873a2c5c17bb35.zfyfvmchrl.acm-validations.aws."]
}

import {
  to = aws_route53_record.goodloan_ai_acm_validation_team
  id = "Z01230593K9CBLDBTTAP0__9a05955d73ffb69720465e66fdaf9c8a.team.goodloan.ai_CNAME"
}

# ─── DMARC ────────────────────────────────────────────────────────────────────

resource "aws_route53_record" "goodloan_ai_dmarc" {
  zone_id = local.goodloan_ai_zone_id
  name    = "_dmarc.goodloan.ai"
  type    = "TXT"
  ttl     = local.goodloan_ai_ttl
  records = ["v=DMARC1;p=quarantine;pct=100;fo=1"]
}

import {
  to = aws_route53_record.goodloan_ai_dmarc
  id = "Z01230593K9CBLDBTTAP0__dmarc.goodloan.ai_TXT"
}

resource "aws_route53_record" "goodloan_ai_dmarc_em8351" {
  zone_id = local.goodloan_ai_zone_id
  name    = "_dmarc.em8351.goodloan.ai"
  type    = "TXT"
  ttl     = local.goodloan_ai_ttl
  records = ["v=DMARC1; p=none; pct=100;"]
}

import {
  to = aws_route53_record.goodloan_ai_dmarc_em8351
  id = "Z01230593K9CBLDBTTAP0__dmarc.em8351.goodloan.ai_TXT"
}

resource "aws_route53_record" "goodloan_ai_dmarc_em954" {
  zone_id = local.goodloan_ai_zone_id
  name    = "_dmarc.em954.goodloan.ai"
  type    = "TXT"
  ttl     = local.goodloan_ai_ttl
  records = ["v=DMARC1; p=none; pct=100;"]
}

import {
  to = aws_route53_record.goodloan_ai_dmarc_em954
  id = "Z01230593K9CBLDBTTAP0__dmarc.em954.goodloan.ai_TXT"
}

resource "aws_route53_record" "goodloan_ai_dmarc_mg" {
  zone_id = local.goodloan_ai_zone_id
  name    = "_dmarc.mg.goodloan.ai"
  type    = "TXT"
  ttl     = local.goodloan_ai_ttl
  records = ["v=DMARC1;p=none;"]
}

import {
  to = aws_route53_record.goodloan_ai_dmarc_mg
  id = "Z01230593K9CBLDBTTAP0__dmarc.mg.goodloan.ai_TXT"
}

# ─── SendGrid + Mailgun SPF / DKIM / MX ───────────────────────────────────────

resource "aws_route53_record" "goodloan_ai_em8351_txt" {
  zone_id = local.goodloan_ai_zone_id
  name    = "em8351.goodloan.ai"
  type    = "TXT"
  ttl     = local.goodloan_ai_ttl
  records = ["v=spf1 include:sendgrid.net ~all"]
}

import {
  to = aws_route53_record.goodloan_ai_em8351_txt
  id = "Z01230593K9CBLDBTTAP0_em8351.goodloan.ai_TXT"
}

resource "aws_route53_record" "goodloan_ai_mg_txt" {
  zone_id = local.goodloan_ai_zone_id
  name    = "mg.goodloan.ai"
  type    = "TXT"
  ttl     = local.goodloan_ai_ttl
  records = ["v=spf1 include:spf.leadconnectorhq.com include:mailgun.org ~all"]
}

import {
  to = aws_route53_record.goodloan_ai_mg_txt
  id = "Z01230593K9CBLDBTTAP0_mg.goodloan.ai_TXT"
}

# Public DKIM key — published in DNS by design, not a secret.
# DKIM uses asymmetric crypto: the public key is in DNS, the private key
# is held by Mailgun. Security scanners may flag long base64 in HCL — this
# comment is the canonical "yes, that's intentional" marker.
resource "aws_route53_record" "goodloan_ai_mailgun_dkim" {
  zone_id = local.goodloan_ai_zone_id
  name    = "k1._domainkey.mg.goodloan.ai"
  type    = "TXT"
  ttl     = local.goodloan_ai_ttl
  records = ["k=rsa; p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDU/dWUGn9WYvtjcnpP3EnCNtz4CqLvvGAmfb3qnAN3/h05/pHPwFsKIW8fqLxLAIMPG0bJxvea5Ixgg8MZHf+h3kkeZUKh7R0O/7eDdM8AIIQ4X0yNed18AaJOD4qaFyzDAzRMJoFeMAtG2vSdFcDr8fLS1xACuN1Qku2YuT76qwIDAQAB"]
}

import {
  to = aws_route53_record.goodloan_ai_mailgun_dkim
  id = "Z01230593K9CBLDBTTAP0_k1._domainkey.mg.goodloan.ai_TXT"
}

resource "aws_route53_record" "goodloan_ai_mg_mx" {
  zone_id = local.goodloan_ai_zone_id
  name    = "mg.goodloan.ai"
  type    = "MX"
  ttl     = local.goodloan_ai_ttl
  records = [
    "10 mxa.mailgun.org.",
    "10 mxb.mailgun.org.",
  ]
}

import {
  to = aws_route53_record.goodloan_ai_mg_mx
  id = "Z01230593K9CBLDBTTAP0_mg.goodloan.ai_MX"
}

# ─── Outputs ──────────────────────────────────────────────────────────────────

output "goodloan_ai_zone_id" {
  description = "Route 53 hosted zone ID for goodloan.ai"
  value       = aws_route53_zone.goodloan_ai.zone_id
}

output "goodloan_ai_nameservers" {
  description = "Route 53 nameservers for goodloan.ai (paste into GoDaddy 'Cambiar servidores de nombres' at NS flip)"
  value       = aws_route53_zone.goodloan_ai.name_servers
}
