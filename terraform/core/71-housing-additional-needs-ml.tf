/*
Additional Needs ML access workflow

Job orchestration in staging

  housing-airflow-role
    -> starts and monitors a SageMaker Processing job
    -> passes housing-additional-needs-sagemaker-execution-role to SageMaker

  SageMaker Processing job
    -> pulls the processing image from housing-additional-needs-ml ECR
    -> reads and writes code, artefacts, and outputs in the encrypted ML bucket

Production data access only through Athena

  DataPlatformHousingStg users or the SageMaker execution role
    -> use the existing housing Athena workgroup
    -> use the housing-raw-zone and housing-refined-zone Glue links
    -> receive Lake Formation access through the shared production LF-Tags
       department=housing and zone=raw/refined
    -> can query tables in the production housing-raw-zone and
       housing-refined-zone databases, including future matching tables

  Query results
    -> default to s3://dataplatform-stg-athena-storage/housing/
    -> may be directed to any prefix in the Additional Needs ML bucket

Access boundaries

  - Housing SSO users work from staging and can query production Housing raw
    and refined tables through Athena, Glue resource links, and Lake Formation.
  - They have no production account login or direct production S3 access.
  - SageMaker also queries production tables through Athena from staging;
    it does not assume a production role or directly read production S3.
  - dap-infrastructure owns the cross-account database shares and Glue links.
  - Additional Needs predictions and processed-notes data exist only in staging (stg__housing-refined-zone).
  - Project-specific access resources are kept in this file for later removal.
*/

locals {
  housing_additional_needs_ml_staging = local.is_live_environment && local.environment == "stg"

  # dap-infrastructure creates a resource link in staging for each of these
  # production databases, with the same name as its target database.
  housing_additional_needs_production_databases = toset([
    "housing-raw-zone",
    "housing-refined-zone",
  ])

  # Staging database holding the additional needs predictions and the processed-notes log.
  housing_additional_needs_staging_refined_database = "stg__housing-refined-zone"
}

resource "aws_ecr_repository" "housing_additional_needs_ml" {
  count                = local.housing_additional_needs_ml_staging ? 1 : 0
  name                 = "housing-additional-needs-ml"
  image_tag_mutability = "IMMUTABLE"
  tags                 = module.tags.values

  image_scanning_configuration {
    scan_on_push = true
  }
}

