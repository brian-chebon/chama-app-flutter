# API examples

Byte-for-byte copies of `docs/api/responses/` in chama-platform-laravel's `feat/meetings` (slices after `313bbb4`: meetings, fines, notifications, reports; `me` and `invites.accept` from `313bbb4` itself). The contract tests in
`test/features/*/data/` parse them with the app's DTOs, so a change to the platform's documented responses breaks a
test here. When the platform changes them, copy them again and update the commit above.
