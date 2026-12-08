# Runtime visual comparison notes

2026-12-07. Compare actual new app rendering against 海外A面20, not prior travel screenshots.

## References re-opened

- 首页.png: dark blue/purple rounded header; character avatar/name left; character/account actions right; photo hero background; white AI and pink outgoing bubbles; fixed dark microphone/text/camera composer; locked photo with11Diamond treatment.
- 我的.png: dark blue/purple gradient, centered Account title, compact back control, leading-aligned settings rows separated by rules, chevrons and trailing detail values.

Current source uses capsule settings rows and a centered role title with account on left. Await real rendering before deciding visual corrections. Existing approval requires fixed History/Newchat as well as original role/account actions, so preserve their reachability when aligning header.

## Runtime status

Build01 and isolated simulator boot started. No visual or functional pass claimed yet.

## First live pass

- Native02:195executed/0fail after next-button naming and new-root notice/test corrections. Actual native launch on isolatediPhone17Pro/iOS26.
- Under18 blocks access and can return; adult entry opens email/password. New email opens explicit Confirm password; mismatch rejected; corrected confirmation created independentQA kiko.qa.mxcsyscu@example.com. No password recorded.
- Decline sharing → Account → cycle3roles → chooseLuna → Privacy → re-enable → Agree restored the actual chat root. Corrected navigation flow verified live.
- Actual differences: first age screen shows squarebrand instead of prototype18+art; Account is sparse capsule rows with extra Make it yours heading; role name/tags are left-aligned, arrows beside the CTA; chat title/account positioning differs and navigation items are missing from SimulatorAX despite taps working. Input placeholder and form heading still carry older styling.
- Actual bug: multi-line What is shared is rendered as a huge capsule button, clipping text along the rounded edges. Make it a readable static disclosure and give other multi-line actions safe corners.
- Chat empty state always shows Load earlier messages; only show earlier-loading when another page may exist. Fixed composer currently occupies excessive vertical space and lacks dark backing against bright hero; align with prototype while retaining price/balance and fixedHistory/Newchat.
- Captured01-account-before.png. QA initially0Diamonds; original11profiles/Alex475/0reserved/8products verified before setup. Next: scoped UIKit layout fix, then functionalQA credits only.

- 首次选角色.png: full-bleed portrait; previous/next controls near vertical center; centered large name/tag pills/short description and full-width gradient Talk to her near bottom.
- 相机.png: Ask for a photo presented as light sheet with category headings, wrapping selectable pill options and final Ask her; actual current gallery only has known tags, so options must reflect available inventory rather than copy impossible prototype choices.

## Layout corrections and negative consumption

- Two new UIKit regressions first failed on the observed disclosure/header defects (layout-red:2executed/3assertionfailures). After correction all10CompanionContractTests pass in layout-green.
- Account uses compact separator rows and refreshed setting values; removed extra heading. Role controls moved to portrait center, with centered names/tag chips and full-width gradient CTA. Age screen uses the supplied18+art crop. Login fields have readable dynamic placeholders and system headings.
- Chat now uses accessible fixed avatar/role/account/History/Newchat header and compact dark composer. Empty chat has no earlier-message action. First live rendering revealed hero face covered by the header and body-only avatar; build03 corrects hero top and head crop.
- Native0Diamond submission returned insufficient-balance guidance, kept the original input, released pending UI, and created0requests/0entries. A scoped100Diamond promotional QA fixture was then granted once to the independent QA UUID. No StoreKit purchase record or original wallet changed.

## Native positive checks

