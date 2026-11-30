# Lake Formation registration, grants and hybrid opt-ins are managed in dap-infrastructure
resource "aws_glue_catalog_database" "hackney_education" {
  name         = "${local.glue_database_prefix}hackney_education_raw"
  description  = "Hackney Education SQL Server full-ingestion history and latest datasets."
  location_uri = "s3://${module.raw_zone_data_source.bucket_id}/children-and-edu/hackney_education/"
  tags         = module.tags.values

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "mosaic_raw" {
  name         = "${local.glue_database_prefix}mosaic_raw"
  description  = "Mosaic SQL Server full-ingestion history and latest datasets."
  location_uri = "s3://${module.raw_zone_data_source.bucket_id}/projects/mosaic/"
  tags         = module.tags.values

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "mosaic_refined" {
  name         = "${local.glue_database_prefix}mosaic_refined"
  description  = "Refined Mosaic datasets."
  location_uri = "s3://${module.refined_zone_data_source.bucket_id}/projects/mosaic/"
  tags         = module.tags.values

  lifecycle {
    prevent_destroy = true
  }
}
