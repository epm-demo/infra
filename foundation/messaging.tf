resource "aws_sns_topic" "events" {
  name = "events"
}

resource "aws_sns_topic" "alarms" {
  name = "${local.name}-alarms"
}
