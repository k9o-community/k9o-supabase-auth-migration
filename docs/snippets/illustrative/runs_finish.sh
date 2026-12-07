# Illustrative: shows the shape of the call. Replace the placeholders for your project.
# "outcome" is "completed" or "failed"; "reason" is optional.
curl -X POST "$GATEWAY_URL/@$PROJECT_SLUG/extensions/supabase-auth-migration/v1/runs/finish" \
  -H "Authorization: Bearer $OPERATOR_TOKEN" \
  -H "Content-Type: application/json" \
  -d "{ \"run_id\": \"$RUN_ID\", \"outcome\": \"completed\" }"
