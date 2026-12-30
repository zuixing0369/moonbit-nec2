# `moonbit-nec2` 项目申报书

## 基本信息
- 项目名称：`moonbit-nec2`（模块名 `zuixing0369/nec2`，版本 `0.3.2`）— 纯 MoonBit 1.0 NEC-2 三维细线矩量法（MoM）天线电磁求解与射频网络库
- 参赛者：醉星（GitHub / `mooncakes.io`：`zuixing0369`）
- 联系方式：`2306197523@qq.com`
- GitHub 仓库链接：https://github.com/zuixing0369/moonbit-nec2（已含 22+ 次按阶段拆分的有效提交，GitHub Actions CI 全绿：Run `52773545823`）
- Mooncakes 包页面：https://mooncakes.io/docs/zuixing0369/nec2（最新版本 `zuixing0369/nec2@0.3.2` 已实发上线 `HTTP 200`，支持 `moon add zuixing0369/nec2@0.3.2`）
- 项目方向：MoonBit 科学计算基础库 / 射频与电磁仿真基础设施
- 是否为移植项目：否（基于公开 NEC-2 规范 LLNL UCID-18834 与电磁场积分方程的纯 MoonBit 洁净室原创实现）

## 项目简介
`moonbit-nec2` 面向需要在浏览器（Wasm-GC / JS）、命令行批处理（Node.js / Native）和上游科学计算应用中嵌入天线仿真能力的 MoonBit 开发者、射频工程师与高校教学团队，提供不依赖 Fortran `NEC-2` / `nec2c`（GPL）或任何 C FFI 的纯 MoonBit 1.0 细线电磁求解核心库（仅依赖 `moonbitlang/core`）。库内统一封装了严格失败闭环的 `.nec` 文本与 UTF-8/UTF-16 字节编解码、三维线网展开、Galerkin 混合位积分方程（MPIE）矩量法求解、`NT`/`TL` 二端口网络与传输线耦合、三维近场（`NE`/`NH`）、平面波散射与 RCS（`EX 1`）、通用 $N$ 端口 $[Y]$/$[Z]$/$[S]$ 矩阵提取、Touchstone `.s1p`/`.s2p`/`.sNp` 导出、坡印廷功率守恒审计与离线 SVG/HTML5 可视化，可在 `js`、`wasm-gc`、`native` 三后端一致运行。

## 通用性说明与生态查重
- **可复用核心原语**：除天线建模外，本库提供溢出安全复数算术、修正贝塞尔函数趋肤表面阻抗（`wire_surface_impedance_per_m`）、列主元复数稠密 LU 求解器（`solve_complex_linear`）、通用 $N$ 端口散射参数变换与互耦补偿波束电压合成（`solve_multi_port_network`、`synthesize_array_voltages`）及离线极坐标/史密斯圆图/VSWR SVG 渲染原语，可供射频 CAD、浏览器 Wasm-GC 教学工具、阵列设计与 CI 自动化回归门禁直接复用。
- **生态查重与相邻包衔接（2026-12-28）**：于 2026-12-28 对 `mooncakes.io` 全量索引（4,936 包）与 GitHub `language:MoonBit` 按 `nec, nec2, antenna, dipole, method-of-moments, smith-chart, vswr` 等概念检索，未发现同类 NEC-2 / 线天线矩量法库。与生态中最相邻的 2 个包分工互补：
  - `ApolloWater/moonfdtd@0.4.0` 为二维笛卡尔网格 Yee 时域有限差分（2D FDTD）求解器，本库覆盖三维任意线结构频域矩量法与天线网络参数；
  - `guolei-dev/touchstone@0.2.1` 面向已有 Touchstone S 参数文件的网络级解析，本库从三维线天线几何求解出物理端口矩阵并通过 `export_touchstone_s1p` / `s2p` / `snp` 导出标准 `# MHZ S RI R 50` 文件，天然作为其上游仿真数据源实现天线与匹配网络级联分析。

## 预期使用场景
1. **浏览器 Wasm-GC 零后端天线 CAD 与电磁教学实验**：学生或射频工程师在浏览器中载入 UTF-8 或 Windows UTF-16 `.nec` 文件（如 `examples/dipole_halfwave.nec`、`examples/monopole_pec.nec`、`examples/ground_plane_4radial.nec`），调用 `parse_nec_bytes`、`solve_nec_at_freq` 与 `render_polar_pattern_svg` / `render_smith_chart_svg`，无需后端 Fortran 服务即可毫秒级验证半波偶极子（$72.94 + j4.32\ \Omega$、$2.14\text{ dBi}$）、PEC 镜像单极子（$36.58 + j2.79\ \Omega$、$+3.01\text{ dB}$）及 `GR 1 4` 四地网天线（`VSWR = 1.48:1`）。
2. **多单元相控阵、LPDA 馈电网络与雷达散射截面 CI 自动化门禁**：团队在代码仓中通过 15 子命令 CLI（`tools/nec2.cjs`）运行 `audit`、`multi-port`、`snp`、`near-field`、`rcs` 与 `diff`，自动校验 3 单元交叉 `TL` 对数周期阵列（`examples/lpda_3el_tl.nec`，$D=5.83\text{ dBi}$、$\text{F/B}=15.08\text{ dB}$、轴向近场 `NE`）、2/3 端口阵列互耦与 `.s2p`/`.s3p` 导出（互易误差 `< 4e-15`，下游对接 `guolei-dev/touchstone`）以及 `EX 1` 偶极子单站 RCS（`~0.85 lambda^2`、光学定理误差 `8.08e-06`），不达标即以退出码 `3` 阻断合入。
3. **跨编码 / 公英制单位回归复核与离线规格书归档**：利用 `GS` 缩放（`examples/dipole_scaled_cm.nec`、`.inches` 相对误差 `< 4e-14`）、`LD 0..5` 有耗加载（`examples/dipole_loaded_copper.nec` 效率 `74.34%`）与 `render_report_html`，在 CI 中自动核验无漂移并输出带 FIPS 180-4 SHA-256 摘要、8 项守恒审计证书与全套 SVG 的离线 HTML5 天线数据手册。

