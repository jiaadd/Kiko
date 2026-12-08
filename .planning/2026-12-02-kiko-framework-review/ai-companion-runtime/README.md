# AI companion iOS runtime acceptance

Date:2026-12-07. User explicitly authorized iOS build/run acceptance. Current Kiko root only. Independent QA account/simulator; retain original11accounts, Alex475Diamonds and all8StoreKit1IDs.

Status: completed for this Simulator acceptance scope. Final199native tests passed/0failed. Actual UI and business checks completed with the limits below. Prior static/cloud delivery remains in ../ai-companion/; early failures below are historical and superseded by final verification.

## Final evidence

- native-final.log: xcodebuild test exit0 /199executed/0fail/TEST SUCCEEDED. native-binding.log: same final artifact test-without-building /199/0; repeated only to capture actual business+test loaded UUIDs, not398distinctcases.
- source-final.json:169source/project/resource hashes unchanged through final handover. artifact-final.json:49built/QA-installed files identical, temporaryvoicefiles0. Actualsample runtime-final-sample.txt loads businessB5A65A4D-A3C5-3645-A603-2E268A623284 andtest625477C1-CF6F-34FF-9900-E60AC67F6851 (PID64243).
- retained-install-final.json: originaliPhone17Pro has the same49-file artifact, launchedPID66027 and observed18+entry. IndependentQAdevice deleted after evidence.
- runtime-final.json: normal-RPC conversation deletion/rights retention, acceptedaccountdeletion, normalworkerpurged readbacks, original11profiles/Alex475/0reserved/8SKUcatalog unchanged.
- Live registration/mismatch, sharing decline→reenable→chatroot,3roles,0balancefailure,2actual5DiamondAIreplies, report, fixedhistory/newchat, profile/personality, memorycreate/delete/off, light/dark,11photo/18bundle,privateoriginals/reload, logout/relogin andaccepteddeletionstatus routing checked.
- OnlyindependentQA received a100Diamondpromotionalfixture.100−5−5−11−18=61; nofakeApplepurchase. QAAuth/profile/privatecompanion/wallet/storage0 afterpurge; deletion3hsafetytail retained, notclaimedfinished.

## Exact limits

- Native deletion confirmation/cancel was inspected. Final deletes used normalserviceRPC bound to the disposableQA; nativeRefresh andCheckrequeststatus then verified resulting list/acceptedroot. Do not describe the finalnativeConfirm button asclicked.
- Mic/Speech permission sheets,start/stopandcorrectListening/Transcribing/failurestates observed. SimulatorSpeechfailed; inputrecoverable,nocharge,tempfiles0. Successfulhardwaretranscript/send/playbackstillunverified. Reviewedtranscript edits/send-once/sessionclear have a passing nativecontract regression; priorHTTPaudioupload/playback remains separate evidence.
- WalletUI/catalog/history passed. PrioruseracceptedAppleloginpopup milestone retained; no newcheckout/credentials/payment/settlement. ConfiguredreferenceUSD is notproof ofreturnedSKProduct.
- Currentproduct hasAIreplyReport; no exposedhumanchat/block/blacklist. Oldtravelcode/data remain withoutnewproductentry.
- NoArchive/IPA/AppStoresubmission/push/signingconfigurationchange. Swift5/iOS16/UIKit unchanged; simulator signing onlyvia temporarycommandlineentitlements.

## Screenshots and report

- 01/03/04 are intermediatebefore/fix snapshots, not finalvisualproof.05privatephoto and06wallethistory show actualcompletedactions.
- 07-account-final.png,08-deletion-review.png,09-deletion-accepted.png,10-retained-simulator-entry.png are finalsource UI observations. Originalsimulator uses systemLight; QA wasDark.
- Fulluser-facingmatrix: docs/AI陪伴iOS运行验收-2026-12-07.md. visual-notes.md retains chronological actualfindings, including initialfailedstates.

## Build01 failure and minimal fix
Actual xcodebuild exit65: CompanionRoleViewController stored button named next collides with UIResponder.next (two compiler diagnostics). Renamed only that button to talkButton; build02 is verification. Existing Swift6-mode advisory warnings do not change currentSwift5 language target.

## Native01
195testsexecuted/3fail, not0tests. All failures in accountdeletion/root checks still cast oldWelcomeViewController. Updated casts to actualCompanionAgeViewController and retained exact neutral/accepted notice text assertions; new root note now preserves accountDeletionNotice accessibilityidentifier.192othercasespassed. Build/test02 verifies. Runtime sample matches businessUUID488864D5-F49B-310E-9C00-2D8E36A086F9 and actual loadedtestUUIDD35C30C7-41D3-37C8-810B-30E3039D5BE5 for this firstsnapshot.
