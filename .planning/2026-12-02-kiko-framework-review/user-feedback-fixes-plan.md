# User feedback fixes — 2026-12-04

## Authorized scope and design

User expressly requests fixes plus actualAItests/current495balance; existingprojectruntimeauthorization continues. Preserve UIKit/Swift5/iOS16/English/prototype/com.kiko.app, companyKikoSupabasedmbxaalmrqnypjprlwbx. No signing change/commit/push. User-retainedAlex UUID2e35f25f-6335-4600-a7ee-7fadb22631e8 and10ownedpersonas mustnotbeQAdeleted.

1. Photo posts alongside videos: same Add to flow supports1–9JPEG photos, optionalcaption/destination, existing10Diamond/post reviewreserve/commit/rejectrelease rules. Nativegallerydisplay/swipe, like/save/comment/report/profilemine, serverimmutablemedia/realStorage/signatures/moderation/block/deletionremain. No image-as-fakeMP4 workaround. Existingvideoclientscompatible.
2. Notification dots: enteringvisibleMessages/News markexistingactivitynotificationsread inone serveroperation; privatechatunreadnotgloballycleared. Error/realtime/readstatecoherent.
3. Remarks: owner-onlySupabasestoredfriendremark, editable/clear, nooverwritingpeerpublicname or exposuretoothers. MeFriendsbecomesrealbuttonandopensmutualfriendslist, notallfollowing.
4. Calls: audio/videoentrybuttonsupperrightchat, permissions atinitiation, microphoneandaudioconfig, videocameraactualAVCapturepreviewwhenavailable. No 'Camera unavailable' diagnosticcardor fakeowncameraimage; denied/restricted:nofakegrant, showappropriateSettingsaction. Useracceptscallpresentationascompleted; noRTCexpansion.
5. Homepostreportvisibleaccessiblefromfeed, reusesrealreportflow/results.
6. Wallet: remove misleadingblanketcan'trechargelabels; StoreKit1actualselection/Continue/paymentrequest. Keeptruthfulstoreavailability/price/errors, don't creditwithoutverification. UseracceptspreviousAppleloginpopupasasufficientUIacceptance; no realcharge/repeataccountpasswordentry withoutneed.
7. Saved: saveaselectionofexistingownedlicensedpublicworksintoAlexvianormalsaveAPI; nofakeplaceholderdata/globalcontentpollution.
8. AI: actualcurrentaccountconsent/status/quickprompts/customsend/response/history/idempotentcharge/wallet/livepersist, nativeentryanderror/retry. Reportactualchecks/limitedproviderfactualquality, neverclaimunboundedallquestionsguarantee.

## Ownership / implementation plan

- [x] Root: UIKitphoto publishing/model/feed/detail/grid+homereport, AIhostedtests, Savedseeding, finalintegration/nativebuildtests/screenshots, sharedplan.
- [x] social worker: SocialModels/Service/UI/People/Profile/Conversations/Notifications/Realtime, SocialRouter, CommunityMeFriendsbutton, CommunityTabBarwiring; socialRPC migrationandEdgeactions forprivate remarks/friends, batchingread; own tests. Do not edit ChatViewController/Call/Wallet/CommunityModels or photo backend.
- [x] call-wallet worker: CallViewController, ChatViewController upperrightactions, Wallet featurefiles, own tests, Info.plistpermissiononlyifmissing. No SocialModels/Service/Router/Me/TabBar edits or backenddeploy. Coordinate remarkdisplaywithsocialworker.
- [x] media-backend worker: supabase communityfunction/tests, additivephotomigration, deletionStoragecoverage, APIcontractdocs. No nativeSwift or socialEdge/migrations. Sendcontractbeforeimplementing. Rootwilldeploy/hostedtestonlyafterreview.
- [x] Final: reviewworkers, deployreviewedmigrations/functions, targetedbackend/nativechecks, actualappUIagainstprototype, preserveusersessions/currentuseractivity. RemoveonlyownedQAfixtures; no broadcleanup. Formal App Store catalog remains the explicit external configuration limit below.

