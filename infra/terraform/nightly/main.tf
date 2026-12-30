locals {
  account     = data.aws_caller_identity.me.account_id
  bucket      = "strata-tfstate-414904928550"
  instance_id = data.terraform_remote_state.base.outputs.server_instance_id
  db_id       = data.terraform_remote_state.base.outputs.db_identifier
  cluster_arn = "arn:aws:eks:ap-south-1:${local.account}:cluster/strata-eks"
  # The exact code of ../eks and ../addons, so the clean-up destroys with the same Terraform state as you do.
  code_files = merge(
    { for f in fileset("${path.module}/../eks", "*.tf") : "eks/${f}" => "${path.module}/../eks/${f}" },
    { for f in fileset("${path.module}/../addons", "*.{tf,json}") : "addons/${f}" => "${path.module}/../addons/${f}" },
    { "cleanup.sh" = "${path.module}/cleanup.sh" }
  )
}

# 1. Copy the code into the state bucket. Re-uploaded whenever a file changes (etag).
resource "aws_s3_object" "code" {
  for_each = local.code_files
  bucket   = local.bucket
  key      = "nightly-code/${each.key}"
  source   = each.value
  etag     = filemd5(each.value)
}

# 2. "Skip tonight" switch: set it to skip and the next run does nothing, then sets it back to no.
resource "aws_ssm_parameter" "skip" {
  name  = "/strata/nightly-skip"
  type  = "String"
  value = "no"
  lifecycle { ignore_changes = [value] } # you change it by hand; Terraform doesn't reset it
}

# 3. The job that does the clean-up: a small Linux machine for a few minutes, only when started.
resource "aws_cloudwatch_log_group" "cleanup" {
  name              = "/aws/codebuild/strata-nightly-cleanup"
  retention_in_days = 14 # logs to check what happened, deleted after two weeks
}

resource "aws_codebuild_project" "cleanup" {
  name          = "strata-nightly-cleanup"
  description   = "Deletes Ingress/ALB, add-ons and the EKS cluster; stops ipt-service-server and strata-db"
  service_role  = aws_iam_role.cleanup.arn
  build_timeout = 60

  source {
    type = "NO_SOURCE"
    buildspec = yamlencode({
      version = "0.2"
      phases = {
        install = {
          commands = [
            "curl -sSLo tf.zip https://releases.hashicorp.com/terraform/${var.terraform_version}/terraform_${var.terraform_version}_linux_amd64.zip",
            "unzip -q tf.zip -d /usr/local/bin",
            "curl -sSLo /usr/local/bin/kubectl https://dl.k8s.io/release/${var.kubectl_version}/bin/linux/amd64/kubectl",
            "chmod +x /usr/local/bin/kubectl",
          ]
        }
        build = {
          commands = [
            "aws s3 cp --recursive s3://${local.bucket}/nightly-code/ .",
            "bash cleanup.sh",
          ]
        }
      }
    })
  }

  artifacts { type = "NO_ARTIFACTS" }

  environment {
    compute_type = "BUILD_GENERAL1_SMALL"
    image        = "aws/codebuild/amazonlinux-x86_64-standard:5.0"
    type         = "LINUX_CONTAINER"
    environment_variable {
      name  = "INSTANCE_ID"
      value = local.instance_id
    }
    environment_variable {
      name  = "DB_ID"
      value = local.db_id
    }
  }

  logs_config {
    cloudwatch_logs { group_name = aws_cloudwatch_log_group.cleanup.name }
  }
}

# 4. The timer: EventBridge Scheduler, in India time, starts the job.
resource "aws_scheduler_schedule" "nightly" {
  name                         = "strata-nightly-cleanup"
  schedule_expression          = var.schedule
  schedule_expression_timezone = "Asia/Kolkata"
  state                        = var.enabled ? "ENABLED" : "DISABLED"

  flexible_time_window { mode = "OFF" }

  target {
    arn      = "arn:aws:scheduler:::aws-sdk:codebuild:startBuild"
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ ProjectName = aws_codebuild_project.cleanup.name })
    retry_policy {
      maximum_retry_attempts       = 2
      maximum_event_age_in_seconds = 3600
    }
  }
}

# 5. Email when the job fails or times out (you confirm the subscription once from the first email).
resource "aws_sns_topic" "alerts" {
  name = "strata-nightly-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_sns_topic_policy" "alerts" {
  arn = aws_sns_topic.alerts.arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = ["events.amazonaws.com", "cloudwatch.amazonaws.com"] } # failed job, and job that never started
      Action    = "sns:Publish"
      Resource  = aws_sns_topic.alerts.arn
    }]
  })
}

resource "aws_cloudwatch_event_rule" "failed" {
  name = "strata-nightly-cleanup-failed"
  event_pattern = jsonencode({
    source        = ["aws.codebuild"]
    "detail-type" = ["CodeBuild Build State Change"]
    detail = {
      "build-status" = ["FAILED", "TIMED_OUT", "STOPPED"]
      "project-name" = [aws_codebuild_project.cleanup.name]
    }
  })
}

resource "aws_cloudwatch_event_target" "email" {
  rule = aws_cloudwatch_event_rule.failed.name
  arn  = aws_sns_topic.alerts.arn
}

output "run_now" {
  value = "aws codebuild start-build --project-name ${aws_codebuild_project.cleanup.name} --region ap-south-1"
}
