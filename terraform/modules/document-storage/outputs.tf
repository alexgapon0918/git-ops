output "bucket_name" {
  description = "Name of the document storage S3 bucket"
  value       = aws_s3_bucket.documents.bucket
}

output "bucket_arn" {
  description = "ARN of the document storage S3 bucket"
  value       = aws_s3_bucket.documents.arn
}
