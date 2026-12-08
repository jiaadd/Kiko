# 独立真实后端验收 — 2026-12-04

项目：dmbxaalmrqnypjprlwbx；公司 connector。仅操作本次新建的 A/B 两个 QA 身份及至多一个授权视频。未构建、运行 App 或操作模拟器。

## 结果

- 40/40 项业务检查通过，未发现产品失败。另保留 2 次验收时序失败探测，详见下节。
- 资料更新、双向关注/粉丝、双向文字与图片、消息重复 UUID 幂等及改内容409：通过。
- 拉黑阻断双方资料/发送、本人黑名单、解封恢复访问且不恢复关注：通过。
- 举报本人进度/跨账号404、staff状态处理后本人resolved/reviewed且无私有备注：通过。
- 首次签到10、重复签到余额仍10：通过。
- SiliconFlow当前同意、新接收方必填、真实回复completed（287字符）、余额10→5且reserved0：通过。重复发送/历史免费，撤回后新发送403，历史仍可读。
- 本地既有Alps授权MP4和JPEG按原SHA核对后真实上传；prepare重试识别两文件，不扣费；重复submit只reserve10一次。staff approve结算后published、reserved0；本人编辑/他人403、本人删除/他人404且无退款：通过。B账本恰好checkin/reserve/commit各1笔。
- A正常DELETE由自然分钟worker清除。B只保留自己的3条消息，peer=null/read_only=true；图片新签名URL200且字节SHA一致；不能再向已删除对方发消息，自己的举报仍保留。
- B随后正常DELETE并由自然分钟worker清除。最后精确查询两账号Auth/会话/资料/钱包/签到/账本/视频/消息/关系/AI/上传记录/本人举报/目标引用/Storage全部0；两个任务均purged。

## 保留的实际探测差异

1. 使用先前超过60秒TTL的聊天图片签名URL得到400。原失败断言保留；刷新URL后200、26707字节与源JPEG一致。
2. 原计划检查删除pending登录410时，分钟worker已先purge B；实际200/next_step=register且无session，Auth与session均0。原失败断言保留；未将pending410算通过。

## 边界

只覆盖一个approve路径；reject/expiry释放与并发竞态未在本轮重测。StoreKit实际交易、APNs送达、SMTP/客服邮箱收信未测。任务purged不代表三小时迟到上传保护期结束，不声称finished或未来迟到对象永久不存在。

特权仅使用一次support_review_report状态处理和一次community_moderate approve；其余变更均走真实产品API及正常删除worker。没有直接改业务表状态，未触碰原有root/peer/官方内容账号。

完整脱敏逐项证据：backend-review.json。密码、token、注册票据、签名上传/读取URL未写入文件。
