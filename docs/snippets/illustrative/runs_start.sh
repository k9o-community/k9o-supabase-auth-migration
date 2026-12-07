# Illustrative: shows the shape of the call. Replace the placeholders for your project.
curl -X POST "$GATEWAY_URL/@$PROJECT_SLUG/extensions/supabase-auth-migration/v1/runs/start" \
  -H "Authorization: Bearer $OPERATOR_TOKEN" \
  -H "Content-Type: application/json" \
  -d "{ \"password_handling\": \"reset_on_first_sign_in\", \"project_ref\": \"$SUPABASE_PROJECT_REF\" }"
