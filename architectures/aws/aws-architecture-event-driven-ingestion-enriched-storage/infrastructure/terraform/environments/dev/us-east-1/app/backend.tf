# Remote backend for state management.
# Configure before apply: ensure the S3 bucket and DynamoDB table exist.
# For local development/validation, Terraform uses local state by default.
# To use remote state, uncomment the s3 config below:
#
# terraform {
#   backend "s3" {
#     bucket         = "edies-terraform-state"
#     key            = "dev/us-east-1/app/terraform.tfstate"
#     region         = "us-east-1"
#     encrypt        = true
#     use_lockfile   = true
#   }
# }