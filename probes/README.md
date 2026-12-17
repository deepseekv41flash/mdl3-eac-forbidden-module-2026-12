# 自研明文只读 boot Lua 探针（公开版）

本目录公开三套**自写、纯文本、只读**的 boot Lua 探针与其离线构建器，用于复现公开报告中的对照实验：

- `api-probe/`：普通的只读 API 探针，不加载任何原生 DLL、不执行任何 MDL3 代码；
- `C-load-native/`：在极简探针里只做一次对官方 `mdl_native_bridge.dll` 的显式加载/导出解析，不调用返回指针，不运行 MDL3 其余逻辑；
- `D-alias-name/`：与 C 相同，但目标是官方 DLL 同目录下逐字节相同的中性文件名副本。

它们都是普通 Lua 5.1 源码，经游戏原本就会读取的 boot 槽位执行；**不包含内存读写实现、原生注入代码、密钥、反作弊规避功能或任何利用代码**。C/D 唯一新增的动作是请求系统加载官方签名的原生桥，用于观察 EAC 的反应；它们不是绕过工具。

> ⚠️ **仅用于自己拥有、可回滚的离线测试环境。** 探针会覆盖游戏的数据补丁；C/D 在受测版本上会触发 `Easy Anti-Cheat / 禁止的模块 (MDL3)` 并导致游戏退出。请先备份、不要用于线上对局，测试后完整恢复。对游戏的使用仍受其许可与规则约束。

## 目录结构

```text
probes/
  api-probe/
    source/api_probe.lua
    source/build_api_probe.py
    artifact/9ba626afa44a3aa3.patch_0
    artifact/9ba626afa44a3aa3.patch_0.gpu_resources
    artifact/9ba626afa44a3aa3.patch_0.stream
  C-load-native/        # 同上四项：一份 Lua、一份 builder、三件 artifact
  D-alias-name/         # 同上四项：一份 Lua、一份 builder、三件 artifact
```

`artifact/` 是可直接放入游戏 `data` 目录的离线构建产物，三件必须成套使用。三个实验互斥，**一次只放一套**。

## 三套探针分别做什么

### `api-probe`：被放行的普通只读探针（对照）

- 运行7（公开报告 §3.2）：清理掉 MDL3 的覆盖与原生 DLL 后，只放这份探针，游戏正常运行，无 EAC“禁止的模块”通知。
- 只枚举 Lua 环境/只读能力，并读取若干只读 getter；所有调用由 `pcall` 保护。无原生加载、无内存写入、无游戏状态修改。
- 日志：`%LOCALAPPDATA%\HD2ApiProbe.log`（启动时在 `update` 回调中写入）。

### `C-load-native`：只加载官方原生桥（决定性阳性）

