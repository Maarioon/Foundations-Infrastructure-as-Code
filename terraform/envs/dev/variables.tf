variable "region" {
  type    = string
  default = "us-east-1"
}

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "app_image" {
  description = "Image to run on the host, e.g. <account>.dkr.ecr.us-east-1.amazonaws.com/vpcf-app:1.0.0"
  type        = string
}
