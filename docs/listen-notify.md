# LISTEN/NOTIFY Support

`PCTRL-003` adds PostgreSQL LISTEN/NOTIFY helpers for subscription control and notification polling.

## APIs

- `subscribe(client, channel)`
- `unsubscribe(client, channel)`
- `poll_notification(client)`
- `parse_notification_response(payload)`

## Behavior

- Channel names use identifier-safe validation (letters, digits, underscore, max 63 chars, no leading digit).
- `poll_notification` returns `Ok(PgNotificationPollOutcome { notification: None() })` when no notification arrives before `io_timeout_ms`.
- Notification payloads expose `channel`, `payload`, and `backend_pid` from server `NotificationResponse` frames.
- Closed clients return `Closed` for subscribe/unsubscribe/poll paths.
