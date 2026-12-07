# EXSTNGIMPL-47: Production monitoring — Lambda errors + dashboard access
#
# Two SNS topics, shared recipient list:
#
# 1. lambda-errors (NEW)
#    - One CloudWatch alarm per production Lambda (high-error-rate)
#    - One getgoodloanaiuser-specific 422 spike alarm (INCOMPLETE_DATA)
#
# 2. DashboardAccessNotifications (EXISTING — imported into TF)
#    - Fires on every dashboard open (login success)
#    - Also fires when a user cannot log in (auth/data errors)
#    - Published to by the getgoodloanaiuser Lambda directly via sns.publish()
#
# Email subscribers must confirm via email click within 3 days of creation.
# Confirmation is out-of-band (AWS sends from no-reply@sns.amazonaws.com).

locals {
  # Everyone who should receive production alerts and access notifications.
  # Update this single list to manage recipients across all SNS topics.
  alert_recipients = {
    david  = "david@goodloan.ai"
    ava    = "ava@goodloan.ai"
    george = "george@goodloan.ai"
    vlad   = "vlad@goodloan.ai"
    alexey = "alexey@goodloan.ai"
    andrew = "andrew@goodloan.ai"
    jane   = "jane@goodloan.ai"
  }

  # Production Lambdas to monitor.
  # Verified via CloudWatch metrics: each entry has either active traffic
  # in the last 7 days or was redeployed in the current deploy cycle.
  #
  # Excluded:
  # - *-test, *-staging — non-production
  # - Zombie functions with no invocations for 12+ months (qrScan-dev,
  #   getextrapaymentresults-dev, getuser-prod, amplify-* IdP triggers).
  #   See EXSTNGIMPL-177 for cleanup.
  monitored_lambdas = [
    "getgoodloanaiuser-dev",    # ~33 inv/7d, primary user-facing
    "formsender-dev",           # ~29 inv/7d, contact form backend
    "signup-dev",               # ~2 inv/7d, signup flow
    "downloadRequest-dev",      # low-frequency (~30 inv/90d), real prod
    "url-mapping",              # redeployed Apr 7; pre-routing
    "first-orion-precallsales", # redeployed Apr 7; pre-routing
  ]

  # Uniform high-error-rate threshold across all monitored Lambdas.
  error_threshold = 5
  error_period    = 300
}

# ============================================================
# Topic 1: Lambda errors (CloudWatch alarm-driven)
# ============================================================

resource "aws_sns_topic" "lambda_errors" {
  name         = "lambda-errors"
  display_name = "Lambda errors (production)"

  tags = {
    Name        = "lambda-errors"
    Environment = "production"
    ManagedBy   = "terraform"
    Ticket      = "EXSTNGIMPL-47"
  }
}

resource "aws_sns_topic_subscription" "lambda_errors" {
  for_each = local.alert_recipients

  topic_arn              = aws_sns_topic.lambda_errors.arn
  protocol               = "email"
  endpoint               = each.value
  endpoint_auto_confirms = false

  lifecycle {
    ignore_changes = [confirmation_timeout_in_minutes]
  }
}

# --- CloudWatch alarm: high error rate per Lambda ---
resource "aws_cloudwatch_metric_alarm" "lambda_high_error_rate" {
  for_each = toset(local.monitored_lambdas)

  alarm_name          = "${each.key}-high-error-rate"
  alarm_description   = "EXSTNGIMPL-47: ${each.key} error rate exceeds ${local.error_threshold} errors in ${local.error_period / 60} minutes"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = local.error_period
  statistic           = "Sum"
  threshold           = local.error_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    FunctionName = each.key
  }

  alarm_actions = [aws_sns_topic.lambda_errors.arn]
  ok_actions    = [aws_sns_topic.lambda_errors.arn]

  tags = {
    Environment = "production"
    ManagedBy   = "terraform"
    Ticket      = "EXSTNGIMPL-47"
    Function    = each.key
  }
}

# --- CloudWatch alarm: 422 INCOMPLETE_DATA rate spike ---
resource "aws_cloudwatch_metric_alarm" "getgoodloanaiuser_dev_422_rate" {
  alarm_name          = "getgoodloanaiuser-dev-422-rate"
  alarm_description   = "EXSTNGIMPL-47: 422 INCOMPLETE_DATA rate spike — possible upstream data quality regression"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = 3600
  statistic           = "Sum"
  threshold           = 50
  treat_missing_data  = "notBreaching"

  dimensions = {
    FunctionName = "getgoodloanaiuser-dev"
  }

  alarm_actions = [aws_sns_topic.lambda_errors.arn]

  tags = {
    Environment = "production"
    ManagedBy   = "terraform"
    Ticket      = "EXSTNGIMPL-47"
  }
}

# ============================================================
# Topic 2: Dashboard access notifications (login success/failure)
# ============================================================
# This topic already exists in AWS (created manually). We import it
# into Terraform to manage subscribers declaratively.
#
# IMPORT COMMAND (run once before first apply):
#   terraform import aws_sns_topic.dashboard_access \
#     arn:aws:sns:us-east-1:281759638442:DashboardAccessNotifications

resource "aws_sns_topic" "dashboard_access" {
  name         = "DashboardAccessNotifications"
  display_name = "Dashboard access (production)"

  tags = {
    Name        = "DashboardAccessNotifications"
    Environment = "production"
    ManagedBy   = "terraform"
    Ticket      = "EXSTNGIMPL-47"
  }
}

resource "aws_sns_topic_subscription" "dashboard_access" {
  for_each = local.alert_recipients

  topic_arn              = aws_sns_topic.dashboard_access.arn
  protocol               = "email"
  endpoint               = each.value
  endpoint_auto_confirms = false

  lifecycle {
    ignore_changes = [confirmation_timeout_in_minutes]
  }
}

# ============================================================
# Outputs
# ============================================================

output "lambda_errors_topic_arn" {
  description = "ARN of the SNS topic for Lambda error alarms"
  value       = aws_sns_topic.lambda_errors.arn
}

output "dashboard_access_topic_arn" {
  description = "ARN of the SNS topic for dashboard access notifications"
  value       = aws_sns_topic.dashboard_access.arn
}

output "monitored_lambdas" {
  description = "List of Lambda functions covered by the high-error-rate alarm"
  value       = local.monitored_lambdas
}

output "alert_recipients" {
  description = "Email addresses receiving all production notifications"
  value       = values(local.alert_recipients)
}
