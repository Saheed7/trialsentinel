output "ecr_repository_url" {
  value = aws_ecr_repository.api.repository_url
}

output "bundle_bucket" {
  value = aws_s3_bucket.bundle.id
}

output "instance_id" {
  value = try(aws_instance.app[0].id, null)
}

output "tunnel_command" {
  description = "Forwards http://127.0.0.1:8000 on your machine to the API (needs the Session Manager plugin)."
  value = try(
    "aws ssm start-session --region ${var.region} --target ${aws_instance.app[0].id} --document-name AWS-StartPortForwardingSession --parameters portNumber=8000,localPortNumber=8000",
    null,
  )
}
