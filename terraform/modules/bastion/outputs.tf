# Bastion module outputs

output "instance_id" {
  description = "Bastion instance ID"
  value       = aws_instance.bastion.id
}

output "public_ip" {
  description = "Bastion public IP"
  value       = aws_instance.bastion.public_ip
}

output "dns_name" {
  description = "Bastion DNS name"
  value       = aws_route53_record.bastion.fqdn
}

output "security_group_id" {
  description = "Bastion security group ID"
  value       = aws_security_group.bastion.id
}

output "vpn_user" {
  description = "VPN username"
  value       = "vpnuser"
}

output "vpn_pass_secret_arn" {
  description = "VPN password secret ARN"
  value       = aws_secretsmanager_secret.vpn_pass.arn
}

output "ipsec_psk_secret_arn" {
  description = "IPSec PSK secret ARN"
  value       = aws_secretsmanager_secret.ipsec_psk.arn
}

output "ssh_key_secret_arn" {
  description = "SSH private key secret ARN"
  value       = aws_secretsmanager_secret.bastion_pk.arn
}
