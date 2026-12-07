# =============================================================================
# IAM Policy Attachments: Scoped policies for Phase 5.1 (EXSTNGIMPL-161)
# =============================================================================
# Attaches CloudTrail-based scoped policies ALONGSIDE existing AdminAccess.
# This is ADDITIVE ONLY -- AdminAccess is NOT removed in this step.
# The scoped policies establish a shadow baseline for Phase 5.2 comparison.
#
# After the 2-week shadow period (Phase 5.2), AdminAccess will be revoked
# in a separate PR (Phase 5.4).
# =============================================================================

# --- Data sources for existing IAM users ---
# These users already exist in AWS; we reference them, not create them.

data "aws_iam_user" "alex_gaponov" {
  user_name = "alex-gaponov"
}

data "aws_iam_user" "vladimir" {
  user_name = "vladimir"
}

data "aws_iam_user" "jane" {
  user_name = "jane"
}

data "aws_iam_user" "george_admin" {
  user_name = "GeorgeAdmin"
}

data "aws_iam_user" "zaur" {
  user_name = "Zaur"
}

# --- Scoped policy attachments (additive -- AdminAccess remains) ---

resource "aws_iam_user_policy_attachment" "alex_gaponov_scoped" {
  user       = data.aws_iam_user.alex_gaponov.user_name
  policy_arn = aws_iam_policy.user_alex_gaponov_scoped.arn
}

resource "aws_iam_user_policy_attachment" "vladimir_scoped" {
  user       = data.aws_iam_user.vladimir.user_name
  policy_arn = aws_iam_policy.user_vladimir_scoped.arn
}

resource "aws_iam_user_policy_attachment" "jane_scoped" {
  user       = data.aws_iam_user.jane.user_name
  policy_arn = aws_iam_policy.user_jane_scoped.arn
}

resource "aws_iam_user_policy_attachment" "george_admin_scoped" {
  user       = data.aws_iam_user.george_admin.user_name
  policy_arn = aws_iam_policy.user_george_admin_scoped.arn
}

resource "aws_iam_user_policy_attachment" "zaur_scoped" {
  user       = data.aws_iam_user.zaur.user_name
  policy_arn = aws_iam_policy.user_zaur_scoped.arn
}
