# API examples

Byte-for-byte copies of `docs/api/responses/` in chama-platform-laravel's `feat/meetings` (slices after `313bbb4`: meetings, fines, notifications, reports; `me` and `invites.accept` from `313bbb4` itself). The contract tests in
`test/features/*/data/` parse them with the app's DTOs, so a change to the platform's documented responses breaks a
test here. When the platform changes them, copy them again and update the commit above.

`realtime.json`, `realtime.off.json` and `broadcasting.auth.json` are the documented examples of `GET realtime` and
`POST broadcasting/auth` (platform ADR 0013), which the platform writes inline on its controllers
(`app/Http/Controllers/Api/V1/Realtime/`) rather than in `docs/api/responses/`.

`meetings.minutes.summary.json` and `meetings.minutes.summary.store.json` are the AI summary's documented responses
(`GET` and `POST meetings/{id}/minutes/summary`, platform ADR 0014) from the platform's 2026-12-06 AI slice. That slice
also rewrote the platform's other examples, whose ids moved (its audit log takes an id per official
request); the copies here keep the older ids.

`me.locale.json` is the documented answer of `PUT me/locale` (the app's language saved on the account), from the same day.

`documents.index.json` is the documented answer of `GET groups/{g}/documents` (the current version of each document), from 2026-12-06.

`ask.store.json`, `ai-requests.show.json` and `ai-requests.index.json` are the documented answers of `POST groups/{g}/ask` and `GET groups/{g}/ai-requests[/{id}]` (a question to the records, answered by the platform's fake driver with one quote), from 2026-12-06.

`monthly-notes.index.json` is the documented answer of `GET groups/{g}/monthly-notes` (the member's notes on past months, written by the platform's fake driver from the figures in `facts`), from 2026-12-06.

`payments.stk.json` and `payments.show.json` are from the platform's 2026-12-07 slice that lets a prompt pay a fine or
a loan: both carry `for` (`type`, `id`, `name`), and `schedule` is null for a fine or a loan. Their ids moved with
that slice's other examples.
