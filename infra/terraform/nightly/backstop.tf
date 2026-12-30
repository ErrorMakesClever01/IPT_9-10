# Second safety net, without CodeBuild. Two things the main job can't promise:
#   1. If CodeBuild can't start (for example the account's build limit is 0), the server and database still stop.
#   2. If the 12 AM job never starts, you still get an email (the rule in main.tf only sees builds that started).
# It does NOT delete the cluster: that needs the ordered steps in cleanup.sh or infra/scripts/clean-by-hand.ps1.

resource "aws_scheduler_schedule_group" "backstop" {
  name = "strata-backstop" # own group, so its errors don't raise the alarm below
}

# Stop only, never delete, and only these two.
resource "aws_iam_role" "backstop" {
  name = "strata-backstop-scheduler"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "scheduler.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy" "backstop" {
  name = "stop-server-and-database"
  role = aws_iam_role.backstop.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = "ec2:StopInstances", Resource = "arn:aws:ec2:ap-south-1:${local.account}:instance/${local.instance_id}" },
      { Effect = "Allow", Action = "rds:StopDBInstance", Resource = "arn:aws:rds:ap-south-1:${local.account}:db:${local.db_id}" },
    ]
  })
}

# 3 AM, three hours after the main job: late work isn't interrupted at midnight. skip-tonight.ps1 does not skip this.
resource "aws_scheduler_schedule" "backstop" {
  for_each = {
    server   = { arn = "arn:aws:scheduler:::aws-sdk:ec2:stopInstances", input = { InstanceIds = [local.instance_id] } }
    database = { arn = "arn:aws:scheduler:::aws-sdk:rds:stopDBInstance", input = { DbInstanceIdentifier = local.db_id } }
  }
  name                         = "strata-stop-${each.key}"
  group_name                   = aws_scheduler_schedule_group.backstop.name
  schedule_expression          = "cron(0 3 * * ? *)"
  schedule_expression_timezone = "Asia/Kolkata"
  state                        = var.enabled ? "ENABLED" : "DISABLED"

  flexible_time_window { mode = "OFF" }

  target {
    arn      = each.value.arn
    role_arn = aws_iam_role.backstop.arn
    input    = jsonencode(each.value.input)
    retry_policy { maximum_retry_attempts = 0 } # already stopped = AWS answers with an error, which is fine
  }
}

# Email when the 12 AM job could not be started at all.
resource "aws_cloudwatch_metric_alarm" "not_started" {
  alarm_name          = "strata-nightly-cleanup-not-started"
  alarm_description   = "The 12 AM clean-up could not start. Check for a running cluster, and run infra/scripts/clean-by-hand.ps1."
  namespace           = "AWS/Scheduler"
  metric_name         = "TargetErrorCount"
  dimensions          = { ScheduleGroup = "default" } # the group of the 12 AM schedule
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
}
