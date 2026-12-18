output "vpc_id" { value = module.vpc.vpc_id }
output "host_instance_id" { value = module.container_host.instance_id }
output "subnets" {
  value = {
    public  = module.vpc.public_subnet_ids
    private = module.vpc.private_subnet_ids
    data    = module.vpc.data_subnet_ids
  }
}
