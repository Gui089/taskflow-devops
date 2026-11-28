variable "aws_region" {
  description = "Região AWS onde a infraestrutura será criada"
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Nome do projeto, usado como prefixo dos recursos"
  type        = string
  default     = "taskflow"
}

variable "environment" {
  description = "Ambiente (dev, stg, prod)"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "stg", "prod"], var.environment)
    error_message = "environment deve ser dev, stg ou prod."
  }
}

variable "vpc_cidr" {
  description = "Bloco CIDR da VPC"
  type        = string
  default     = "10.20.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDRs das subnets públicas (uma por zona de disponibilidade)"
  type        = list(string)
  default     = ["10.20.1.0/24", "10.20.2.0/24"]
}

variable "instance_type" {
  description = "Tipo da instância EC2 que roda o container da API"
  type        = string
  default     = "t3.micro"
}

variable "app_port" {
  description = "Porta exposta pela API"
  type        = number
  default     = 8000
}

variable "image_tag" {
  description = "Tag (SHA do commit) da imagem que a instância sobe no boot; vazio = aguarda o primeiro deploy do pipeline"
  type        = string
  default     = ""
}

variable "github_repository" {
  description = "Repositório GitHub (owner/nome) autorizado a assumir a role de deploy via OIDC"
  type        = string
  default     = "Gui089/taskflow-devops"
}
