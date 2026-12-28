
terraform {
  required_providers {
    aws    = { source = "hashicorp/aws", version = "~> 6.0" }
    random = { source = "hashicorp/random", version = "~> 3.0" }
  }
}

provider "aws" {
  region = "us-east-1"
}

variable "admin_password" {
  type      = string
  sensitive = true
}

variable "github_sub_prefix" { type = string }
variable "my_ip_cidr" { type = string }

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

resource "aws_ecr_repository" "app" {
  for_each     = toset(["frontend", "backend"])
  name         = "mern-${each.key}"
  force_delete = true

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "random_password" "jwt" {
  length  = 48
  special = false
}

resource "aws_ssm_parameter" "secret" {
  for_each = toset(["jwt", "admin"])
  name     = "/mern/${each.key}"
  type     = "SecureString"
  value    = each.key == "jwt" ? random_password.jwt.result : var.admin_password

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/mern"
  retention_in_days = 7
}

resource "aws_iam_role" "exec" {
  name = "mern-exec"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRole"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "exec" {
  role       = aws_iam_role.exec.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "secrets" {
  role = aws_iam_role.exec.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "ssm:GetParameters"
      Resource = [for p in aws_ssm_parameter.secret : p.arn]
    }]
  })
}

locals {
  logs = {
    logDriver = "awslogs"
    options = {
      awslogs-group         = aws_cloudwatch_log_group.app.name
      awslogs-region        = "us-east-1"
      awslogs-stream-prefix = "app"
    }
  }
}

resource "aws_ecs_cluster" "app" {
  name = "mern"
}

resource "aws_ecs_task_definition" "app" {
  family                   = "mern"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 512
  memory                   = 1024
  execution_role_arn       = aws_iam_role.exec.arn

  container_definitions = jsonencode([
    {
      name             = "mongo"
      image            = "public.ecr.aws/docker/library/mongo:7"
      command          = ["mongod", "--wiredTigerCacheSizeGB", "0.25", "--bind_ip", "127.0.0.1"]
      logConfiguration = local.logs
    },
    {
      name  = "backend"
      image = "${aws_ecr_repository.app["backend"].repository_url}:latest"

      environment = [
        { name = "MONGO_URL", value = "mongodb://localhost:27017/app" },
        { name = "ADMIN_USER", value = "admin" }
      ]

      secrets = [
        { name = "JWT_SECRET", valueFrom = aws_ssm_parameter.secret["jwt"].arn },
        { name = "ADMIN_PASSWORD", valueFrom = aws_ssm_parameter.secret["admin"].arn }
      ]

      logConfiguration = local.logs
    },
    {
      name  = "frontend"
      image = "${aws_ecr_repository.app["frontend"].repository_url}:latest"

      environment = [
        { name = "BACKEND_URL", value = "http://localhost:5000" }
      ]

      portMappings     = [{ containerPort = 80 }]
      logConfiguration = local.logs
    }
  ])
}

resource "aws_security_group" "app" {
  name   = "mern"
  vpc_id = data.aws_vpc.default.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_ecs_service" "app" {
  name            = "mern"
  cluster         = aws_ecs_cluster.app.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = data.aws_subnets.default.ids
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = true
  }

  depends_on = [
    aws_iam_role_policy.secrets,
    aws_iam_role_policy_attachment.exec
  ]
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "github" {
  name = "mern-github-deploy"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRoleWithWebIdentity"
      Principal = {
        Federated = aws_iam_openid_connect_provider.github.arn
      }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "${var.github_sub_prefix}:ref:refs/heads/main"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "github" {
  role = aws_iam_role.github.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Resource = [for r in aws_ecr_repository.app : r.arn]
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:BatchGetImage"
        ]
      },
      {
        Effect   = "Allow"
        Action   = "ecs:UpdateService"
        Resource = aws_ecs_service.app.id
      }
    ]
  })
}

output "github_role_arn" {
  value = aws_iam_role.github.arn
}
