# Havoc Tally · 浩劫场次

在《战锤 40,000：暗潮》的 True Level 等级文字后显示账号累计完成的浩劫任务数。**· 87 ×** 表示成功完成过 87 场浩劫。当前任务等级与剩余部署次数由 True Level 显示。

[Nexus 下载](https://www.nexusmods.com/warhammer40kdarktide/mods/1608) · [English](README.md) · [技术说明](docs/sharing.md) · [版本记录](CHANGELOG.md)

## 安装

1. 安装 [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19)、[Darktide Mod Framework](https://www.nexusmods.com/warhammer40kdarktide/mods/8) 和 [True Level](https://www.nexusmods.com/warhammer40kdarktide/mods/156)。
2. 只把仓库中的 `havoc_tally` 文件夹放进游戏的 `mods` 目录。确认入口为 `mods/havoc_tally/havoc_tally.mod`。
3. 在 `mods/mod_load_order.txt` 的 `true_level` 之后另起一行写入 `havoc_tally`，重启游戏。

## 分享与显示

**“分享我的场数”默认开启。** v0.5.0 会通过游戏在线状态发布大于零的浩劫胜场和总胜场。关闭此选项可停止分享两项数据。隐藏本地显示不会停止发送。

- 浩劫胜场默认显示，可与游戏内浩劫苦修进度对照。对方需要使用兼容客户端并开启分享。没有数字也可能是数据尚未到达或胜场为零。
- 总胜场默认隐藏，统计所有难度的成功任务。仅本人和小队成员的数字会在本地显示，这个限制不适用于发送范围。
- 局内、社交、队伍列表和角色界面可以分别设置。启用 State Your Name 时，“同类mod避让”可能隐藏组队查找等界面的数字。
- v0.5.0 的“显示场次”总开关存在已知问题。可单独关闭数字或对应界面。

## 源码

[模组目录](havoc_tally/)保留 v0.5.0 发布包中的五个运行文件。开发过程中使用了 AI 辅助，作者在游戏中验证过玩家间的场次互见。

## 许可证

[MIT](LICENSE) © 2026 Moisten。许可范围仅限 Havoc Tally。True Level 和其他依赖由各自的作者独立发布。
