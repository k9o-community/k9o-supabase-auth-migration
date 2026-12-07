# Supabase Auth Migration

Reads users from Supabase Auth, one page at a time, and prepares them for import into Gate.

## Contents

1. [Quick start](#1-quick-start)
2. [What it does and does not do](#2-what-it-does-and-does-not-do)
3. [Requirements](#3-requirements)
4. [Install and configure](#4-install-and-configure)
5. [Troubleshooting](#5-troubleshooting)
6. [What it stores and where it sends data](#6-what-it-stores-and-where-it-sends-data)
7. [Limits](#7-limits)
8. [Placeholders](#8-placeholders)
9. [Where to go next](#9-where-to-go-next)

## 1. Quick start

There is no SDK code example. Send each request as an HTTP `POST` with a JSON body and `Authorization: Bearer <operator-token>` to `<gateway-url>/@<project-slug>/extensions/supabase-auth-migration/v1<path>`, in this order.

| Step | Path | Body | Then |
|---|---|---|---|
| 1 | `/runs/start` | `{ "password_handling": "reset_on_first_sign_in", "project_ref": "<project-ref>" }` | Keep the `run_id` of the answer. |
| 2 | `/runs/step` | `{ "run_id": "<run-id>", "project_ref": "<project-ref>" }` | Repeat until the answer says `done`. |
| 3 | `/runs/platform-register` | `{ "run_id": "<run-id>" }` | Registers the run with the platform. |
| 4 | `/runs/platform-sync` | `{ "run_id": "<run-id>" }` | Repeat until the answer says `done`. |
| 5 | `/runs/platform-status` | `{ "run_id": "<run-id>" }` | Reads the counts. |
| 6 | `/runs/finish` | `{ "run_id": "<run-id>", "outcome": "completed" }` | Ends the run. |

Starting a run:

```sh
curl -X POST "$GATEWAY_URL/@$PROJECT_SLUG/extensions/supabase-auth-migration/v1/runs/start" \
  -H "Authorization: Bearer $OPERATOR_TOKEN" \
  -H "Content-Type: application/json" \
  -d "{ \"password_handling\": \"reset_on_first_sign_in\", \"project_ref\": \"$SUPABASE_PROJECT_REF\" }"
```

One curl example for each route you call: [`/runs/start`](snippets/illustrative/runs_start.sh), [`/runs/step`](snippets/illustrative/runs_step.sh), [`/runs/status`](snippets/illustrative/runs_status.sh), [`/runs/finish`](snippets/illustrative/runs_finish.sh), [`/runs/platform-register`](snippets/illustrative/runs_platform_register.sh), [`/runs/platform-sync`](snippets/illustrative/runs_platform_sync.sh), [`/runs/platform-status`](snippets/illustrative/runs_platform_status.sh). Their variables are listed under [Placeholders](#8-placeholders).

## 2. What it does and does not do

- Extracts Supabase Auth users (id, email and phone) through the Admin API and records any user that cannot be translated as an inconsistency.
- Registers the run with the platform and sends it the id and email of each extracted user, so the platform can do the import.

### Routes

All routes take a JSON `POST` body and are served by one function, `bff`.

| Route | What it does |
|---|---|
| `/runs/start` | Starts a run. The body names `password_handling`. |
| `/runs/step` | Extracts one page of the source. Call it again until the answer says `done`. |
| `/runs/status` | Reads a run: phase, counts and expiry. |
| `/runs/finish` | Ends a run as `completed` or `failed` and sets the seven-day expiry. |
| `/runs/platform-register` | Registers the run with the platform. It never registers twice. |
| `/runs/platform-sync` | Sends the ids and emails of the extracted users to the platform, 200 per call. |
| `/runs/platform-status` | Reads the platform side of a run: counts only. |
| `/runs/purge-expired` | Deletes expired runs and their rows. Called only by the platform's daily `purge-expired-runs` schedule. |

`/runs/step`, `/runs/status`, `/runs/finish` and the three platform routes take `run_id`. `/runs/finish` also takes `outcome` (`completed` or `failed`) and an optional `reason`. A `completed` outcome needs a run whose phase is `translated`. `/runs/start` and `/runs/step` also take `project_ref`.

### Passwords

The operator chooses `password_handling` once, when the run starts: `reset_on_first_sign_in` or `hash_import`. The extension never reads, copies, stores or logs a password hash, salt, MFA factor or token that the source returns. It copies only the named columns listed under "Data stored". With `hash_import`, the platform handles the hashes and the extension never sees them.

## 3. Requirements

- A credential role named `supabase-service-role` (shape `bearer`), bound to the project's service-role key. The platform places the key on the request itself.
- The project host `{ref}.supabase.co`. Each call names the project through `project_ref` (20 characters). The platform refuses a host you did not bind. The extension never holds or sees the key.
- A project with the extension installed and consent given for the permissions in section 4.
- A token the gateway accepts for the extension's routes.
- The runtime: one sandbox function, `bff`, on `bun`, with runtime tier `wasm`.

## 4. Install and configure

Bind the credential in section 3 to the role `supabase-service-role`.

### Permissions

`egress authenticated_send` on `supabase-service-role`, and read, write and schema access to the extension's own tables.

### Settings

None. Feature flags (project scope, all on by default): `enable_shadow_mode`, `enable_rls_translation`, `enable_edge_function_translation`, `enable_realtime_translation`, `enable_mfa_migration`.

The manifest declares one schedule, `purge-expired-runs`, which runs daily.

## 5. Troubleshooting

A failed call answers with an HTTP status and `{ "error": { "code": "<CODE>" } }`. The answer carries no vendor message.

| You see | Cause | Fix |
|---|---|---|
| 400 `SUPABASE_AUTH_MIGRATION_VALIDATION_ERROR` | A body field is missing or not valid. | Send the body shown in section 1. |
| 404 `SUPABASE_AUTH_MIGRATION_RUN_NOT_FOUND` | No run has that `run_id`. Expired runs are deleted. | Start a new run. |
| 409 `SUPABASE_AUTH_MIGRATION_RUN_STATE_INVALID` | The run is not in a phase that allows the call. | Read `/runs/status` and follow the order in section 1. |
| 401 `SUPABASE_AUTH_MIGRATION_SERVICE_ROLE_INVALID` | Supabase refuses the service-role key (401 or 403). | Bind a valid service-role key to `supabase-service-role`. |
| 502 `SUPABASE_AUTH_MIGRATION_API_ERROR` | Supabase answers another non-success status or an unreadable body. | Call `/runs/step` again. |
| 503 `SUPABASE_AUTH_MIGRATION_CREDENTIAL_BROKER_UNAVAILABLE` | The request carried no platform context for the authenticated send. No request was made. | Call the route through the gateway. |
| 409 `SUPABASE_AUTH_MIGRATION_PLATFORM_REFUSED` | The platform refused the request. | A refused registration writes nothing at the platform and can be sent again once the cause is fixed. |
| 502 `SUPABASE_AUTH_MIGRATION_PLATFORM_UNAVAILABLE` | The platform did not answer. | Send the call again. |
| 409 `SUPABASE_AUTH_MIGRATION_NEEDS_OPERATOR` | The outcome of a registration is unknown. The run is never registered again. | An operator checks whether the platform has the run. |
| 500 `SUPABASE_AUTH_MIGRATION_INTERNAL_ERROR` | An unexpected failure. | Read `/runs/status`, then retry the call. |

## 6. What it stores and where it sends data

Tables: `supabase_migration_runs`, `supabase_extracted_users`, `supabase_inconsistencies`.

- `supabase_extracted_users` holds the Supabase user id, email and phone. It is keyed by email for erasure.
- `supabase_inconsistencies` holds the user id, email, the field in question, a severity and an optional resolution note. It is keyed by email.
- `supabase_migration_runs` holds no personal data.

A run ends `completed` or `failed`. Seven days later the schedule deletes it and its rows. A run that is never finished is deleted when its 30-day ceiling passes.

Emails are stored trimmed and lower-cased. A user that cannot be translated and has no email is counted and gets no inconsistency row.

**Outbound.** Source requests go through the platform's authenticated send to `<project-ref>.supabase.co`, under the role `supabase-service-role`. The extension sends the platform the run's password handling and credential role at registration, then the id and email of each extracted user, on the project's `auth-migrations` routes.

## 7. Limits

| Limit | Value |
|---|---|
| Source page per `/runs/step` | 1000 users |
| Users per `/runs/platform-sync` call | 200 |
| Finished run kept | 7 days |
| Unfinished run kept | 30 days |
| Expired runs deleted per purge | at most 1000 |
| `reason` on `/runs/finish` | 1 to 64 characters from `A-Z`, `0-9` and `_` |

## 8. Placeholders

| Placeholder | Meaning |
|---|---|
| `<gateway-url>` | The base URL of the project's gateway. |
| `<project-slug>` | The project's slug. |
| `<operator-token>` | A token the gateway accepts for the extension's routes. |
| `<path>` | A route path from section 2. |
| `<run-id>` | The `run_id` that `/runs/start` returns. |
| `<CODE>` | An error code from section 5. |
| `<project-ref>` | Your Supabase project ref: 20 characters from `a-z` and `0-9`. It is the `{ref}` in the host `{ref}.supabase.co`. |
| `{ref}` | The same value as `<project-ref>`. |
| `$GATEWAY_URL` | The base URL of the project's gateway. |
| `$PROJECT_SLUG` | The project's slug. |
| `$OPERATOR_TOKEN` | A token the gateway accepts for the extension's routes. |
| `$RUN_ID` | The `run_id` that `/runs/start` returns. |
| `$SUPABASE_PROJECT_REF` | The same value as `<project-ref>`. |

## 9. Where to go next

- [Examples](snippets/illustrative/)
