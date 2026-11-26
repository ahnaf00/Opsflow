# D4-03 CloudWatch for the PROD node (Handbook 9.2 D4-03, AWS Usage Guidelines 8.1, 5.1).
#
# Metrics: basic EC2 metrics only (CPU, status checks), free. No detailed monitoring, no Container Insights,
#          no agent metrics (they would be paid custom metrics).
# Logs:    ONE source, the OpsFlow backend in opsflow-prod, shipped by the CloudWatch agent with the
#          instance role (scripts/prod/cloudwatch-agent.sh). Terraform owns the log group and its retention,
#          so the role never needs logs:CreateLogGroup or logs:PutRetentionPolicy (iam.tf).
# Alarms:  nexora-sirius-ec2-recover  AWS hardware fault  -> move the node to healthy hardware (required)
#          nexora-sirius-ec2-reboot   the node itself hangs -> reboot it (justified below and in A-25)
# Notify:  optional SNS topic nexora-sirius-alerts, only when var.alert_email is set.

# ---- Log group (D4-03.1) ---------------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "backend" {
  name              = "${local.log_group_prefix}/backend"
  retention_in_days = var.log_retention_days

  tags = { Name = "${local.log_group_prefix}/backend" }
}

# ---- Notifications (optional) ------------------------------------------------------------------------------

resource "aws_sns_topic" "alerts" {
  count = var.alert_email == "" ? 0 : 1
  name  = "${local.team_prefix}-alerts"

  tags = { Name = "${local.team_prefix}-alerts" }
}

# AWS sends a confirmation e-mail; the subscription stays "PendingConfirmation" until the link is clicked.
resource "aws_sns_topic_subscription" "alerts_email" {
  count     = var.alert_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alerts[0].arn
  protocol  = "email"
  endpoint  = var.alert_email
}

locals {
  alarm_notify = aws_sns_topic.alerts[*].arn # [] when no e-mail is set
}

# ---- Alarms (D4-03.2) --------------------------------------------------------------------------------------

# Required: if AWS's hardware check fails, move the node to healthy hardware (Guidelines 4.3, Handbook 3.6).
# Same instance, same Elastic IP and EBS disk, so K3s and the workloads come back by themselves.
resource "aws_cloudwatch_metric_alarm" "node_recover" {
  alarm_name          = "${local.team_prefix}-ec2-recover"
  alarm_description   = "Recover the OpsFlow PROD node when the EC2 system status check fails"
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_System"
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  dimensions          = { InstanceId = aws_instance.node.id }
  alarm_actions       = concat(["arn:aws:automate:${var.region}:ec2:recover"], local.alarm_notify)
  ok_actions          = local.alarm_notify

  tags = { Name = "${local.team_prefix}-ec2-recover" }
}

# Justified extra alarm: recover only covers AWS's side (system check). The instance check fails when the node
# ITSELF stops answering: memory exhausted (4 GiB for K3s, MySQL and 2+2 app pods), a full disk, a kernel hang.
# A reboot fixes these, and the Day 3 reboot test showed K3s and every workload come back without manual steps.
# 3 minutes so a short blip does not restart PROD. Basic metric, so the only cost is the alarm (~$0.10/month).
resource "aws_cloudwatch_metric_alarm" "node_reboot" {
  alarm_name          = "${local.team_prefix}-ec2-reboot"
  alarm_description   = "Reboot the OpsFlow PROD node when the EC2 instance status check fails for 3 minutes"
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_Instance"
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 3
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  dimensions          = { InstanceId = aws_instance.node.id }
  alarm_actions       = concat(["arn:aws:automate:${var.region}:ec2:reboot"], local.alarm_notify)
  ok_actions          = local.alarm_notify

  tags = { Name = "${local.team_prefix}-ec2-reboot" }
}