## Evidence discipline

Usefailingregressionsbeforefixeswherebehaviorriskmatters, staticSwiftparseforallchangedfiles, freshnativebuild/rununderrootonly. No XcodeBuildMCPtoolsexposed: useactualavailablexcodebuild/simctlandXCTestcontrolledfallback ratherthanclaimMCPused. Keepnewandprior137evidenceseparate. Passwords/tokensonlyfunctions/Nodeprocessmemory, nofiles/logs. CurrentNodeREPLoldapihelperhasstalesessionclosure: allnewrequestsshouldtakeexplicitcurrenttoken.

## Integration acceptance — 2026-12-04

- Current native run `feedback-root/native-tests04.log`: 163 executed, 0 failures, exit 0. Tests01 compile closure error and tests02 two malformed fixtures were fixed; tests03 161/0 then two real UI layout regressions added RED and fixed for final163/0.
- Deployed photo migration `20261204061821`, social migration `20261204061841`; community5/social3/privacy2 ACTIVE, five source files exact cloud readback. Community/social Deno72pass/0fail/4ignored; ignored independent PG concurrency is not counted as executed.
- Actual native UI: photos3 selected/prepared/previewed/discarded; compact layout and visible title; report form; Friends3/chat/private Remark editor; News16→0 simply entering; actual sequential mic/camera prompts; both call presentation/end-return; AI four saved replies/history; Saved six loaded cards. User prototype styling preserved, no broad redesign.
- Hosted independent QA: three actual JPEGs published after review; like/save/comment/report/progress/delete; friend remark create/edit/clear/private isolation; bulk activity reads preserve private chat unread. Both QA accounts normal-deleted, Auth/profile/wallet/remarks/post/Storage0; jobs purged, existing safety window retained. Alex plus ten personas and13published works retained.
- Alex AI20spent, available475/reserved0; saved6; no new gift or purchase. Only agent-owned Alex HTTP session may be locally revoked at finalization; native/user sessions must remain.
- Formal StoreKit com.kiko.app catalog still returns no products. Prior isolated Apple login popup retains user-accepted PASS; do not fake formal availability, prices, settlement or credit. This external catalog limitation is explicit in delivery, not silently checked off as real purchasing.
- `source-final.json`188 files and `bundle-final.json`49 built/installed exact files; runtime businessUUID8E5F64EF-B598-3505-8FAB-9FB309F54420. TestUUID395C72A5-C9C2-3885-B8A9-4D613CA05440 from built bundle; UI sample does not attest runtime test loading.
- Independent read-only review complete: Critical0/Important0, all188 source hashes matched, no required code changes. See `feedback-root/independent-review.md`. Own Alex HTTP session logged out with scope=local204; native/user sessions untouched. Delivery `docs/反馈修复与验收-2026-12-04.md` and `feedback-root/README.md`.

## Recharge follow-up — 2026-12-04

Supersedes the disabled/missing-price UI in the earlier163-test revision. User correctly pointed out that configured prices exist and requested HiHey A-face behavior. Read-only reference confirmed configured USD fallback, Apple localized price preference and selected-product lookup before normal purchase. Kiko now returns `reference_usd` in normal snapshot, displays all eight configured US$ prices, selects the first catalog tier and enables catalog selection/Continue even while Apple metadata is absent. Continue resolves an actual selected SKProduct before any order/payment; cancellation and existing settlement guards remain. Original seven IDs and added `com.kiko.app.diamonds.1499` /US$14.99/2100 remain; no economy/signing/bundle/HiHey changes.

Reviewed migration `20261204071255_wallet_catalog_reference_prices.sql` deployed to company Kiko. Hosted eight-price readback matches catalog; Alex remains475available/0reserved. Native full165/0 and focused SQL9/0 passed; actual Simulator observed all eight labels, enabled Continue and selecting added tier. Independent review Critical0/Important0. New evidence/source/bundle identity and current-only HTTP-session cleanup are in `wallet-reference-price/README.md`; earlier163 evidence remains historical. No repeat Apple sign-in/financial confirmation/credit.
