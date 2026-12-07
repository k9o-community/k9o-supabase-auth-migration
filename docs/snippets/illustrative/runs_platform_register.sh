# Illustrative: shows the shape of the call. Replace the placeholders for your project.
curl -X POST "$GATEWAY_URL/@$PROJECT_SLUG/extensions/supabase-auth-migration/v1/runs/platform-register" \
  -H "Authorization: Bearer $OPERATOR_TOKEN" \
  -H "Content-Type: application/json" \
  -d "{ \"run_id\": \"$RUN_ID\" }"
