terraform {
  backend "s3" {
    key          = "landing-zone/terraform.tfstate"
    region       = "eu-north-1"
    use_lockfile = true
  }
}