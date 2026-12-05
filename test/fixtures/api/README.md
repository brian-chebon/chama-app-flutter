# API examples

Byte-for-byte copies of `docs/api/responses/` in chama-platform-laravel at commit `02944ec` (feat/stk-idempotency). The contract tests in
`test/features/*/data/` parse them with the app's DTOs, so a change to the platform's documented responses breaks a
test here. When the platform changes them, copy them again and update the commit above.