- Two actual UI submissions returned AI answers; account90Diamonds/0reserved,2replyentries,1memory,1report. NameTaylor/EuropeLondon and personality0.7playfulness/0.8verbosity persisted. SQL snapshot in live-first-pass.json.
- Native memory enable, reply reporting with received receipt, fixed Newchat creation and history reopening observed. Scroll/drag wrappers did not move the simulator table; its explicitly exposed ScrollDown accessibility action did, revealing the complete eight-item reply while History/Newchat stayed fixed. No app scroll defect inferred from the wrapper failure.
- Actual photo screen revealed gradient layer drawn over primary title. Pixel-level UIKit regression reproduced0white-titlepixels in button-red(1executed/1failed). Moved gradient into UIButton background configuration; all11contract/nativeUI regressions pass in button-green. Photo criteria now use prototype-style labeled option pills from actual inventory, replacing menus. Compact header labels made single-line, memory switch named for accessibility.

## Photos, voice permissions and settings

- Native Bookshop+Afternoon criteria yielded no match/no charge; Bookshop+Morning yielded one actual photo. Confirmed11Diamond unlock, private original display/reload and Viewphoto ownership state. Sophie2photo bundle charged18 once and both photos changed to Viewphoto; a bundle original opened successfully. Final61available/0reserved/3rights/2purchases verified in SQL.
- Both native microphone and Speech permission sheets shown and accepted. Actual start/stop recording reached transcription; this simulator recording failed transcription and returned usable text input without a charge. Successful hardware speech/transcript/playback remains a device follow-up, not a claimed pass. Failure removes temporary recording; verify temp inventory at cleanup. Permission foreground refresh had overwritten recording status, so final code preserves active voice status and disables Newchat during voice input; microphone accessibility label reflects finish/cancel.
- Native memory listing showed the stored interest; individual deletion changed to empty and switching off returned Off on Account. Server confirms0memories/memoryoff. Light and Dark immediately applied and Dark persisted in Account. Live Terms/Privacy showDec7v2AIcompanion content. Help/contact/guide reached correctly. Wallet shows8unchangedSKUtiers,61balance and all7actualgift/reserve/consumption rows; Appleprice/settlement not newly claimed.
- Final source freeze captured; full native suite running. Added native reviewed-transcript edit/send-once/session-clear regression. No project signing, backend, product IDs or original accounts changed by runtime fixes.

## Final native and lifecycle checks (supersedes in-progress status)

- Fullnative199executed/0failed, thensame199/0identity-bindingrepeat. All169sourcefilesstillhash-equal;49artifactfilesexact onQAandoriginalsimulators; loadedbusinessandtestUUIDverified. Noadditionalsourceeditsafterfreeze.
- Home showsnewpurpleheart/planetKikoicon. Logoutreturns18+prototypeart; existingQAloginsuccess restores61Diamonds/Sophie/Taylor/Dark/memoryOff/history/photos. FirstsecurefieldautomationsetValuewasrejected; ordinarysecuretypingofsameheldpasswordsucceeded. Thiswasinputautomation,notapasswordservicefix.
- Finalrecordingfixlive:correctListeningtextandFinishlabelpersist;Newchatdisabledwhileactive;stopreachesTranscribing;thissimulatorstillfailsSpeechandrestoresinputat61Diamonds. CancelattemptafterfailurehadstaleAXID;nofalsecancelsuccessclaimed.
- ConversationDeleteconfirmationandCancelinspected. NormalserviceRPCdeletedQAphoto-onlychat;nativeRefreshthenonlyretainedtheoriginalreplychat,0deletedentries/3rights/61balance. GallerystillhasbothSophieViewphotoactions.
- AccountDeleteentry,DELETEvalidation,confirmationandCancelobserved. NormalserviceRPCrequestacceptedQA;nativeCheckrequeststatusreturnedreceiptandroutedto18+withaccountDeletionNotice. FinalGUIRequestdeletionwasnotclicked. WorkerpurgedAuth/profile/companion/wallet/storage;3hguardnotshortenedorclaimedfinished.
- Original11profiles/Alex475/0reserved/8catalogentries/6catalogphotospreserved. DeletedindependentQAdevice;installedsame49fileartifactonoriginaliPhone17Pro,launchedPID66027andobserved18+underitsactualsystemLightappearance. NoApplepurchaseorphysicalSpeechsuccessclaimed.
