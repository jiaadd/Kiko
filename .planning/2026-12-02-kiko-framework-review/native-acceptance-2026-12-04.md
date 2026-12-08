# Kiko native acceptance — 2026-12-04

## Scope
User explicitly authorizes actual iOS build/run and UI tests from Logo, aligned to supplied42prototypePNG and every agreed feature loop. Existing voice/video UI presentation counts PASS, no RTC expansion. Previously observed Apple login popup counts recharge PASS; no real transaction required and do not repeat payment. Preserve UIKit/Swift5/iOS16/English/com.kiko.app and Automatic/noTeam. No commit/push. Root alone operates device/build/cloud; agents read-only reviews initially.

## Current phase
Acceptance complete for the tested scope; external mail/APNs/public legal gates are explicitly recorded in the dated report. Existing booted iPhone17Pro/iOS26 BD60EEAC-9AD4-4E40-B5B3-EDF4DB996891, native CUA, Xcode CLI fallback (no XcodeBuildMCP). Latest provider/consent/legal and final UI fixes are covered by final tests04:137passed/0failed. Older132/136results remain historical.

## Tasks
- [x] Build-for-testing current App and tests with temporary simulator-only entitlement override; preserve real signing metadata.
- [x] Execute all discovered tests (final137passed/0failed, tests04), retain counts/resultbundle and loaded business/test identity.
- [x] From Logo/launch/onboarding/Welcome/login/legal inspect actual screenshots against original references; fix concrete deviations.
- [x] Exercise home video/interaction/search/Saved, profile/follow/fans/block/report, News/chat/calls, publish/destination/checkin/wallet, AI/consent/history/revoke, settings/help/reports/edit-profile/logout/delete with isolated QA identities. Never write as or delete existing content accounts. Sensitive credentials stay in memory, never files/logs.
- [x] Review and fix observed defects, rebuild changed source and rerun necessary gates. Record any externally untestable condition truthfully.
- [x] Final source/artifact/UI/backend receipts, QA cleanup and concise delivery. Do not claim universal guarantee based on finite testing.

## Evidence
native-acceptance-2026-12-04/ (source hashes, screenshots, logs, receipts).

## Next Step
Delivered current report docs/运行验收与原型对照-2026-12-04.md. No remaining independent work in this acceptance run; mail delivery, real-device APNs and public legal URL are unverified external gates.


## Runtime evidence update 11:10 CST
Build01 and resource/illustration-correctedBuild02 succeeded. Native real login used isolated QA user5e696793-66ce-4fbf-9118-c323e9055463, profile Kiko UI Verification. CUA screenshots01–14 prove onboarding/Welcome/legal1.1/crosslink/loginvalidation/home/video playback+pause/comments/profile/chat/video+audio displays/mute/end. CUA paste/typeText did not populateSimulator fields; AX setValue did and login succeeded. This was tooling input behavior, not App authfailure. CUA multi-getState helper exceededMRTR10rounds, nextcall reset after~293s; avoid looping native API calls. Separate Node REPL also reset, losing only ephemeral QA credentials. Do not recreate/recover a password from files. QA remains authenticated in native Keychain; backend/admin cleanup can use exact supported deletion RPC and own live session under companyMCP. No secret saved. Root now executes135expectedtests while restoring tools and preparing remaining flows.

## Runtime update 11:26 CST
Build02 native135tests passed0failures. UI15–40 adds actual Me/fan→chat received/readbadge2→1/checkin0→10/ledger/Walletpackage unavailable truthful currentbundle; AI consentcancel→nocharge, consentaccept→explicitSend→realcompletedanswer,10→5, history/reentry readable; publishdestinationJapan search/select, nativePHPickercancel (no personalmedia selected or saved); HomeSearchVenice submitted by focusedReturn→oneVenice result thenClear→feedrestores; Following/Saved empty states; EditProfileentry; Settings/Help/sixFAQ/SiliconFlowhelp/contactemailfallbackCopy/MyReportsempty/Blacklistempty/Deleteconfirmation visible. Native setValue changes fields but does not focus; clickfield then pressKey Return does actual search. CUA coordinate behavior needs care: full screenshotbackcoordinates132,320 worked;66,160 did not. No Appscroll defect inferred from the earlier failed mouse scroll/drag. Prefer actual AX presses and verify screenshot state.

