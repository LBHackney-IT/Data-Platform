### Airflow Alerts

resource "aws_secretsmanager_secret" "google_chat_webhook_mapping" {
  name        = "airflow/variables/google_chat_webhook_mapping"
  description = "Mapping of department DAG tags to Google Spaces webhooks for failure alerts."
  tags        = module.tags.values
}

resource "aws_secretsmanager_secret_version" "google_chat_webhook_mapping" {
  secret_id = aws_secretsmanager_secret.google_chat_webhook_mapping.id
  secret_string = jsonencode({
    lower_department_name = "UPDATE_WITH_WEBHOOK_IN_CONSOLE"
  })


  lifecycle {
    ignore_changes = [secret_string]
  }
}



### Alloy

resource "aws_secretsmanager_secret" "alloy_api_key" {
  name        = "airflow/variables/alloy_api_key"
  description = "API key for accessing the Alloy service"
  tags        = module.tags.values
}

resource "aws_secretsmanager_secret_version" "alloy_api_key" {
  secret_id     = aws_secretsmanager_secret.alloy_api_key.id
  secret_string = "UPDATE_IN_CONSOLE"


  lifecycle {
    ignore_changes = [secret_string]
  }
}

resource "aws_secretsmanager_secret" "alloy_connection" {
  name        = "airflow/connections/alloy_api_connection"
  description = "Connection for the Alloy API"
  tags        = module.tags.values
}


resource "aws_secretsmanager_secret_version" "alloy_connection" {
  secret_id = aws_secretsmanager_secret.alloy_connection.id
  secret_string = jsonencode({
    host = "https://api.uk.alloyapp.io"
  })
}

# NEC Migration

locals {
  nec_migration_partition_dates = [
    "2025-12-19",
    "2026-03-27",
    "2026-12-07",
  ]

  nec_migration_partition_dates_by_suffix = {
    for date in local.nec_migration_partition_dates : replace(date, "-", "") => date
  }

  housing_nec_migration_partition_databases = {
    for suffix, _ in local.nec_migration_partition_dates_by_suffix : suffix => "housing_nec_migration_${suffix}"
  }

  housing_nec_migration_output_databases = {
    for suffix, _ in local.nec_migration_partition_dates_by_suffix : suffix => "housing_nec_migration_outputs_${suffix}"
  }
}

resource "aws_secretsmanager_secret" "nec_migration_snapshot_dates" {
  name        = "airflow/variables/housing/nec_migration_snapshot_dates"
  description = "List of partition dates to be used in housing_nec_migration databases. Format should be a JSON array of yyyy-mm-dd strings."
  tags        = module.tags.values
}


resource "aws_secretsmanager_secret_version" "nec_migration_snapshot_dates" {
  secret_id     = aws_secretsmanager_secret.nec_migration_snapshot_dates.id
  secret_string = jsonencode(local.nec_migration_partition_dates)
}

resource "aws_secretsmanager_secret" "nec_migration_partition_date" {
  name        = "airflow/variables/housing/nec_migration_partition_date"
  description = "Manually managed value to set partition date to be used in housing_nec_migration database. Format should be yyyy-mm-dd."
  tags        = module.tags.values
}

resource "aws_secretsmanager_secret_version" "nec_migration_partition_date" {
  secret_id     = aws_secretsmanager_secret.nec_migration_partition_date.id
  secret_string = "UPDATE_IN_CONSOLE"

  lifecycle {
    ignore_changes = [secret_string]
  }
}

# Store the KMS key ARNs for listed buckets as airflow variables in Secrets Manager
locals {
  kms_keys = {
    refined_zone                  = module.refined_zone_data_source.kms_key_arn
    raw_zone                      = module.raw_zone_data_source.kms_key_arn
    trusted_zone                  = module.trusted_zone_data_source.kms_key_arn
    housing_nec_migration_storage = module.housing_nec_migration_storage.kms_key_arn
  }
}

resource "aws_secretsmanager_secret" "kms_keys" {
  for_each = local.kms_keys

  name = "airflow/variables/${each.key}_kms_key"
  tags = module.tags.values
}

resource "aws_secretsmanager_secret_version" "kms_keys" {
  for_each = local.kms_keys

  secret_id     = aws_secretsmanager_secret.kms_keys[each.key].id
  secret_string = each.value
}

resource "aws_secretsmanager_secret" "mtfh_secrets" {
  name        = "airflow/variables/mtfh_secrets"
  description = "Secrets for mtfh ingestion"
  tags        = module.tags.values
}

resource "aws_secretsmanager_secret_version" "mtfh_secrets" {
  secret_id = aws_secretsmanager_secret.mtfh_secrets.id
  secret_string = jsonencode({
    value = "UPDATE_IN_CONSOLE"
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}

resource "aws_secretsmanager_secret" "datahub_ingestion" {
  name        = "airflow/variables/datahub_ingestion"
  description = "Configuration for DataHub ingestion. Includes DataHub cluster_name, task_defination, gms_url, and network."
  tags        = module.tags.values
}

resource "aws_secretsmanager_secret_version" "datahub_ingestion" {
  secret_id = aws_secretsmanager_secret.datahub_ingestion.id
  secret_string = jsonencode({
    value = "UPDATE_IN_CONSOLE"
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}