data "aws_iam_policy_document" "housing_additional_needs_sagemaker_assume" {
  count = local.housing_additional_needs_ml_staging ? 1 : 0

  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["sagemaker.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "housing_additional_needs_sagemaker_execution" {
  count              = local.housing_additional_needs_ml_staging ? 1 : 0
  name               = "housing-additional-needs-sagemaker-execution-role"
  assume_role_policy = data.aws_iam_policy_document.housing_additional_needs_sagemaker_assume[0].json
  tags               = module.tags.values
}

data "aws_iam_policy_document" "housing_additional_needs_sagemaker_execution" {
  count = local.housing_additional_needs_ml_staging ? 1 : 0

  statement {
    sid = "ListMLStorage"
    actions = [
      "s3:GetBucketLocation",
      "s3:ListBucket",
      "s3:ListBucketMultipartUploads",
    ]
    resources = [module.housing_additional_needs_ml_storage[0].bucket_arn]
  }

  statement {
    sid = "ReadWriteMLStorage"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = ["${module.housing_additional_needs_ml_storage[0].bucket_arn}/*"]
  }

  statement {
    sid = "MLStorageKey"
    actions = [
      "kms:Decrypt",
      "kms:Encrypt",
      "kms:GenerateDataKey*",
      "kms:DescribeKey"
    ]
    resources = [module.housing_additional_needs_ml_storage[0].kms_key_arn]
  }

  statement {
    sid = "ReadSharedProductionCatalog"
    actions = [
      "glue:GetDatabase",
      "glue:GetDatabases",
      "glue:GetTable",
      "glue:GetTables",
      "glue:GetPartition",
      "glue:GetPartitions",
      "glue:BatchGetPartition",
    ]
    resources = concat(
      [
        "arn:aws:glue:${var.aws_deploy_region}:${var.aws_deploy_account_id}:catalog",
        "arn:aws:glue:${var.aws_deploy_region}:${data.aws_secretsmanager_secret_version.production_account_id.secret_string}:catalog",
      ],
      [for database in local.housing_additional_needs_production_databases : "arn:aws:glue:${var.aws_deploy_region}:${var.aws_deploy_account_id}:database/${database}"],
      [for database in local.housing_additional_needs_production_databases : "arn:aws:glue:${var.aws_deploy_region}:${var.aws_deploy_account_id}:table/${database}/*"],
      [for database in local.housing_additional_needs_production_databases : "arn:aws:glue:${var.aws_deploy_region}:${data.aws_secretsmanager_secret_version.production_account_id.secret_string}:database/${database}"],
      [for database in local.housing_additional_needs_production_databases : "arn:aws:glue:${var.aws_deploy_region}:${data.aws_secretsmanager_secret_version.production_account_id.secret_string}:table/${database}/*"],
    )
  }

  # Processed-notes log, scored views, and model predictions live in the stg refined zone.
  statement {
    sid = "ReadStagingRefinedZoneTables"
    actions = [
      "glue:GetDatabase",
      "glue:GetTable",
      "glue:GetTables",
      "glue:GetPartition",
      "glue:GetPartitions",
      "glue:BatchGetPartition",
    ]
    resources = [
      "arn:aws:glue:${var.aws_deploy_region}:${var.aws_deploy_account_id}:database/${local.housing_additional_needs_staging_refined_database}",
      "arn:aws:glue:${var.aws_deploy_region}:${var.aws_deploy_account_id}:table/${local.housing_additional_needs_staging_refined_database}/*",
    ]
  }

  statement {
    sid       = "LakeFormationDataAccess"
    actions   = ["lakeformation:GetDataAccess"]
    resources = ["*"]
  }

  statement {
    sid = "QuerySharedProductionTables"
    actions = [
      "athena:StartQueryExecution",
      "athena:GetQueryExecution",
      "athena:GetQueryResults",
      "athena:GetQueryRuntimeStatistics",
      "athena:GetWorkGroup",
      "athena:StopQueryExecution",
    ]
    resources = ["arn:aws:athena:${var.aws_deploy_region}:${var.aws_deploy_account_id}:workgroup/housing"]
  }

  statement {
    sid       = "LocateHousingAthenaResults"
    actions   = ["s3:GetBucketLocation"]
    resources = [module.athena_storage.bucket_arn]
  }

  statement {
    sid = "ListHousingAthenaResults"
    actions = [
      "s3:ListBucket",
      "s3:ListBucketMultipartUploads",
    ]
    resources = [module.athena_storage.bucket_arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["housing", "housing/*"]
    }
  }

  statement {
    sid = "ReadWriteHousingAthenaResults"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = ["${module.athena_storage.bucket_arn}/housing/*"]
  }

  statement {
    sid = "HousingAthenaResultsKey"
    actions = [
      "kms:Decrypt",
      "kms:Encrypt",
      "kms:GenerateDataKey*",
      "kms:DescribeKey",
    ]
    resources = [module.athena_storage.kms_key_arn]
  }

  statement {
    sid       = "ECRAuthorization"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "PullInferenceImage"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer"
    ]
    resources = [aws_ecr_repository.housing_additional_needs_ml[0].arn]
  }

  statement {
    sid = "ProcessingLogs"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:DescribeLogStreams",
      "logs:PutLogEvents"
    ]
    resources = [
      "arn:aws:logs:${var.aws_deploy_region}:${var.aws_deploy_account_id}:log-group:/aws/sagemaker/ProcessingJobs",
      "arn:aws:logs:${var.aws_deploy_region}:${var.aws_deploy_account_id}:log-group:/aws/sagemaker/ProcessingJobs:*"
    ]
  }

  statement {
    sid       = "ProcessingMetrics"
    actions   = ["cloudwatch:PutMetricData"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "housing_additional_needs_sagemaker_execution" {
  count  = local.housing_additional_needs_ml_staging ? 1 : 0
  name   = "housing-additional-needs-sagemaker-execution"
  role   = aws_iam_role.housing_additional_needs_sagemaker_execution[0].id
  policy = data.aws_iam_policy_document.housing_additional_needs_sagemaker_execution[0].json
}

data "aws_iam_policy_document" "housing_additional_needs_ecs_read" {
  count = local.housing_additional_needs_ml_staging ? 1 : 0

  statement {
    sid = "ListMLStorage"
    actions = [
      "s3:GetBucketLocation",
      "s3:ListBucket",
    ]
    resources = [module.housing_additional_needs_ml_storage[0].bucket_arn]
  }

  statement {
    sid       = "ReadMLStoragePredictions"
    actions   = ["s3:GetObject"]
    resources = ["${module.housing_additional_needs_ml_storage[0].bucket_arn}/predictions/*"]
  }

  statement {
    sid       = "DecryptMLStorage"
    actions   = ["kms:Decrypt"]
    resources = [module.housing_additional_needs_ml_storage[0].kms_key_arn]
  }

  statement {
    sid = "WriteProcessedNotesLog"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = ["${module.housing_additional_needs_ml_storage[0].bucket_arn}/tracking/*"]
  }

  statement {
    sid = "EncryptProcessedNotesLog"
    actions = [
      "kms:Encrypt",
      "kms:GenerateDataKey*",
      "kms:DescribeKey",
    ]
    resources = [module.housing_additional_needs_ml_storage[0].kms_key_arn]
  }
}

resource "aws_iam_role_policy" "housing_additional_needs_ecs_read" {
  count  = local.housing_additional_needs_ml_staging ? 1 : 0
  name   = "housing-additional-needs-ecs-read-write-from-ml-bucket"
  role   = "dataplatform-stg-housing-ecs-task-role"
  policy = data.aws_iam_policy_document.housing_additional_needs_ecs_read[0].json
}

data "aws_iam_policy_document" "housing_additional_needs_staging_sso" {
  count = local.housing_additional_needs_ml_staging ? 1 : 0

  statement {
    sid = "InspectAndStopAdditionalNeedsProcessing"
    actions = [
      "sagemaker:DescribeProcessingJob",
      "sagemaker:ListTags",
      "sagemaker:StopProcessingJob",
    ]
    resources = [
      "arn:aws:sagemaker:${var.aws_deploy_region}:${var.aws_deploy_account_id}:processing-job/housing-additional-needs-*"
    ]
  }

  statement {
    sid       = "ListProcessingJobs"
    actions   = ["sagemaker:ListProcessingJobs"]
    resources = ["*"]
  }

  statement {
    sid = "ReadSharedProductionCatalog"
    actions = [
      "glue:GetDatabase",
      "glue:GetDatabases",
      "glue:GetTable",
      "glue:GetTables",
      "glue:GetPartition",
      "glue:GetPartitions",
      "glue:BatchGetPartition",
    ]
    resources = concat(
      [
        "arn:aws:glue:${var.aws_deploy_region}:${var.aws_deploy_account_id}:catalog",
        "arn:aws:glue:${var.aws_deploy_region}:${data.aws_secretsmanager_secret_version.production_account_id.secret_string}:catalog",
      ],
      [for database in local.housing_additional_needs_production_databases : "arn:aws:glue:${var.aws_deploy_region}:${var.aws_deploy_account_id}:database/${database}"],
      [for database in local.housing_additional_needs_production_databases : "arn:aws:glue:${var.aws_deploy_region}:${var.aws_deploy_account_id}:table/${database}/*"],
      [for database in local.housing_additional_needs_production_databases : "arn:aws:glue:${var.aws_deploy_region}:${data.aws_secretsmanager_secret_version.production_account_id.secret_string}:database/${database}"],
      [for database in local.housing_additional_needs_production_databases : "arn:aws:glue:${var.aws_deploy_region}:${data.aws_secretsmanager_secret_version.production_account_id.secret_string}:table/${database}/*"],
    )
  }

  statement {
    sid       = "LakeFormationDataAccess"
    actions   = ["lakeformation:GetDataAccess"]
    resources = ["*"]
  }

  statement {
    sid = "ListMLStorage"
    actions = [
      "s3:GetBucketLocation",
      "s3:ListBucket",
      "s3:ListBucketVersions",
      "s3:ListBucketMultipartUploads",
    ]
    resources = [module.housing_additional_needs_ml_storage[0].bucket_arn]
  }

  statement {
    sid = "ManageMLStorageObjects"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = ["${module.housing_additional_needs_ml_storage[0].bucket_arn}/*"]
  }

  statement {
    sid = "UseMLStorageKey"
    actions = [
      "kms:Decrypt",
      "kms:Encrypt",
      "kms:GenerateDataKey*",
      "kms:DescribeKey",
    ]
    resources = [module.housing_additional_needs_ml_storage[0].kms_key_arn]
  }
}

resource "aws_iam_policy" "housing_additional_needs_staging_sso" {
  count = local.housing_additional_needs_ml_staging ? 1 : 0

  name   = "dataplatform-stg-housing-additional-needs-production-data-read"
  policy = data.aws_iam_policy_document.housing_additional_needs_staging_sso[0].json
  tags   = module.tags.values
}

data "aws_ssoadmin_permission_set" "housing_staging" {
  count = local.housing_additional_needs_ml_staging ? 1 : 0

  provider     = aws.aws_hackit_account
  instance_arn = local.sso_instance_arn
  name         = "DataPlatformHousingStg"
}

resource "aws_ssoadmin_customer_managed_policy_attachment" "housing_additional_needs_staging_sso" {
  count = local.housing_additional_needs_ml_staging ? 1 : 0

  provider = aws.aws_hackit_account

  instance_arn       = local.sso_instance_arn
  permission_set_arn = data.aws_ssoadmin_permission_set.housing_staging[0].arn

  customer_managed_policy_reference {
    name = aws_iam_policy.housing_additional_needs_staging_sso[0].name
    path = "/"
  }

  depends_on = [module.department_housing]
}

data "aws_iam_policy_document" "housing_additional_needs_airflow" {
  count = local.housing_additional_needs_ml_staging ? 1 : 0

  statement {
    sid = "RunAdditionalNeedsProcessing"
    actions = [
      "sagemaker:CreateProcessingJob",
      "sagemaker:DescribeProcessingJob",
      # Required because the DAG passes Tags to CreateProcessingJob.
      "sagemaker:AddTags",
    ]
    resources = [
      "arn:aws:sagemaker:${var.aws_deploy_region}:${var.aws_deploy_account_id}:processing-job/housing-additional-needs-*"
    ]
  }

  statement {
    sid       = "ListProcessingJobs"
    actions   = ["sagemaker:ListProcessingJobs"]
    resources = ["*"]
  }

  statement {
    sid       = "PassAdditionalNeedsExecutionRole"
    actions   = ["iam:PassRole"]
    resources = [aws_iam_role.housing_additional_needs_sagemaker_execution[0].arn]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["sagemaker.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "housing_additional_needs_airflow" {
  count      = local.housing_additional_needs_ml_staging ? 1 : 0
  name       = "housing-additional-needs-sagemaker-processing"
  role       = "housing-airflow-role"
  policy     = data.aws_iam_policy_document.housing_additional_needs_airflow[0].json
  depends_on = [module.department_housing]
}

data "aws_iam_roles" "housing_additional_needs_staging_sso" {
  count = local.housing_additional_needs_ml_staging ? 1 : 0

  name_regex  = "^AWSReservedSSO_DataPlatformHousingStg_.*$"
  path_prefix = "/aws-reserved/sso.amazonaws.com/"
}

locals {
  housing_additional_needs_staging_lf_tags = {
    department = ["housing"]
    zone       = ["raw", "refined"]
  }

  housing_additional_needs_staging_principals = local.housing_additional_needs_ml_staging ? {
    sagemaker_execution = aws_iam_role.housing_additional_needs_sagemaker_execution[0].arn
    housing_sso         = one(data.aws_iam_roles.housing_additional_needs_staging_sso[0].arns)
  } : {}

  housing_additional_needs_staging_database_grants = merge([
    for principal_name, principal_arn in local.housing_additional_needs_staging_principals : {
      for database_name in local.housing_additional_needs_production_databases :
      "${principal_name}-${database_name}" => {
        database_name = database_name
        principal_arn = principal_arn
      }
    }
  ]...)

  housing_additional_needs_staging_lf_tag_grants = merge([
    for principal_name, principal_arn in local.housing_additional_needs_staging_principals : {
      for tag_key, tag_values in local.housing_additional_needs_staging_lf_tags :
      "${principal_name}-${tag_key}" => {
        principal_arn = principal_arn
        tag_key       = tag_key
        tag_values    = tag_values
      }
    }
  ]...)
}

resource "aws_lakeformation_permissions" "housing_additional_needs_staging_lf_tag_describe" {
  for_each = local.housing_additional_needs_staging_lf_tag_grants

  principal   = each.value.principal_arn
  permissions = ["DESCRIBE"]

  # Regrant in the staging catalog; only the LF-Tag itself belongs to production.
  lf_tag {
    catalog_id = data.aws_secretsmanager_secret_version.production_account_id.secret_string
    key        = each.value.tag_key
    values     = each.value.tag_values
  }
}

resource "aws_lakeformation_permissions" "housing_additional_needs_staging_lf_tag_database" {
  for_each = local.housing_additional_needs_staging_principals

  principal   = each.value
  permissions = ["DESCRIBE"]

  lf_tag_policy {
    catalog_id    = data.aws_secretsmanager_secret_version.production_account_id.secret_string
    resource_type = "DATABASE"

    dynamic "expression" {
      for_each = local.housing_additional_needs_staging_lf_tags

      content {
        key    = expression.key
        values = expression.value
      }
    }
  }

  depends_on = [aws_lakeformation_permissions.housing_additional_needs_staging_lf_tag_describe]
}

resource "aws_lakeformation_permissions" "housing_additional_needs_staging_lf_tag_table" {
  for_each = local.housing_additional_needs_staging_principals

  principal   = each.value
  permissions = ["DESCRIBE", "SELECT"]

  lf_tag_policy {
    catalog_id    = data.aws_secretsmanager_secret_version.production_account_id.secret_string
    resource_type = "TABLE"

    dynamic "expression" {
      for_each = local.housing_additional_needs_staging_lf_tags

      content {
        key    = expression.key
        values = expression.value
      }
    }
  }

  depends_on = [aws_lakeformation_permissions.housing_additional_needs_staging_lf_tag_describe]
}

resource "aws_lakeformation_permissions" "housing_additional_needs_staging_resource_link" {
  for_each = local.housing_additional_needs_staging_database_grants

  principal   = each.value.principal_arn
  permissions = ["DESCRIBE"]

  # The staging resource link, which has the production database's name.
  database {
    name = each.value.database_name
  }

  lifecycle {
    ignore_changes = [permissions]
  }
}

resource "aws_lakeformation_opt_in" "housing_additional_needs_staging_shared_database" {
  for_each = local.housing_additional_needs_staging_database_grants

  principal {
    data_lake_principal_identifier = each.value.principal_arn
  }

  resource_data {
    database {
      catalog_id = data.aws_secretsmanager_secret_version.production_account_id.secret_string
      name       = each.value.database_name
    }
  }

  depends_on = [
    aws_lakeformation_permissions.housing_additional_needs_staging_lf_tag_database,
    aws_lakeformation_permissions.housing_additional_needs_staging_lf_tag_table,
  ]
}

resource "aws_lakeformation_opt_in" "housing_additional_needs_staging_shared_table" {
  for_each = local.housing_additional_needs_staging_database_grants

  principal {
    data_lake_principal_identifier = each.value.principal_arn
  }

  resource_data {
    table {
      catalog_id    = data.aws_secretsmanager_secret_version.production_account_id.secret_string
      database_name = each.value.database_name
      wildcard      = true
    }
  }

  depends_on = [
    aws_lakeformation_opt_in.housing_additional_needs_staging_shared_database,
  ]
}

# The grants used to be keyed by the prod__ resource link names. Move the
# opt-ins to the new keys instead of replacing them: Lake Formation rejects
# concurrent opt-in changes for the same principal.

moved {
  from = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_database["sagemaker_execution-prod__housing-raw-zone"]
  to   = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_database["sagemaker_execution-housing-raw-zone"]
}

moved {
  from = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_database["sagemaker_execution-prod__housing-refined-zone"]
  to   = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_database["sagemaker_execution-housing-refined-zone"]
}

moved {
  from = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_database["housing_sso-prod__housing-raw-zone"]
  to   = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_database["housing_sso-housing-raw-zone"]
}

moved {
  from = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_database["housing_sso-prod__housing-refined-zone"]
  to   = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_database["housing_sso-housing-refined-zone"]
}

moved {
  from = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_table["sagemaker_execution-prod__housing-raw-zone"]
  to   = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_table["sagemaker_execution-housing-raw-zone"]
}

moved {
  from = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_table["sagemaker_execution-prod__housing-refined-zone"]
  to   = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_table["sagemaker_execution-housing-refined-zone"]
}

moved {
  from = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_table["housing_sso-prod__housing-raw-zone"]
  to   = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_table["housing_sso-housing-raw-zone"]
}

moved {
  from = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_table["housing_sso-prod__housing-refined-zone"]
  to   = aws_lakeformation_opt_in.housing_additional_needs_staging_shared_table["housing_sso-housing-refined-zone"]
}
