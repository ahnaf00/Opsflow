# D3-03.1 Remote state in S3 (AWS Usage Guidelines 6.1).
# - The bucket is created once by scripts/aws/bootstrap-tfstate.sh, never by this configuration.
# - Versioned and encrypted; locking uses a lock file in the bucket (no DynamoDB, which is not available).
# - State can hold secrets: it is never committed and never copied out of the bucket.
# Backend blocks cannot use variables, so the values are written here.
terraform {
  backend "s3" {
    bucket       = "opsflow-ahnaf-tfstate-1130"
    key          = "prod/terraform.tfstate"
    region       = "ap-southeast-2"
    profile      = "personal"
    encrypt      = true
    use_lockfile = true
  }
}
