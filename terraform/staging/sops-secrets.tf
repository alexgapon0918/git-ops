# SOPS-encrypted secrets — decrypted at plan/apply time via external script
data "external" "sops_secrets" {
  program = ["${path.module}/sops-decrypt-file.sh", "${path.module}/secrets.enc.yaml"]
}

locals {
  sops_secrets = data.external.sops_secrets.result
}
