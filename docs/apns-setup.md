# Kiko APNs configuration and later acceptance

2026-12-03 · project `/Users/shangbao666/Desktop/Project/Kiko` · bundle/topic `com.kiko.app`.

This is an operator checklist for the notification module being developed. It is not evidence of signing, configured keys, provider connection or received notifications. Current delivery keeps backend dispatch disabled. No Apple provider request or native run has been performed.

## External setup later

1. Use the Apple Developer team that owns Kiko. Enable Push Notifications for the actual App ID, configure the Xcode signing team and refresh the appropriate development/distribution profiles. Debug uses development/sandbox and Release production; the entitlement and runtime environment must agree. See [Apple registration guide](https://developer.apple.com/documentation/usernotifications/registering-your-app-with-apns).
2. Create/use an APNs authentication key authorized for the actual team/topic/environment. Configure `APNS_TEAM_ID`, `APNS_KEY_ID` and `APNS_PRIVATE_KEY` only in this company Supabase project's Edge Secrets. Do not place a private key in the App, repository, examples, screenshots or chat. Team/topic/key authorization must be checked against the actual Apple account. See [Apple token authentication](https://developer.apple.com/documentation/usernotifications/establishing-a-token-based-connection-to-apns).
3. Confirm the deployed Edge runtime supports the adapter's HTTP/2-only transport with the real credentials. The Deno API exposing HTTP/2 options is source compatibility evidence, not proof of this hosted deployment's connection. Do not substitute a silent HTTP/1 fallback. See [Deno Fetch client](https://docs.deno.com/api/deno/fetch/).
4. After the preceding checks, a trusted operator can enable dispatch through the service-only configuration RPC documented in push-operator.md. Public clients cannot enable it. The current task does not configure secrets, enable dispatch or invoke this operation.

## Acceptance after explicit runtime authorization

Use actual isolated accounts and physical devices under a separately authorized acceptance session; do not treat placeholder tokens or anonymous rejection checks as positive evidence.

- Check the actual Settings → Notifications entry, system permission prompt/denial/retry and app relaunch without a repeated automatic prompt. Confirm OS permission and server registration are shown accurately.
- Register the token returned by Apple through the actual authenticated challenge flow; check correct environment/topic and the current binding version without copying raw token/private capability into reports.
- Use a real permitted message or follow/like/comment event, verify server queue state, APNs response and actual device display separately. The alert must contain only generic text and an opaque event ID.
- Tap from cold launch, signed-out login, active root, a draft and a modal. Confirm actual recipient authorization and source re-fetch; no forced draft dismissal, stale account route or private target leak.
- Check switching accounts/token rotation and delayed binding/unregister/detach/410 responses. Confirm old operations do not remove a newer binding, and revoked permission reconciles after process restart.
- Check read/deleted/blocked/pending-account sources, expired events, retries/lease expiry and account deletion FK cleanup. Real deletion/provider/concurrency acceptance was not performed during source delivery.

APNs is best effort. Server retry stops after its five-minute delivery TTL; Apple's expiration and device display are not guaranteed deadlines. An APNs200 response is provider acceptance, not proof that a device displayed an alert. Previously in-flight/delivered alerts cannot be recalled on logout or account deletion. See [Apple request and expiration behavior](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns).
