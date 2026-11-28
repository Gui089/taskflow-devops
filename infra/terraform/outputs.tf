output "vpc_id" {
  description = "ID da VPC criada"
  value       = aws_vpc.main.id
}

output "ecr_repository_url" {
  description = "URL do repositório ECR para o push da imagem"
  value       = aws_ecr_repository.app.repository_url
}

output "instance_id" {
  description = "ID da instância EC2 (acesso via SSM Session Manager)"
  value       = aws_instance.app.id
}

output "api_url" {
  description = "Endpoint público da API"
  value       = "http://${aws_instance.app.public_dns}:${var.app_port}"
}

output "github_deploy_role_arn" {
  description = "ARN da role assumida pelo pipeline (configurar como variável AWS_DEPLOY_ROLE_ARN no GitHub)"
  value       = aws_iam_role.github_deploy.arn
}