## 核心功能范围
- **强类型 AST 与失败闭环编解码（`types.mbt`、`parser.mbt`、`writer.mbt`）**：提供 `parse_nec`、`parse_nec_bytes`、`serialize_nec`，覆盖 `CM`/`CE`、`GW`+`GC`（渐变段长/线径）、`GA`、`GH`、`GM`、`GR`、`GX`、`GS`、`GE -1/0/1`、`EX 0`（电压源）与 `EX 1`（线极化平面波）、全部 7 类 `LD -1..5`、`NT`、`TL`（含交叉负 `Z0`）、`NE`/`NH`（直角与 NEC-2 球坐标）、`GN -1/1`、`FR 0/1`、无损 `RP 0`、`XQ 0`、`EN`；支持 UTF-8/UTF-16 LE/BE BOM 与 Fortran `D` 指数，非测试代码零 `panic`/`unwrap`/通配忽略。
- **三维线网展开与细线矩量法核（`geometry.mbt`、`complex.mbt`、`mom.mbt`）**：`build_wire_mesh` 展开三维线网并校核 $0 < a < \Delta l$ 与 PEC 地上约束；`solve_nec_at_freq` / `simulate_nec` 采用解耦 `GL-8`/`GL-16` 静态解析奇异核 + 对称 `GL4×4` 动态核与真实双向 $Z_{mn}$/$Z_{nm}$ 互易评估，支持多线 $K$ 路 KCL 节点、PEC 镜像、贝塞尔趋肤阻抗及 `(N+R)x(N+R)` `NT`/`TL` 耦合求解。
- **远场、三维近场与平面波 RCS（`pattern.mbt`、`mom.mbt`）**：提供 24×36 高斯-勒让德球面 $P_{\text{rad}}$、主平面采样 `sample_principal_plane_cut`、三维近场 `compute_near_field`（精确满足 PEC 界面 $E_x=E_y=H_z=0$ 及近场闭合球面通量 $= P_{\text{rad}}$）与平面波散射 `solve_plane_wave_rcs`（自动校验广义光学定理 $\sigma_{\text{ext}}=\sigma_{\text{scat}}+\sigma_{\text{abs}}$）。
- **通用 $N$ 端口网络与 Touchstone 桥接**：提供 `solve_two_port_network`、`solve_multi_port_network`、`synthesize_array_voltages` 及 `export_touchstone_s1p` / `s2p` / `snp`。
- **防幻觉审计、回归比较与离线可视化（`audit.mbt`、`viz.mbt`、`sha256.mbt`）**：`audit_nec` / `audit_simulation` 独立重算馈点功率、段损耗与网络损耗总和并检验 8 项物理/数值门禁；`diff_nec` 执行设计回归；`render_*_svg` 与 `render_report_html` 生成离线图表与数据手册。
- **可复现验证与三后端基准**：强制 `moonc >= 1.0.0-rc3`，在 `js` / `wasm-gc` / `native` 三后端全部通过 `--deny-warn`、**79 项 debug 与 `--release` 测试**（含 `README.mbt.md` 8 项 `mbt check`）、**50 项** `tools/nec2.cjs` CLI 契约、10 变异体打包门禁（含 `.moonignore` 隔离 `verification/` 校验）及独立消费端（`examples/public_consumer`）；10 份原创算例经独立 Python/SciPy + Carter/Balanis 电磁对照（`verification/verify_oracle.py`），最大阻抗相对误差 **`3.12e-14`**，近场误差 **`5.40e-15`**，RCS 误差 **`2.91e-15`**（详细数据与耗时见 `VALIDATION.md` 与 `SOURCES.md`）。
- **规范外非目标边界**：有耗半空间索末菲地（`GN 0`/`GN 2`）、有限径向地网（`GN 1 <NRADL!=0>`）、三维面片（`SP`/`SM`）、椭圆极化平面波（`EX 2..5`）与交互式桌面 OpenGL CAD 不在细线 PEC 核心范围，解析器均显式报错拒绝而非静默忽略。

## 原创与参考说明
- 参考规范：劳伦斯利弗莫尔国家实验室公开技术报告 NEC-2（LLNL UCID-18834, 1981，公有领域）、Harrington / Balanis / Carter 细线积分方程文献、Touchstone 1.0 格式规范与 NIST FIPS PUB 180-4 SHA-256；离线对照脚本 `verification/verify_oracle.py` 仅在测试与 CI 中调用 Python/NumPy/SciPy，并通过 `.moonignore` 与打包门禁严格排除于分发包外。
- 本项目许可证：Apache-2.0（`LICENSE` 通过官方 OSI 脚本逐字节安装，SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`，附 `NOTICE` 与 `SOURCES.md` 三级溯源）。
- 架构取舍与 MoonBit 化设计：未搬运任何 Fortran NEC-2 或 GPL `nec2c` 代码，改以 MoonBit 代数数据类型、不可变 AST 与显式 `Result[T, NecError]` 错误处理组织核心求解器，剥离桌面 GUI 与原生库依赖，以纯 MoonBit API、标准 Touchstone/SVG/HTML5 导出与零依赖 JSON CLI 作为交付接口。
