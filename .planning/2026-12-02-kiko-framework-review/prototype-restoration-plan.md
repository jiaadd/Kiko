# Kiko Prototype Restoration Implementation Plan

> For workers: use subagent-driven-development with disjoint file ownership and static review. User correction on 2026-12-03 supersedes previous generic visual decisions.

## Goal and authority
User explicitly says current app was not implemented from supplied prototypes. Correct all currently implemented native page visuals using actual PNGs in /Users/shangbao666/Desktop/图库-37/海外社交38/, retaining authorized English, short-video-for-live, no gifts/backpack/language switch, real Supabase data and no phone business cache. Existing generic layouts are not accepted as prototype implementation.

## Constraints
- UIKit Swift5 iOS16, no build/typecheck/run/simulator/test execution. Source parse and source reviews only; do not claim rendered similarity has been runtime verified.
- Read actual assigned PNGs with view_image before edits; do not work only from notes. Screenshot samples are design data, never real user/message/video data.
- Preserve service calls, lifecycle/generation/idempotency/privacy fixes. Original static illustration PNGs may be bundled for welcome art with UIImageView/layer contentsRect; no screenshot as an entire interactive screen or fake user content.
- Interface typography, controls, frame hierarchy, colors and spacing follow original 390pt design reference with safe-area/adaptive constraints. Native status bar provides real time; never draw fake9:41.
- Background top #A8E8FA, center white, bottom #FFDC98, continuous vertical gradient. Black bottom navigation Home / Ai / center gradient circle plus / News / Me. No Post text under plus. LabelsEnglish.
- Live/Video header becomes For you/Following short-video scopes with original avatar/pill/search geometry. Remove invented Explore the world headline and permanent search/filter block; keep added search/destination functionality behind search entry.
- Video grid: two columns ~17pt edges/16pt gutter, radius20, image~200pt at170pt width, centerplay, black~47pt footer white two-line caption; optional actual owner status only when relevant. No added author-card chrome on normal tiles.
- Me/profile: full-width cover header, overlapping circular avatar, name/ID/bio, gray relationship band; Me gray wallet card withgradient Recharge + mint Check in + approved Saved replacing deleted backpack; real own video grid. Do not replace with vertically stacked general form actions. Settings gear stays; languageglobe removed.
- News: large outlined serif Chat heading and clear/read icon, 3 notification categories as full list rows above actual conversations; no compact segmented buttons. Chat custom top avatar/name/Fans/Follow/video action, black rounded composer tray and round white mic/photo controls. No invented presence/remote connection.
- Settings/edit/fans/blacklist/notification/call layout follows respective PNG, including blue round back arrow, gradientpills, rows and spacings. Keep existing privacy guards.
- Calls UI only, both frames, permission/local preview controls; no fake connected timer.
- Preserve original prototype AI entry when restoring five tabs. Provider remains unconfigured: implement faithful AI shell with truthful request failure, no invented answers; actual AI later. Wallet/IAP service integration remains module4; do not claim purchases work.

## Task A root: shared theme, home/card grid, bottom nav, integration
- Read 首页-视频/首页/tab栏, actual current root/service files.
- Build shared prototype gradient/gradient button/outlined title/icon/back utilities, retain prior APIs.
- Home/avatar/pill/search, card grid, five-tab custom appearance/central plus, AI shell, Me/News callbacks.
- Keep module3 security fixes and finish backend scoped review/deployment after all code reviews, not before.

## Task B: publish/detail/comments
Own PublishVideoViewController.swift, VideoDetailViewController.swift, VideoCommentsViewController.swift, DestinationPickerViewController.swift only. Read 发布视频/马上发布/发布成功/视频(1)/评论 PNG. Retain precise prepare/upload/retry/cancel/price/pause/auth behavior. Recompose publish layout: top white Post pill, 250x300 media tile with Add to and preview/remove, outlined description box and count, destination row, 10 Diamonds explanation, gradientRelease. Detail: full-frame video, blue roundback, right icon counters, bottom avatar/author/timestamp/destination/caption/gradientChat, centerplay, accessible mute/save/report controls. Do not duplicate conflicting prototype heart samples as separateactions. Comments follow original panel. Report own changes/parse/limits.

## Task C: account welcome/login/recovery
Own Features/Account/*.swift and new PrototypeArt.xcassets imagesets only. Read 启动/引导1/引导2/引导3/一键登录/logo PNG; implement welcomeart and original black capsule Log in/outlinedWelcome, page dots/onboarding if existingflowappropriate, blueback. Email/password/confirm/reset are native functional additions styled consistently, not blankgeneric Formstack. Preserve exact login/register/recovery state/callback behavior. Can bundle supplied PNGs unchanged and display only illustration portion via contentsRect; no image editing or screenshots as entire screens. Report actual checks/limits. Root adds xcassets membership.

## Task D: social/profile/Me/settings
After original native security fix completes, own Social files except SocialRealtime/Call, CommunityMeViewController and SettingsViewController. Read 用户主页/我的/消息/聊天/关注/粉丝/黑名单/编辑资料/设置/系统通知/点赞通知. Rebuild shell/headers/cards/composer/Me as constraints above; preserve every service/pagination/idempotency/denial/foreground-read fix. Work with sharedrootPrototypeUI APIs, do not edit sharedTheme/Tab/router. Call UI may be separate aftersource review. Root/backend coordinates realcoverfield if needed; no fabricated biography/counts/photos.

## Finish
Fresh static syntax/project/resource checks; scoped reviews and one integrated whole-module review; exact source manifest. Document actual visual changes and absence of runtime/render validation. Continue module3 backend completion; user correction is steering, not cancellation of original work.


## Delivery status - 2026-12-03
Tasks A/B/C/D complete under source-only iOS verification. C constraints/backdrops and D route/header/cover/grid findings fixed and independently rereviewed; child tabbars corrected; broad final review plus comment-page finalfix rereview passed. Source/asset compositions follow inspected references; native decoration approximations documented; no runtime/render/pixel acceptance claimed. Module3backend deployed: docs/social-deployment.json and10negative probes pass. Preserve SDD artifacts for unborn Git.
