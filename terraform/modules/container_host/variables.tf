variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  description = "Private subnet for the host."
  type        = string
}

variable "image" {
  description = "Container image reference, including tag."
  type        = string
}

variable "container_port" {
  type    = number
  default = 8080
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "allowed_ingress_cidrs" {
  description = "CIDRs allowed to reach the container port (e.g. a load balancer subnet)."
  type        = list(string)
  default     = []
}
