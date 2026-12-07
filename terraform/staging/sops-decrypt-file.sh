#!/usr/bin/env bash
set -euo pipefail

# Decrypt a SOPS-encrypted file and output flat JSON to stdout.
# Used by Terraform external data source (requires map(string) output).
#
# Usage: ./sops-decrypt-file.sh <encrypted-file>

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <encrypted-file-path>" >&2
  exit 1
fi

FILE="$1"

if [[ ! -f "$FILE" ]]; then
  echo "Error: File not found: $FILE" >&2
  exit 1
fi

# Create temp directory for AWS credentials (avoids Go SDK caching issues)
TEMP_DIR=$(mktemp -d)
trap "rm -rf $TEMP_DIR" EXIT

# Resolve credentials - from profile if available, otherwise use current env
# Note: aws configure export-credentials and list-profiles are AWS CLI v2 only;
# use v1-compatible approach: aws configure get --profile <name> (returns empty if not set)
_profile_key="$(aws configure get aws_access_key_id --profile gdln-wr 2>/dev/null || true)"
if [[ -n "$_profile_key" ]]; then
  export AWS_ACCESS_KEY_ID="$_profile_key"
  export AWS_SECRET_ACCESS_KEY="$(aws configure get aws_secret_access_key --profile gdln-wr)"
  _session_token="$(aws configure get aws_session_token --profile gdln-wr 2>/dev/null || true)"
  [[ -n "$_session_token" ]] && export AWS_SESSION_TOKEN="$_session_token"
fi

# Write resolved credentials to temp file for SOPS
cat > "$TEMP_DIR/credentials" <<EOF
[default]
aws_access_key_id = ${AWS_ACCESS_KEY_ID}
aws_secret_access_key = ${AWS_SECRET_ACCESS_KEY}
$([ -n "${AWS_SESSION_TOKEN:-}" ] && echo "aws_session_token = ${AWS_SESSION_TOKEN}")
EOF
chmod 600 "$TEMP_DIR/credentials"

# Override AWS config for SOPS — use temp credentials, disable IMDS
export AWS_SHARED_CREDENTIALS_FILE="$TEMP_DIR/credentials"
export AWS_EC2_METADATA_DISABLED=true
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
unset AWS_PROFILE 2>/dev/null || true
unset AWS_ACCESS_KEY_ID 2>/dev/null || true
unset AWS_SECRET_ACCESS_KEY 2>/dev/null || true
unset AWS_SESSION_TOKEN 2>/dev/null || true

# Decrypt and coerce all values to strings (data "external" requires map(string))
sops decrypt --output-type json "$FILE" | jq 'map_values(tostring)'
