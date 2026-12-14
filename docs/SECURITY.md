# Security

- Never ship `SUPABASE_SERVICE_ROLE_KEY` in mobile/admin. Client env vars are public by design (anon key).
- Roles/permissions are only written by super admins (never to themselves) and are audited in `audit_logs`.
- Room credentials: readable only by registered participants, the organizer and authorized admins.
- Wallets, reward claims, ad rewards: no client writes; only SQL functions / service role.
- Private messages are not readable by admins; reports store a snapshot taken at report time.
- Paid registrations stay `payment_pending` until the backend (service role) confirms payment.
- Client-side role checks (auth gate, admin nav) are UX only.
