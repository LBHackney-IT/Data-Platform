resource "aws_glue_catalog_database" "hackney_synergy_live" {
  name = "${local.glue_database_prefix}hackney_synergy_live"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "hackney_casemanagement_live" {
  name = "${local.glue_database_prefix}hackney_casemanagement_live"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "housing_nec_migration_database" {
  name = "${local.glue_database_prefix}housing_nec_migration"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "housing_nec_migration_live_database" {
  name = "${local.glue_database_prefix}housing_nec_migration_live"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "housing_nec_migration_outputs_database" {
  name = "${local.glue_database_prefix}housing_nec_migration_outputs"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "housing_nec_migration_partition_databases" {
  # Defined at terraform/etl/60-airflow-variables-and-connnections.tf
  for_each = local.housing_nec_migration_partition_databases

  name = "${local.glue_database_prefix}${each.value}"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "housing_nec_migration_output_databases" {
  # Defined at terraform/etl/60-airflow-variables-and-connnections.tf
  for_each = local.housing_nec_migration_output_databases

  name = "${local.glue_database_prefix}${each.value}"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "housing_nec_migration_data_quality" {
  name = "${local.glue_database_prefix}housing_nec_migration_data_quality"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "ctax_raw_zone" {
  name = "${local.glue_database_prefix}ctax_raw_zone"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "nndr_raw_zone" {
  name = "${local.glue_database_prefix}nndr_raw_zone"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "hben_raw_zone" {
  name = "${local.glue_database_prefix}hben_raw_zone"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "metastore" {
  name = "${local.glue_database_prefix}metastore"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "housing_service_requests_ieg4" {
  name = "${local.glue_database_prefix}housing_service_requests_ieg4"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "arcus_archive" {
  name = "${local.glue_database_prefix}arcus_archive"

  lifecycle {
    prevent_destroy = true
  }
}

locals {
  department_user_uploads_databases = {
    parking            = "${local.glue_database_prefix}parking_user_uploads_db"
    housing            = "${local.glue_database_prefix}housing_user_uploads_db"
    data_and_insight   = "${local.glue_database_prefix}data_and_insight_user_uploads_db"
    child_fam_services = "${local.glue_database_prefix}child_fam_services_user_uploads_db"
    unrestricted       = "${local.glue_database_prefix}unrestricted_user_uploads_db"
    env_services       = "${local.glue_database_prefix}env_services_user_uploads_db"
    revenues           = "${local.glue_database_prefix}revenues_user_uploads_db"
  }
}

resource "aws_glue_catalog_database" "department_user_uploads" {
  for_each = local.department_user_uploads_databases

  name = each.value

  lifecycle {
    prevent_destroy = true
  }
}

# Keep the Tascomi Glue catalog databases (extracted from the old 24-aws-glue-tascomi-data.tf)
resource "aws_glue_catalog_database" "raw_zone_tascomi" {
  name = "${local.identifier_prefix}-tascomi-raw-zone"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "refined_zone_tascomi" {
  name = "${local.identifier_prefix}-tascomi-refined-zone"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "trusted_zone_tascomi" {
  name = "${local.identifier_prefix}-tascomi-trusted-zone"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_glue_catalog_database" "private_sector_housing_raw" {
  name        = "${local.glue_database_prefix}private_sector_housing_raw"
  description = "Data will be used by the Data and Insight team, not the Housing department."

  lifecycle {
    prevent_destroy = true
  }
}