- 运行 C（公开报告 §3.5）：保持官方签名的 `mdl_native_bridge.dll` 在 `%ProgramData%\MDL3\` 原位，移除 MDL3 官方覆盖，只放这份探针。
- 探针只做三件事：追加写自己的日志；只读检查目标 DLL 大小；调用一次
  `pcall(package.loadlib, "C:\\ProgramData\\MDL3\\mdl_native_bridge.dll", "luaopen_mdlbridge_start")`。
- 返回的函数指针只保留在局部变量并打印其类型，**从未调用**；没有加载 MDL3 的脚本/资源/配置，没有调用任何 bridge 导出功能。
- 日志：`%LOCALAPPDATA%\HD2BridgeLoadProbe.log`。受测版本上日志写到 `LOAD_BEGIN` 后约 0.41 秒，Windows 通知平台记录同一条 EAC“禁止的模块 (MDL3)”新通知，游戏进程随即终止，应用崩溃日志与挂起对话框均未出现。

### `D-alias-name`：同目录同字节换名对照

- 运行 D（公开报告 §3.6）：先把官方 `mdl_native_bridge.dll` **原样复制**为同目录下的 `helper_x7q9.dll`（原件不要移动或修改；二者 SHA-256 应完全相同），再只安装本目录 artifact。
- 本探针与 C 的唯一逻辑差别是 `TARGET` 常量变成别名路径；仍显式传入原导出名 `luaopen_mdlbridge_start`。标准 Lua 5.1 `package.loadlib(path, symbol)` 用显式路径和显式符号名，不会按文件名推断入口。
- 受测版本上同样在进入调用约 0.41 秒后触发新 EAC 通知并终止。说明原始文件名不是判定的必要条件，单纯改名不能避开。
- 注意：这不是 `require("helper_x7q9")` 的用法；`require` 会寻找 `luaopen_helper_x7q9`，而该 DLL 并不导出这个名字。本探针不测试也不提供绕过方案。测试后删除别名副本即可，原件保持不变。

## 校验值

源文件与产物均为实际受测版本（Lua 源码逐字节一致；公开 builder 仅把本机 SDK 回退路径改为要求 `HD2SDK` 环境变量，详见下节）。

| 文件 | 字节 | SHA-256 |
|---|---:|---|
| `api-probe/source/api_probe.lua` | 9902 | `d82a9f719fa811efcaf463c0452560302204c623a87497adaa2f6dda204c1a91` |
| `api-probe/artifact/9ba626afa44a3aa3.patch_0` | 10112 | `d439a2be0456897fe6b93c50452e89ae5b1b872621122e2962e4bb1bb6b24c8c` |
| `C-load-native/source/bridge_load_probe.lua` | 4263 | `d5425f2716737e2defbe82ac2c886f36fd5e145f36fde1a8c7a110c147ee52f4` |
| `C-load-native/artifact/9ba626afa44a3aa3.patch_0` | 4464 | `5d155013cdf591bf06f8e0da187d7da47a5738e69ad233229fbec2408002e45e` |
| `D-alias-name/source/bridge_load_probe.lua` | 4265 | `0dd4447f0e42b05ba9ec28c2d42d1714f91547cd70600d22faa49ee4bd7bbf51` |
| `D-alias-name/artifact/9ba626afa44a3aa3.patch_0` | 4480 | `2de8b41ecbdb8c1bd3456e416c1119068c667d7f6ff970029d3e051f9f30ef66` |

每套 artifact 中的 `.gpu_resources`、`.stream` 都是 0 字节（SHA-256 `e3b0c442…b855`）。
公开版 builder（仅移除硬编码本机 SDK 回退路径，改为必须设置 `HD2SDK`）的 SHA-256：

| builder | 字节 | SHA-256 |
|---|---:|---|
| `api-probe/source/build_api_probe.py` | 5123 | `aeb928ea8aeae11de3eb965aabac5260bebab92af19cd3b2e516aa0994db8f53` |
| `C-load-native/source/build_bridge_load_probe.py` | 5256 | `7be1e5a0f3232142d595f46ccfb4c86f64cdb8ae59768d8f01c2ca2dfb18d63c` |
| `D-alias-name/source/build_bridge_load_probe.py` | 5260 | `bda6fbdf1e33f0e3ecdf45b3e49608bb73be86bd5d88fe84e999c78f82550135` |

## 离线重建

需要 Python 3，以及可导入 `srkit` 的 HD2SDK-CommunityEdition 源码树（通过环境变量 `HD2SDK` 指向其根目录）。构建器只在本地生成数据文件，不安装、不启动游戏、不访问网络。

```powershell
$env:HD2SDK = "C:\path\to\HD2SDK-CommunityEdition"
python probes\api-probe\source\build_api_probe.py        --index 0 --out build\api-probe
python probes\C-load-native\source\build_bridge_load_probe.py --index 0 --out build\C-load-native
python probes\D-alias-name\source\build_bridge_load_probe.py  --index 0 --out build\D-alias-name
```

每个 builder 会：

1. 对源码做只读标识符/语法/boot 契约检查；
2. 以固定资源 ID `0xF476DF93691895FA`（boot）生成离线补丁容器；
3. 重新打开产物，验证其中只有一个 Lua 条目且 payload 与源码逐字节相同。

我们已用上述公开 builder 实际重建三套产物，结果与 `artifact/` **逐字节一致**。若需自行确认，可与上表 SHA-256 对照。未设置 `HD2SDK` 时 builder 会直接报错退出，不会使用任何硬编码本机路径。

## 复现实验的高层步骤

1. **备份并隔离**：正常退出游戏；备份游戏 `data` 目录里原有的 `9ba626afa44a3aa3.patch_0`、`.gpu_resources`、`.stream`（若存在）。还原实验时只放回自己备份的原始文件，不要混用不同探针。
2. **准备组件**：
   - `api-probe`：按公开报告 §3.2，移除/隔离 MDL3 的官方覆盖与原生 DLL，只放 `api-probe/artifact` 三件。
   - `C-load-native`：官方 MDL3 的原生 DLL 留在 `%ProgramData%\MDL3\mdl_native_bridge.dll`；移除官方 MDL3 的两份游戏覆盖，只放 `C-load-native/artifact` 三件。
   - `D-alias-name`：在 C 的基础上，另将官方原生 DLL 原样复制为 `%ProgramData%\MDL3\helper_x7q9.dll`，游戏 `data` 放 `D-alias-name/artifact` 三件，原件保持不动。
3. **正常启动一次并观察**：建议在备份/隔离好的测试环境中从 Steam 正常启动；同时观察 `%LOCALAPPDATA%\HD2ApiProbe.log` 或 `%LOCALAPPDATA%\HD2BridgeLoadProbe.log` 是否出现，以及是否出现 EAC 通知/进程退出。仅做离线研究，不要进行线上对局。
4. **恢复**：退出游戏后只删除自己放入的探针三件（以及 D 的别名副本），再放回步骤 1 备份的原始文件。恢复后核对哈希；不要改动或替换 EAC 的证书、服务或安全设置。

更完整的测试结果、证据摘录、适用版本与未决边界见仓库根目录的 [PUBLIC_REPORT.md](../PUBLIC_REPORT.md)。
