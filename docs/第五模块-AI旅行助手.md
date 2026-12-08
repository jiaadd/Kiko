# 第五模块：AI 旅行助手

> 2026-12-04更新：AI供应商依用户免费要求改为硅基流动国内站，授权版本siliconflow-v1，英文协议1.1；下文早期OpenAI方案由[当前配置](/Users/shangbao666/Desktop/Project/Kiko/docs/ai-provider-setup.md)取代。历史检查证据仍只适用于原快照。
项目：`/Users/shangbao666/Desktop/Project/Kiko`  
日期：2026-12-03  
状态：源码开发、独立审查修正及Supabase后端部署完成；用户确认先接OpenAI，密钥后配。尚未验收真实模型回复、正向钻石结算或原生运行效果，不代表整个App已完成。

## 已接通的源码链路

- 保留原型青色顶部、机器人、示例问题、黑色用户/灰色助手气泡、黑色输入栏和五栏导航；原图资源字节不变，所有交互使用英文UIKit控件。
- 新建对话、本人私有历史、实时读取、分页、回复后Latest入口、旧消息位置保持、余额和Recharge入口。示例只填入输入框，历史与状态读取免费。
- 本机只保留当前页面内存状态，不持久缓存聊天/钱包业务数据。后台或页面退出停止显示等待，重新进入以服务端状态恢复；退出账号清理内存并拦截旧结果。
- 中断请求保留原UUID及问题，不自动新建收费请求；本机不确定请求与其他设备的进行中请求分别保留和核对。创建对话响应丢失后用原编号恢复，确认后下次New chat才生成新编号。
- 服务端固定OpenAI Responses接口，默认可配置模型gpt-6.1-terra；密钥仅在Supabase Secret。首次分享明确取得授权，可关闭未来分享；不会声称撤回已经发送的数据。没有假回复或假用户数据。
- 服务端受理时预留5钻，完整有效回复保存成功才原子消费；失败、空/拒答/不完整、过期未保存释放。请求编号幂等、每人一个进行中请求、完成令牌与原会话/授权复核防止重复结算。释放继续服从原钱包欠款抵扣规则。

## 实际部署及回读

- 公司账号、Thingtill Org、Kiko新加坡：`dmbxaalmrqnypjprlwbx`。
- 迁移`20261203052933_ai_assistant.sql`：由审查的CLI版本20261203043111逐字节改名，SHA256 `3ef7f21edc70e27adf6f1b13b76a6d34f99cd80630433a08b33d8f4566a14600`。前4个迁移未变。
- `assistant` v1 ACTIVE，ID `7a418196-cf7c-4a1c-9724-7805abdf230e`，包SHA256 `02095c29e52a35cc2e00f835093b9169a3416093a28998133a316a5f42d2d90a`；回读3份Edge源码及6个SQL函数体与审查内容完全一致。既有5个Edge函数版本/身份不变。
- 27张业务表全部启用RLS；3张AI私有表无客户端授权/策略，2个公开RPC仅service_role可执行，清理主函数仅数据库所有者调用。
- `pg_cron`1.6.4、唯一任务`kiko-assistant-expiry`，postgres所有、每分钟运行、固定SQL、每轮至多100个过期用户。已有一次空数据运行成功；未执行有资金的过期清理验收。
- 14项匿名边界检查全部达到预期：方法、API key、会话和RPC访问拒绝。携带非法字段的匿名请求先返回401，**不证明已登录字段校验运行通过**；该校验仅有审查及未执行回归源码。检查后账号、对话、消息、钱包、钻石流水、订单和交易仍为0。

## 审查与静态检查

后端任务审查通过；原生任务经一轮修正关闭两项请求/创建恢复问题。整个模块最终审查提出检查脚本鉴权预期、缺密钥断言、滚动锚点共3项，单轮修正及一次限定复核全部关闭。审查记录和不可变文件快照保留在`.superpowers/sdd/ai-assistant-plan/`，当前Git尚无提交。

实际检查：61份Swift5语法解析、工程引用51 app/10 test、Ruby脚本语法、5份JS语法、资源JSON11/配置JSON2、plist及manifest3、scheme1、pbxproj均通过；最终修正的3份Swift/2份JS再次语法解析通过。迁移SQL AST21条、含DO的5份PLpgSQL AST、回读SQL AST1条通过。没有类型检查、构建或执行测试体。新增PrivacyInfo仅声明现有本地计时API的SystemBootTime/35F9.1及trackingfalse，不构成完整隐私清单或审核承诺。

Supabase检查覆盖security/performance/health均complete。既有own-session helper的security-definer执行warning1继续记录；25张无策略RLS表是封闭服务端访问设计，未索引外键7项为既有性能待办（含commerce交易order_id），unused-index26和Auth连接数info仍保留。没有将这些信息当成已修复或整体线上验收。详情及官方处理链接在部署JSON中。

官方说明：[函数执行权限](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable)、[封闭RLS表](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy)、[外键索引](https://supabase.com/docs/guides/database/database-linter?lint=0001_unindexed_foreign_keys)、[未使用索引](https://supabase.com/docs/guides/database/database-linter?lint=0005_unused_index)、[Auth连接配置](https://supabase.com/docs/guides/deployment/going-into-prod)。保持服务端封闭表设计，不为消除提示开放客户端权限。

## 后续配置与验收

- 后续在Supabase Secrets配置`OPENAI_API_KEY`，必要时配置兼容Responses/effort none的`OPENAI_MODEL`，不要放在聊天、客户端或源码中。本轮没有发起模型健康检查或真实请求；仅存在密钥也不代表模型可用性已验证。
- 后续另行验收真实模型访问/输出、已登录接口、重复请求与资金/欠款/过期并发、注销中断，以及设备布局、键盘、VoiceOver、编译运行。当前缺少配置时按源码设计拒绝新付费请求，不伪造AI回复。
- 下一模块按已批准范围继续Help & Support / My Reports，再处理账号删除与APNs；真实客服、协议URL、Apple配置与邮件仍是外部待配项。

证据：[部署与权限](/Users/shangbao666/Desktop/Project/Kiko/docs/assistant-deployment.json)、[匿名检查](/Users/shangbao666/Desktop/Project/Kiko/docs/assistant-boundary-probes.json)、[静态记录](/Users/shangbao666/Desktop/Project/Kiko/docs/assistant-static-checks.json)、[138项源码清单](/Users/shangbao666/Desktop/Project/Kiko/docs/assistant-source-manifest.json)、[本轮实施裁定](/Users/shangbao666/Desktop/Project/Kiko/docs/本轮实施裁定-钱包与AI.md)、[API](/Users/shangbao666/Desktop/Project/Kiko/docs/assistant-api.md)、[密钥配置](/Users/shangbao666/Desktop/Project/Kiko/docs/ai-provider-setup.md)、[设计](/Users/shangbao666/Desktop/Project/Kiko/.planning/2026-12-02-kiko-framework-review/ai-assistant-design.md)。
