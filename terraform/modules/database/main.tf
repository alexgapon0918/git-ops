# Database module - creates NEW RDS PostgreSQL instances
# IMPORTANT: Does NOT touch existing RDS - creates completely new instances

# Generate database password
resource "random_password" "db_password" {
  length  = 32
  special = false
}

# Store password in Secrets Manager
resource "aws_secretsmanager_secret" "db_password" {
  name                    = "${var.environment}/rds-password"
  recovery_window_in_days = 0

  tags = {
    Name        = "${var.environment} RDS password"
    Environment = var.environment
  }
}

resource "aws_secretsmanager_secret_version" "db_password" {
  secret_id     = aws_secretsmanager_secret.db_password.id
  secret_string = random_password.db_password.result
}

# DB Subnet Group
resource "aws_db_subnet_group" "main" {
  name       = "${var.name_prefix}-db-subnet-group"
  subnet_ids = var.private_subnet_ids

  tags = {
    Name        = "${var.name_prefix}-db-subnet-group"
    Environment = var.environment
  }
}

# RDS Security Group
resource "aws_security_group" "rds" {
  name        = "${var.name_prefix}-rds-sg"
  description = "RDS - private access only"
  vpc_id      = var.vpc_id

  # From ECS tasks
  ingress {
    description     = "PostgreSQL from ECS"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [var.ecs_security_group_id]
  }

  # From VPN clients
  ingress {
    description = "PostgreSQL from VPN"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [var.vpn_cidr]
  }

  tags = {
    Name        = "${var.name_prefix}-rds-sg"
    Environment = var.environment
  }

  lifecycle {
    create_before_destroy = true
  }
}

# RDS Parameter Group
resource "aws_db_parameter_group" "main" {
  name        = "${var.name_prefix}-pg18"
  family      = "postgres18"
  description = "PostgreSQL 18 parameter group for ${var.environment} (pgaudit + TLS)"

  parameter {
    name  = "log_statement"
    value = "all"
  }

  parameter {
    name  = "log_min_duration_statement"
    value = "1000" # Log queries > 1s
  }

  # pgaudit for SOC 2 audit trail (EXSTNGIMPL-165)
  parameter {
    name         = "shared_preload_libraries"
    value        = "pgaudit"
    apply_method = "pending-reboot"
  }

  parameter {
    name  = "pgaudit.log"
    value = "ddl,write"
  }

  # Enforce TLS for all connections (EXSTNGIMPL-165)
  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }

  tags = {
    Name        = "${var.name_prefix}-pg18"
    Environment = var.environment
  }
}

# Sales Database (primary business data)
resource "aws_db_instance" "sales" {
  identifier = "${var.name_prefix}-rds-sales"

  engine         = "postgres"
  engine_version = "18"
  instance_class = var.environment == "production" ? "db.t3.small" : "db.m7i.large"

  allocated_storage     = 20
  max_allocated_storage = 100
  storage_type          = "gp3"
  storage_encrypted     = true

  db_name  = "sales"
  username = "goodloan_admin"
  password = random_password.db_password.result

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  parameter_group_name   = aws_db_parameter_group.main.name

  multi_az                  = var.environment == "production"
  publicly_accessible       = false
  deletion_protection       = var.environment == "production"
  skip_final_snapshot       = var.environment != "production"
  final_snapshot_identifier = var.environment == "production" ? "${var.name_prefix}-sales-final" : null

  backup_retention_period = var.environment == "production" ? 7 : 1
  backup_window           = "03:00-04:00"
  maintenance_window      = "Mon:04:00-Mon:05:00"

  performance_insights_enabled = var.environment == "production"

  tags = {
    Name        = "${var.name_prefix}-rds-sales"
    Environment = var.environment
    Purpose     = "ECS-migration"
  }
}

# Auth Database (user authentication)
resource "aws_db_instance" "auth" {
  identifier = "${var.name_prefix}-rds-auth"

  engine         = "postgres"
  engine_version = "18"
  instance_class = var.environment == "production" ? "db.t3.small" : "db.t3.micro"

  allocated_storage     = 20
  max_allocated_storage = 100
  storage_type          = "gp3"
  storage_encrypted     = true

  db_name  = "auth"
  username = "goodloan_admin"
  password = random_password.db_password.result

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  parameter_group_name   = aws_db_parameter_group.main.name

  multi_az                  = var.environment == "production"
  publicly_accessible       = false
  deletion_protection       = var.environment == "production"
  skip_final_snapshot       = var.environment != "production"
  final_snapshot_identifier = var.environment == "production" ? "${var.name_prefix}-auth-final" : null

  backup_retention_period = var.environment == "production" ? 7 : 1
  backup_window           = "03:00-04:00"
  maintenance_window      = "Mon:04:00-Mon:05:00"

  performance_insights_enabled = var.environment == "production"

  tags = {
    Name        = "${var.name_prefix}-rds-auth"
    Environment = var.environment
    Purpose     = "ECS-migration"
  }
}
