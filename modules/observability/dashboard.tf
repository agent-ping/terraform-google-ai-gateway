locals {
  dashboard_widgets = concat(
    [
      {
        title  = "Requests by response class"
        filter = "${local.run_filter} AND metric.type = \"run.googleapis.com/request_count\""
        group  = ["metric.label.response_code_class"]
        align  = "ALIGN_RATE"
        reduce = "REDUCE_SUM"
      },
      {
        title  = "Request latency (p95)"
        filter = "${local.run_filter} AND metric.type = \"run.googleapis.com/request_latencies\""
        group  = []
        align  = "ALIGN_PERCENTILE_95"
        reduce = "REDUCE_MAX"
      },
      {
        title  = "Instances"
        filter = "${local.run_filter} AND metric.type = \"run.googleapis.com/container/instance_count\""
        group  = ["metric.label.state"]
        align  = "ALIGN_MAX"
        reduce = "REDUCE_SUM"
      },
    ],
    [
      for key, metric in google_logging_metric.this : {
        title  = title(replace(key, "_", " "))
        filter = "resource.type = \"cloud_run_revision\" AND metric.type = \"logging.googleapis.com/user/${metric.name}\""
        group  = []
        align  = "ALIGN_RATE"
        reduce = "REDUCE_SUM"
      }
    ],
  )
}

resource "google_monitoring_dashboard" "this" {
  count = var.create_dashboard ? 1 : 0

  project = var.project_id

  # Written in the form the API returns (string column count, explicit plot
  # type and axis, no empty group list) so a repeat plan shows no change.
  dashboard_json = jsonencode({
    displayName = "${var.name}: AI gateway"
    gridLayout = {
      columns = "2"
      widgets = [
        for w in local.dashboard_widgets : {
          title = w.title
          xyChart = {
            dataSets = [{
              plotType   = "LINE"
              targetAxis = "Y1"
              timeSeriesQuery = {
                timeSeriesFilter = {
                  filter = w.filter
                  aggregation = merge(
                    {
                      alignmentPeriod    = "60s"
                      perSeriesAligner   = w.align
                      crossSeriesReducer = w.reduce
                    },
                    length(w.group) > 0 ? { groupByFields = w.group } : {},
                  )
                }
              }
            }]
          }
        }
      ]
    }
  })
}
