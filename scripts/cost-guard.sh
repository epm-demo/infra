#!/usr/bin/env bash
# Cost guard. Projects AWS spend from WINDOW_START through WINDOW_END from measured gateway
# requests and unit prices, and compares it with the usable budget
# min(CEILING_USD, remaining credits - margin), where margin is two days at the current run rate
# plus MARGIN_FIXED_USD. Read-only: prints the projection and OK or OVER.
#
# Unit prices (eu-north-1, Dec 2026): BASELINE_USD_PER_DAY is the measured cost of the stack under
# light traffic; USD_PER_MILLION_REQUESTS covers HTTP API requests, access-log ingestion, spans,
# Lambda GB-s and ALB per extra request.
#
# Usage (macOS date syntax): AWS_PROFILE=epm-demo scripts/cost-guard.sh
set -euo pipefail

export AWS_REGION="${AWS_REGION:-eu-north-1}"
readonly WINDOW_START="${WINDOW_START:-2026-12-16T00:00:00Z}"
readonly WINDOW_END="${WINDOW_END:-2026-12-24T00:00:00Z}"
readonly CEILING_USD="${CEILING_USD:-170}"
readonly MARGIN_FIXED_USD="${MARGIN_FIXED_USD:-10}"
readonly BASELINE_USD_PER_DAY="${BASELINE_USD_PER_DAY:-3.40}"
readonly USD_PER_MILLION_REQUESTS="${USD_PER_MILLION_REQUESTS:-1.70}"
readonly DAY_S=86400

epoch() {
  date -u -j -f "%Y-%m-%dT%H:%M:%SZ" "$1" +%s
}

iso() {
  date -u -r "$1" +%Y-%m-%dT%H:%M:%SZ
}

gateway_requests() {
  local api_id="$1" from="$2" to="$3"
  aws cloudwatch get-metric-statistics --namespace AWS/ApiGateway --metric-name Count \
    --dimensions "Name=ApiId,Value=$api_id" --statistics Sum --period 3600 \
    --start-time "$(iso "$from")" --end-time "$(iso "$to")" \
    --query 'sum(Datapoints[].Sum)' --output text
}

remaining_credits() {
  aws freetier get-account-plan-state --region us-east-1 \
    --query 'accountPlanRemainingCredits.amount' --output text
}

main() {
  local api_id now start end requests_so_far requests_last_day credits verdict
  api_id=$(aws ssm get-parameter --name /epm-demo/foundation/apigw/api-id --query Parameter.Value --output text)
  now=$(date -u +%s)
  start=$(epoch "$WINDOW_START")
  end=$(epoch "$WINDOW_END")
  requests_so_far=$(gateway_requests "$api_id" "$start" "$now")
  requests_last_day=$(gateway_requests "$api_id" "$((now - DAY_S))" "$now")
  credits=$(remaining_credits)

  verdict=$(awk -v now="$now" -v start="$start" -v end="$end" -v so_far="$requests_so_far" \
    -v last_day="$requests_last_day" -v credits="$credits" -v ceiling="$CEILING_USD" \
    -v margin_fixed="$MARGIN_FIXED_USD" -v baseline="$BASELINE_USD_PER_DAY" \
    -v per_million="$USD_PER_MILLION_REQUESTS" -v day="$DAY_S" 'BEGIN {
      run_rate = baseline + last_day / 1e6 * per_million
      spent = (now - start) / day * baseline + so_far / 1e6 * per_million
      projected = spent + (end - now) / day * run_rate
      usable = credits - (2 * run_rate + margin_fixed)
      if (usable > ceiling) usable = ceiling
      printf "run_rate_usd_per_day=%.2f spent_usd=%.2f projected_usd=%.2f credits_usd=%.2f usable_usd=%.2f ", run_rate, spent, projected, credits, usable
      print (projected > usable ? "OVER" : "OK")
    }')
  echo "$verdict"
  if [[ "$verdict" == *OVER ]]; then
    echo "projection crosses the usable budget" >&2
  fi
}

main "$@"
