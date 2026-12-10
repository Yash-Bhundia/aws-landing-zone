locals {
  teams = yamldecode(file("${path.module}/teams.yaml")).teams
}

# One private network per team
resource "aws_vpc" "team" {
  for_each   = local.teams
  cidr_block = each.value.cidr
  tags       = { Name = "team-${each.key}", Team = each.key }

  lifecycle {
    precondition {
      condition     = can(cidrhost(each.value.cidr, 0)) && endswith(each.value.cidr, "/16")
      error_message = "Each team needs a valid /16 range, such as 10.30.0.0/16."
    }
  }
}

resource "aws_subnet" "team_a" {
  for_each          = aws_vpc.team
  vpc_id            = each.value.id
  cidr_block        = cidrsubnet(each.value.cidr_block, 8, 1)
  availability_zone = "eu-north-1a"
  tags              = { Name = "team-${each.key}-a", Team = each.key }
}

resource "aws_subnet" "team_b" {
  for_each          = aws_vpc.team
  vpc_id            = each.value.id
  cidr_block        = cidrsubnet(each.value.cidr_block, 8, 2)
  availability_zone = "eu-north-1b"
  tags              = { Name = "team-${each.key}-b", Team = each.key }
}

# Same security rules as the main network
resource "aws_default_security_group" "team" {
  for_each = aws_vpc.team
  vpc_id   = each.value.id
}

resource "aws_flow_log" "team" {
  for_each        = aws_vpc.team
  vpc_id          = each.value.id
  traffic_type    = "ALL"
  iam_role_arn    = aws_iam_role.flow_logs.arn
  log_destination = aws_cloudwatch_log_group.flow_logs.arn
}