Found actual notificationbody clipping in25; sourcecausecontentViewframe manually inset afterautomaticDimension. Agent replaceswith constrainedcard, dotinside, adds actualUITableView short/long-body at320/430width regression; walletISOformat+AIusecopyfixed. Build03 ongoing then136tests and native25/18rechecks. Independentbackend-review40/40businesschecks passed, twoQAcreated/normalDELETE/purged with exact business/storage0. Includes actual5diamondAI/consent/revoke and realMP4→reserve10→approvecommit→edit/delete. Two retainedtimingprobes not countedPASS. Additionalcommunitylike/comment/save/avatars/notifications tests delegated with ownQA; no root/peer/official mutation.

## Runtime update 11:34 CST
Build03 +136tests0failures passed, including actualUITableView notification row regression. Installed49fileSHA manifest exactly matchesbuiltbundle, businessC194664D-AEEC-34EC-9F4C-DA9125F5D5A6/tests15F1154B-F0FF-352A-A9AF-1CC64C2A1B07. Runtime sample identity captured. Native41 blockeduserlist,42 readableledgerincludingAIreserve/commit/checkin,43 updatedwalletAIcopy,44 notificationunclippedanddotinside,45 notificationread→profile→backNewsbadg cleared. TrustedRPC using ownliveQA sessions usedonly toprepareAblock/unblock/Brefollowfixtures; clientauth not claimedfortrustedfixturewrites. Community supplemental27/27actualchecks passed; ownQAandvideo cleaned naturally. Total67backendbusinesschecks, retainedtime/incorrectexpectationprobe details notsilentlydiscarded.

Visualreview found furtheractualpolishdefects in15–40: sharedoutlinedheadingblackstroke/shadowdoubleappearance, SocialIdentityCellmanuallyinsetcontentViewdistortingavatar, emptyEditProfileBiohasnovisibleprompt. Assignedboundedfixes+nativefinalrecheck. Build04/finalidentityreceipts willreplace03currentfinalmanifest.


## Final acceptance 11:51 CST
Final source after native avatar discovery compiled and executed137XCTest/0failures, tests04exit0. Native first-layout avatar defect reproduced byremovingextra forcedcelllayout fromregression: red1test/4assertions, thenremoveddynamicradiusoverridewhilefixed52x52/radius26 retained. Finalnative47roundavatar,48GeorgiaBoldItalicoutlinedcheckin,49visibleBio,50News,51AIhistory/title,52transparentWelcome,53Login,54Recoveryvalidation. ActualLogOut→onboarding→Welcome verified; no privatePhotos selected. Actualcoldlaunch46valid: same finallaunchresourcehashes.

124source/resource/projectfilehashesrefreshed;49installedfilehashesmatchbuilt. FinalbusinessUUIDE1C3F5F7-CA8E-3523-A7F0-46433C6208B8 / testbundle83C71637-1BD0-3C21-A017-6E7A4FAAD445. UIprocess46895sampleconfirmbusinessload; no claimthatUIprocesssampleatteststestruntimebundle. source-final/artifact-final/installed-final/runtime-identity replacedstaleBuild03receipts. Finaltests04sourceunchangedafterverification.

40+27hostedbusinesschecksPASS,4classifiedtiming/expectationprobesretained. AllagentQAandrootA/BclearedusingnormalDELETEandnaturalworker; root22exactbusiness/Auth/Storagecounts0,twojobspurged,last_errorNULL. Global10official/10published/35comments/40likes/21follows/40Storage. Noofficialcontentremoved. Purgednotfinishedunder3hmargin. root-cleanup.jsonretained.

Currentreportdocs/运行验收与原型对照-2026-12-04.md recordsUI/prototypemap,acceptedcalls/paymentcriteria,actualbusinessloops,fixes/evidenceandexternalgates: SMTPmailbox/resetcallbacks,APNstrue-devicearrival,publiclegalHTTPSunverified. FormalStoreKitsettlementisoutsideuserpopup-onlycriterion. No pixelidentity/universalguaranteeclaim; no commit/push/merge.
