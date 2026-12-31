# API errors

Every error from the API comes back in one shape, whatever the endpoint.

```json
{
  "errors": [
    {"field": "amount", "code": "required", "message": "This field is required."},
    {"field": null, "code": "not_found", "message": "Not found."}
  ]
}
```

- `field` names the request field at fault, or is `null` when the error is about the request as a whole. Nested
  fields use dots (`rules.BILLS_DUE_SOON.days_before`).
- `code` is stable and meant for code: `required`, `invalid`, `unique`, `does_not_exist`, `not_found`,
  `not_owner`, `permission_denied`, `disabled`, `already_paid` and so on.
- `message` is for people and may change.
- A few endpoints add keys beside `errors` (for example the file-import preview adds `columns`).

## Status codes

| Status | When |
| --- | --- |
| 400 | The input is missing or invalid, including an id in the body that names a record this pusher does not have (`field` names it). |
| 401 | Not signed in. |
| 403 | Signed in and shared on the pusher, but the action is for the pusher's owner only (`code: not_owner`): pusher settings, deleting the pusher, sharing, the audit log and Discord notifications. |
| 403 | Signed in and shared on the pusher, but only to view it (`code: read_only`): any change to shared data. |
| 404 | The pusher named by `pusher_key` does not exist or is not shared with you, or the record the request addresses (its `id`) is not in that pusher. `code: document_file_missing` means that the document exists but its file is lost from storage. |
| 400 | An account can't be deleted yet: `only_admin`, `choice_needed` (an environment others use has no choice), `not_a_member` (the new owner has no access). |
| 400 | A sign-in or connection from the Android app has ended (`code: connect_expired`), or that account of the service is connected to someone else (`code: connected_to_someone_else`). |
| 401 | A home screen widget is signed out: open the app to get a new token. |
| 409 | A calculator scenario changed since the copy the client last saw. |
| 503 | An optional integration (Plaid, Discord, automatic transfers) is switched off on this server, or the document store cannot be reached or read (`code: storage_unavailable`). |

Validation runs before the lookup, so a request that is both malformed and aimed at a missing record gets the 400.

## What changed for clients

Before this release the API answered in several shapes (`{"error": "..."}`, `{"status": "error", "message": ...}`,
`{"errors": "..."}`, `{"field": ["..."]}` and a bare string), and it answered 400 for a pusher or record that
was missing or belonged to someone else. Clients need these changes in `pennypusher-client-rn`:

1. `packages/core/src/api/apiRequestHelpers.ts`, `extractApiErrorMessage`: read `errors[].message` first (join
   them, prefixing `field` when it is set); keep the old branches only while older servers are supported.
2. `packages/core/src/api/entityApi.ts` `auditErrorMessage`, `preferencesApi.ts` and `goalApi.ts`: these parse
   `errors` as a string or a `{field: message}` object. Switch them to the list form, or drop them in favour of
   the shared extractor.
3. `plaidApi.ts` `isPlaidNotConfigured`: the 503 check still works; the message now sits in
   `errors[0].message` instead of `error`.
4. Treat 404 as "this pusher or record is gone or not yours": for example, drop a stale selected pusher instead of
   showing a validation error.
5. 403 now also means "owner only". `ApiClient.ts` and `client/src/store/api/apiFetch.ts` refresh the CSRF token
   and retry once on any 403 for cookie sessions; that retry is harmless but wasted for `code: not_owner`, so skip
   it when the body carries that code.
