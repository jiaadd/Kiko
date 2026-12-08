# Kiko 免费 AI 接入验收 — 2026-12-04

## 已完成

- 公司账号 Thingtill Org / Kiko / `dmbxaalmrqnypjprlwbx`，新加坡；`SILICONFLOW_API_KEY` 已保存在服务端加密 Secrets，保存行与摘要匹配。
- 硅基流动国内站固定 `Qwen/Qwen3-8B`；当前[官方价表](https://www.siliconflow.cn/pricing)输入、输出均为0，不使用国际站、Pro或付费备用模型。该价格不是永久免费承诺。
- 先应用迁移 `20261204024234`，再部署 assistant v3；三个云端JS文件与本地逐字节一致。RPC仍仅postgres/service_role可执行。
- 新授权 `siliconflow-v1` 必须同时声明 `recipient:SiliconFlow`；旧OpenAI授权不转移。英文提示和协议1.1说明中国处理及最近六组上下文，可撤销；旧聊天可读。

## 实际验证

24项Deno测试通过、18项隔离PGlite回归通过；6个Swift文件语法解析及工程68个App/14个测试源文件成员检查通过。独立复核无剩余实质发现。

真实托管HTTP链路使用一个明确的临时验证账号：新邮箱登录转注册、签到10钻、生成英文清单并保存、余额5钻/预留0；重复同一请求只返回原回答，无二次扣费。数据库只记录一次5钻reserve和一次5钻commit。状态/历史一致；撤销后历史仍可读，新问题403且余额不变。缺少或错误接收方的授权均400，无授权写入。

随后由账号自己的DELETE接口申请删除，已观察Auth、profile、wallet、AI consent/conversation/request均为0行，任务purged；三小时迟到文件保护期内不称finished。

## 验证范围

本轮没有重新构建、运行iOS或执行新增XCTest；旧132项原生测试属于2026-12-03快照。PGlite使用最小会话/钱包投影夹具，不覆盖实时Auth、并发、退款债务触发器或cron。托管问答覆盖真实登录/服务端扣费，不替代原生页面验收。

模型实测行程样例存在地理错误，保留AI准确性提示和官方信息核对建议；不据HTTP200或扣费正确声称旅行事实可靠、实时检索或预订能力。API当前免费，App已确认的每次有效保存回复5钻产品规则保持。

## 证据

- [部署、源码哈希与权限回读](deployment.json)
- [真实托管请求与账号清理](hosted-flow.json)
- [测试与静态检查](verification.json)
- [密钥保存结果](secret-configuration.json)
- [上游协议实测及局限](provider-probe.json)

所有记录均不含密钥、密码或会话令牌。原始 `docs/assistant-deployment.json` 等是历史证据，未覆盖改写。

## 既有项目提示

部署后检查与部署前相同，尚有两项既有提示：[密码泄露保护未开启](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection)、[social_event_session的authenticated执行权限](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable)。后者用于现有Realtime会话校验，不在此供应商切换中改动。未宣称全项目无提示。
