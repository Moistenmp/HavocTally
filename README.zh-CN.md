# Havoc Tally · 浩劫场次

在《战锤 40,000：暗潮》的 True Level 等级文字后显示账号累计完成的浩劫任务数。**· 87 ×** 表示成功完成过 87 场浩劫。当前任务等级与剩余部署次数由 True Level 显示。

[Nexus 下载](https://www.nexusmods.com/warhammer40kdarktide/mods/1608) · [English](README.md) · [技术说明](docs/sharing.md) · [版本记录](CHANGELOG.md)

## 安装

1. 安装 [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19)、[Darktide Mod Framework](https://www.nexusmods.com/warhammer40kdarktide/mods/8) 和 [True Level](https://www.nexusmods.com/warhammer40kdarktide/mods/156)。
2. 只把仓库中的 `havoc_tally` 文件夹放进游戏的 `mods` 目录。确认入口为 `mods/havoc_tally/havoc_tally.mod`。
3. 在 `mods/mod_load_order.txt` 的 `true_level` 之后另起一行写入 `havoc_tally`，重启游戏。

## 分享与显示

**“分享我的场数”默认开启。** 会通过游戏在线状态发布大于零的浩劫胜场和总胜场。关闭此选项只会停止 HT 的发送。兼容版 True Level 仍可独立共享胜场。隐藏本地显示不会停止发送。

HT 0.5.7 支持 True Level 提案 #133 的胜场字段。启用该界面的 True Level 胜场并收到有效数字后，HT 会保留小队总胜场并隐藏重复的浩劫数字。旧版 True Level 仍可使用。

**已知问题**　True Account Level 1.1（TAL）为可选模组。HT 已通过 TAL 胜场数据的离线解析测试，但实机测试中未显示 TAL 玩家的数字，原因待确认。

- 浩劫胜场默认显示，可与游戏内浩劫苦修进度对照。对方需要使用兼容客户端并开启分享。没有数字也可能是数据尚未到达或胜场为零。
- 总胜场默认隐藏，统计所有难度的成功任务。仅本人和小队成员的数字会在本地显示，这个限制不适用于发送范围。
- 局内、社交、队伍列表和角色界面可以分别设置。启用 State Your Name 时，“同类mod避让”可能隐藏组队查找等界面的数字。
- “显示场次”总开关存在已知问题。可单独关闭数字或对应界面。

## 源码

[模组目录](havoc_tally/)包含五个运行文件。开发过程中使用了 AI 辅助，作者在游戏中验证过旧版 Havoc Tally 玩家间的场次互见。[四人交叉测试](docs/sharing.md#live-tests)中，本机搭配 TL 1.13.0 或 1.14.0 候选版均能看到新版 TL 玩家共享的胜场。反向共享和双显示去重仍待实机确认。

## 实验性功能（默认关闭）

在加载列表中停用独立的 havoc_tally_research。进入 DMF → Havoc Tally → 实验性功能（只读诊断）。开启后观察游戏已有的浩劫摘要字段和结算，不改变数据共享或 TAL 显示。关闭会清空本次诊断状态并忽略未返回的请求。

- 在大厅输入 /htr 查看本人原生统计，/htrmission 查询当前角色任务统计。
- /htrhistory 查询本周订单，/htrhistory 2026W49 查询指定周。先查本周建立基线再打协助局。订单数不等于胜场。
- /htrsummary 查看摘要采样状态。字段名与类型仅供诊断，不能据此确认其他玩家的胜场。
- /htrsummary self 在大厅查询一次本人原生摘要。equal 统计与本人苦修数值相同的整数字段，agree 和 disagree 只比较明确的 havoc_missions。未知字段名遮蔽后仍扫描。不会主动查询他人。
- /htprobe on 开启实验功能，/htprobe off 关闭，/htprobe status 检查状态。关闭时诊断命令只提示开启方法。
- /htrprofiles 查看社交与同场原始档案的采样情况。只观察已同步的数据。noHT 表示未见有效 HT 胜场，无法判断对方是否安装 HT。

## 许可证

[MIT](LICENSE) © 2026 Moisten。许可范围仅限 Havoc Tally。True Level 和其他依赖由各自的作者独立发布。
