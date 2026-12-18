output "instance_id" { value = aws_instance.host.id }
output "private_ip" { value = aws_instance.host.private_ip }
output "security_group_id" { value = aws_security_group.host.id }
