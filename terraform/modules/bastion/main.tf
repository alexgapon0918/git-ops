# Bastion module - L2TP/IPSec VPN server following SiraSight pattern
# Provides secure VPN access to private resources

# Generate SSH key pair
resource "tls_private_key" "bastion" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "aws_key_pair" "bastion" {
  key_name   = "${var.name_prefix}-bastion-pk"
  public_key = tls_private_key.bastion.public_key_openssh

  tags = {
    Name        = "${var.name_prefix}-bastion-key"
    Environment = var.environment
  }
}

# Store SSH private key in Secrets Manager
resource "aws_secretsmanager_secret" "bastion_pk" {
  name                    = "${var.environment}/bastion-pk"
  recovery_window_in_days = 0

  tags = {
    Name        = "${var.environment} bastion private key"
    Environment = var.environment
  }
}

resource "aws_secretsmanager_secret_version" "bastion_pk" {
  secret_id     = aws_secretsmanager_secret.bastion_pk.id
  secret_string = tls_private_key.bastion.private_key_pem
}

# Generate IPSec PSK
resource "random_password" "ipsec_psk" {
  length  = 32
  special = true
}

resource "aws_secretsmanager_secret" "ipsec_psk" {
  name                    = "${var.environment}/vpn-ipsec-secret"
  recovery_window_in_days = 0

  tags = {
    Name        = "${var.environment} IPSec PSK"
    Environment = var.environment
  }
}

resource "aws_secretsmanager_secret_version" "ipsec_psk" {
  secret_id     = aws_secretsmanager_secret.ipsec_psk.id
  secret_string = random_password.ipsec_psk.result
}

# Generate VPN password
resource "random_password" "vpn_pass" {
  length  = 16
  special = false
}

resource "aws_secretsmanager_secret" "vpn_pass" {
  name                    = "${var.environment}/vpn-pass"
  recovery_window_in_days = 0

  tags = {
    Name        = "${var.environment} VPN password"
    Environment = var.environment
  }
}

resource "aws_secretsmanager_secret_version" "vpn_pass" {
  secret_id     = aws_secretsmanager_secret.vpn_pass.id
  secret_string = random_password.vpn_pass.result
}

# Get latest Amazon Linux 2 AMI
data "aws_ami" "amazon_linux_2" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Security group for bastion
resource "aws_security_group" "bastion" {
  name        = "${var.name_prefix}-bastion-sg"
  description = "Bastion VPN server - L2TP/IPSec ports"
  vpc_id      = var.vpc_id

  # IKE/ISAKMP
  ingress {
    description = "IKE/ISAKMP"
    from_port   = 500
    to_port     = 500
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # IPSec NAT-T
  ingress {
    description = "IPSec NAT-T"
    from_port   = 4500
    to_port     = 4500
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # L2TP
  ingress {
    description = "L2TP"
    from_port   = 1701
    to_port     = 1701
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # SSH for emergency access (restrict to known IPs in production)
  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = var.ssh_allowed_cidrs
  }

  # All outbound
  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.name_prefix}-bastion-sg"
    Environment = var.environment
  }

  lifecycle {
    create_before_destroy = true
  }
}

# Bastion instance
resource "aws_instance" "bastion" {
  ami           = data.aws_ami.amazon_linux_2.id
  instance_type = "t3.micro"

  # Public subnet - bastion IS the VPN entry point
  associate_public_ip_address = true
  subnet_id                   = var.public_subnets[0]
  vpc_security_group_ids      = [aws_security_group.bastion.id]
  key_name                    = aws_key_pair.bastion.key_name

  # Required for VPN gateway: allows forwarding VPN client traffic (10.0.5.0/24)
  # to VPC resources without NAT, preserving client source IPs for security groups
  source_dest_check = false

  root_block_device {
    volume_size = 20
    encrypted   = true
  }

  user_data = templatefile("${path.module}/scripts/bastion.sh", {
    IPSEC_PSK    = random_password.ipsec_psk.result
    VPN_PASSWORD = random_password.vpn_pass.result
    VPC_CIDR     = var.vpc_cidr
  })

  # Force instance replacement when user_data changes (VPN config updates)
  user_data_replace_on_change = true

  tags = {
    Name        = "${var.name_prefix}-bastion"
    Environment = var.environment
  }
}

# VPC routes for VPN client traffic (10.0.5.0/24)
# Routes VPN client traffic through the bastion so private resources
# (RDS, OpenSearch) can see the original VPN client source IPs
resource "aws_route" "vpn_clients" {
  count                  = length(var.private_route_table_ids)
  route_table_id         = var.private_route_table_ids[count.index]
  destination_cidr_block = "10.0.5.0/24"
  network_interface_id   = aws_instance.bastion.primary_network_interface_id
}

# DNS record for bastion
resource "aws_route53_record" "bastion" {
  zone_id = var.dns_zone_id
  name    = "${var.dns_prefix}bastion.${var.domain_name}"
  type    = "A"
  ttl     = 300
  records = [aws_instance.bastion.public_ip]
}
