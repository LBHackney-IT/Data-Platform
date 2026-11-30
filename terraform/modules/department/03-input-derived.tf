locals {
  department_identifier = replace(lower(var.name), "/[^a-zA-Z0-9]+/", "-")
  department_pascalcase = replace(title(replace(var.name, "/[^a-zA-Z0-9]+/", " ")), " ", "")
  glue_database_prefix  = var.is_live_environment && var.environment != "prod" ? "stg__" : var.short_identifier_prefix
}

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}
