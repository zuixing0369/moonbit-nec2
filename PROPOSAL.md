# MoonBit 开源大赛项目申报说明：`moonbit-nec2`（`zuixing0369/nec2@0.1.0`）

## 1. 项目名称

**`moonbit-nec2`（`zuixing0369/nec2@0.1.0`）** — 纯 MoonBit 1.0 净室实现的 **NEC-2 线天线矩量法（Method of Moments, MoM）三维电磁场求解器、`.nec` 卡片编解码器、多端口互阻抗 / Touchstone `.s1p`/`.s2p` 引擎、坡印廷功率守恒审计器与极坐标方向图 / 史密斯圆图可视化库**。

---

## 2. 项目简介

本项目以**工业与射频工程通用的 NEC-2（Numerical Electromagnetics Code）线天线建模与三维细线矩量法求解核心规范**为工程目标，采用纯 MoonBit 1.0（`moonc >= 1.0.0-rc1`，已于 **`moonc v1.0.0-rc3+59b6157b9`** 全量验证，现代 `moon.mod` + `moon.pkg` DSL，零 C FFI、零 Fortran/C 代码复用、零第三方运行时依赖，仅依赖 `moonbitlang/core`；全部非测试 `.mbt` 源码零 `.unwrap()`/`panic()`/`abort()`/`todo()`/吞错/`_ => ()` 通配忽略）净室实现了：

1. **严格失败闭环（Fail-Closed）NEC-2 `.nec` 文本与字节编解码及 3D 线网展开**：完整支持标准 `CM`/`CE`、`GW`（直线段）、`GA`（X-Z 平面圆弧）、`GH`（三维螺旋/螺线）、`GM`（右手欧拉旋转/平移/增量复制）、`GS`（全局几何单位缩放，米↔厘米↔英寸实测 **`4.45e-14`** `< 1e-12` 物理不变性）、`GE`（`0` 自由空间 / `1` PEC 理想镜像地）、`EX 0`（单/多端口电压源激励）、`LD 0/1/4/5`（串联 RLC、并联 RLC、固定复阻抗、有限电导率趋肤效应表面阻抗）、`GN -1/1`（自由空间 / 理想导电地镜像）、`FR 0/1`（线性与倍乘扫频）、`RP 0`（远场辐射方向图网格）、`XQ 0` 与 `EN`；纯 MoonBit `parse_nec_bytes` 完整支持 UTF-8（含/不含 BOM）、UTF-16 LE BOM、UTF-16 BE BOM、CRLF/LF、逗号/空白分隔与 Fortran `D` 指数（跨编码阻抗漂移 `< 1e-14`），并严格拒绝非法 UTF-8、奇数长度 UTF-16、未支持卡片与非法细线几何。
2. **全纯 MoonBit 三维细线 Galerkin 混合位积分方程（MPIE）矩量法内核、多端口互阻抗 $[Z]$ / $[S]$ 与精确 PEC 镜像引擎**：内置溢出安全复数运算、基于修正贝塞尔函数比值 $I_0(z)/I_1(z)$ 的圆柱导线趋肤效应表面阻抗模型、列主元复数稠密 LU 求解器（$[Z][I]=[V]$）、支持自由端 / 折弯 / 任意 $K$ 路多线节点（严格满足基尔霍夫电流定律 KCL）与 PEC 地面镜像延拓的双半段分段线性 Galerkin 基函数，结合精确解析 $1/R$ 奇异项提取与高斯-勒让德数值积分、闭式线性段远场辐射积分与 24×36 球面高斯-勒让德积分。支持单端口扫频及**多端口耦合阵列互导纳 $[Y]$ / 互阻抗 $[Z]$ / 散射参数 $[S]$ 矩阵求解（`solve_two_port_network`）**，实测洛伦兹互易误差 $|Z_{12}-Z_{21}|/|Z_{11}| \le 1.18\times 10^{-15}$、$|S_{12}-S_{21}| \le 2.73\times 10^{-16}$，并直接导出工业标准 **Touchstone 1.0 `.s1p` 与 `.s2p`** 文件（无缝衔接 MoonBit 射频 Touchstone 生态）。
3. **防幻觉（Anti-Illusion）坡印廷功率守恒审计证书、设计回归比对与离线 SVG / HTML5 天线规格书**：`audit_nec` / `audit_simulation` 在全扫频点**从原始功率独立重算**坡印廷平衡 $|P_{\text{in}} - (P_{\text{rad}} + P_{\text{loss}})| / P_{\text{in}}$ 与辐射效率并核验 8 项物理/数值守恒门禁（线性残差 $\le 10^{-11}$、互易矩阵对称性 $\le 10^{-12}$、无源电阻 $R_{\text{in}} > 0$、坡印廷守恒、效率物理界、非负欧姆损耗、$\Delta l/\lambda$ 与 $a/\Delta l$），同时拦截任何篡改字段与 `NaN`/`Inf` 污染并绑定纯 MoonBit FIPS 180-4 SHA-256 摘要；提供快照回归门禁 `diff_nec` 与零依赖纯 MoonBit E/H 极坐标方向图 SVG、归一化史密斯圆图 SVG、VSWR/$|S_{11}|$ 扫频曲线 SVG 及自包含离线 HTML5 天线数据手册。
4. **三后端全绿验证与独立 Python+NumPy/SciPy 电磁对照**：在 `js`、`wasm-gc`、`native` 三后端全部通过 `--deny-warn` 检查、**60/60** 单元测试（含 54 项单元/白盒/对抗测试 + `README.mbt.md` 中 6 个可执行文档测试）与 Release 构建；提供 Node.js CJS 导出（`js/`）、11 子命令契约化 CLI（`tools/nec2.cjs`，**33/33** 子进程契约测试）、独立外部消费端（`examples/public_consumer`）及 9 变异体打包门禁，且 7 套经典天线算例与独立 Python+NumPy/SciPy 电磁参考求解器（`scipy.linalg.solve` + `scipy.special.ive` + `leggauss(24)`）最大阻抗相对误差仅 **`4.76e-14`**，2 端口 $[Z]$/$[S]$ 误差仅 **`4.97e-15`** / **`2.08e-15`**。

---

## 3. 项目方向与通用性说明

### 3.1 领域方向与通用抽象

无线通信基站与相控阵天线研发、业余无线电与应急通信短波/VHF/UHF 阵列设计、航空航天遥测与卫星通信链路线天线仿真、高校电磁场与微波技术实验教学以及浏览器端在线射频 CAD 工具，均广泛采用 **NEC-2（`.nec`）** 作为事实标准的线天线描述与矩量法求解输入格式。传统工具链（Fortran `NEC-2`、`nec2c`、`4nec2`、`MMANA-GAL`）多受限于 GPL 许可、桌面本地二进制或缺乏跨端（Wasm-GC / JS / Native）嵌入式库接口。本项目将三维细线矩量法与多端口射频网络求解抽象为纯函数式、无外部运行时依赖的科学工程计算内核：

- 统一卡组 AST、多编码字节解码与三维线网展开：`NecDeck`、`WireMesh`、`parse_nec`、`parse_nec_bytes`、`serialize_nec`、`build_wire_mesh`；
- 通用三维细线复数矩量法、扫频与 2 端口互耦求解器：`solve_nec_at_freq`、`simulate_nec`、`solve_two_port_network`、`wire_surface_impedance_per_m`、`solve_complex_linear`；
- 远场辐射分析与射频 Touchstone 生态桥接：`sample_principal_plane_cut`、`export_touchstone_s1p`、`export_touchstone_s2p`；
- 防幻觉物理守恒质量门禁与多端离线可视化：`audit_nec`、`audit_simulation`、`diff_nec`、`render_polar_pattern_svg`、`render_smith_chart_svg`、`render_vswr_sweep_svg`、`render_report_html`；
- 随库附带 7 份覆盖经典教科书解析基准、多单元定向与 2 端口耦合相控阵的原创 `.nec` 算例（`examples/dipole_halfwave.nec`、`examples/monopole_pec.nec`、`examples/yagi_3el.nec`、`examples/dipole_loaded_copper.nec`、`examples/dipole_scaled_cm.nec`、`examples/dipole_scaled_inches.nec`、`examples/phased_array_2el.nec`）。

### 3.2 带日期的生态查重结论与相邻包对比（2026-12-28）

于 **2026-12-28** 对 `mooncakes.io` 全量索引（共 **4,936** 个已发布包，`.moonbit-sdk-rc3` 本地镜像索引）及 GitHub `language:MoonBit` 实时检索开展概念与同义词级别查重，检索词涵盖 `nec, nec2, antenna, dipole, pocklington, method-of-moments, smith-chart, vswr, radiation-pattern, electromagnetic`。检索结果：**`mooncakes.io` 上线天线 / NEC-2 / 矩量法 / 史密斯圆图类包数量为 0，GitHub `language:MoonBit` 同类包数量为 0**。

下表列出当前 Mooncakes 与 GitHub 生态中最相邻的电磁仿真与射频网络包，明确工程边界与上下游生态协同路径：

| 相邻 MoonBit 包（版本 / 仓库） | 既有定位与核心能力 | 与 `zuixing0369/nec2@0.1.0` 的本质差异 | 生态衔接与具体协同场景 |
|---|---|---|---|
| `ApolloWater/moonfdtd@0.4.0` | 二维笛卡尔网格 Yee 时域有限差分（2D FDTD）麦克斯韦方程时域推进求解器 | 面向二维规则网格时域波动仿真；不解析 NEC-2 `.nec` 卡片，不含三维任意朝向细线积分方程（EFIE/MPIE）矩量法、PEC 镜像理论、多端口互阻抗 $Z_{12}$/VSWR/史密斯圆图及三维远场天线增益分析 | 在教学与综合电磁仿真平台中，与 `ApolloWater/moonfdtd` 分别覆盖“2D 网格时域波动”与“3D 线结构频域矩量法天线”两大互补数值方法 |
| `guolei-dev/touchstone@0.2.1` 及 `2160763843a-cpu/moonbit-touchstone` | 射频 S 参数网络文件（Touchstone `.s1p`/`.s2p`）解析与网络参数处理 | 聚焦已测/已算 S 参数文件的网络级读取与级联分析；不从三维金属线天线几何计算物理电磁场、电流分布、互耦阻抗或远场辐射方向图 | **天然上下游生态桥接**：`zuixing0369/nec2` 内置 `export_touchstone_s1p` 与 `export_touchstone_s2p`（及 CLI `s1p`/`s2p` 命令），可直接将单端口天线反射与双端口耦合阵列 $[S]$ 参数导出为标准 `# MHZ S RI R 50` 文件，无缝馈入 `guolei-dev/touchstone` 完成天线+馈电匹配网络级联分析 |

### 3.3 MoonBit 生态实际落地场景

1. **浏览器端 Wasm-GC / JS 零后端天线 CAD 与教学实验平台**：直接编译至 `wasm-gc` 或 `js` 嵌入在线射频工具，用户拖入 UTF-8 或 Windows UTF-16 `.nec` 文件即可在毫秒级完成三维矩量法仿真、实时渲染 E/H 极坐标方向图与动态史密斯圆图，无需搭建后端 Fortran `nec2c` 服务。
2. **多单元相控阵与射频匹配网络 CI 自动化回归门禁**：在硬件/射频团队 Git 仓库中通过 `tools/nec2.cjs audit`、`two-port`、`s2p` 与 `diff` 对阵列几何改版执行自动化坡印廷功率守恒检查、互耦隔离度 $|S_{21}|$ 监控、洛伦兹互易验证与 `.s1p`/`.s2p` 导出（下游对接 `guolei-dev/touchstone`），一旦网格过粗、效率不达标或阻抗偏离门限即以退出码 `3` 自动阻断合入。
3. **跨国公制/英制天线模型无损复核与离线规格书归档**：自动处理 `GS` 缩放卡（cm/inch→m）、`GM` 三维阵列变换与 `LD 5` 有限导体损耗，并一键输出含 SHA-256 摘要、守恒审计证书与全套 SVG 图表的离线 HTML5 天线工程规格书。

---

## 4. 预期使用场景（3 个端到端可复现案例）

### 场景 1：经典 $\lambda/2$ 偶极子与 PEC 理想地上 $\lambda/4$ 单极子镜像理论验证及 `.s1p` 导出

- **解决谁的问题**：射频工程师与高校电磁实验需验证标准自由空间半波偶极子与理想地平面四分之一波长单极子的阻抗减半（$Z_{\text{mono}} \approx Z_{\text{dipole}}/2$）及半球方向性 $+3.01\text{ dB}$ 规律，并将扫频反射参数无缝导出为 Touchstone `.s1p` 供匹配网络工具（如 `guolei-dev/touchstone`）使用。
- **可复现命令与输入**：基于 `examples/dipole_halfwave.nec` 与 `examples/monopole_pec.nec`：
  ```bash
  node tools/nec2.cjs solve --freq 299.792458 examples/dipole_halfwave.nec
  node tools/nec2.cjs solve --freq 299.792458 examples/monopole_pec.nec
  node tools/nec2.cjs s1p --z0 50 --out dipole.s1p --exclusive examples/dipole_halfwave.nec
  ```
- **实测输出**：在 $299.792458\text{ MHz}$（$\lambda = 1.0\text{ m}$）处，半波偶极子 $Z_{\text{in}} = \mathbf{72.95 + j4.32\ \Omega}$、$D = \mathbf{2.14\text{ dBi}}$、E 面 $\text{HPBW} = \mathbf{78.37^\circ}$、H 面 $\text{HPBW} = \mathbf{360.0^\circ}$；PEC 理想地上单极子 $Z_{\text{in}} = \mathbf{36.58 + j2.80\ \Omega}$、$D = \mathbf{5.15\text{ dBi}}$（精确高出 **`+3.0104 dB`**）、E 面 $\text{HPBW} = \mathbf{39.18^\circ}$；两者坡印廷功率守恒相对误差均仅 **`1.05e-05`**，并成功原子落盘 9 频点 `# MHZ S RI R 50` `.s1p` 文件。

### 场景 2：2 单元耦合相控阵互阻抗 $Z_{12}$、波束扫描、Touchstone `.s2p` 导出与 3 单元八木规格书

- **解决谁的问题**：阵列与定向天线开发者需精确量化相邻振子间的互耦阻抗 $Z_{12}$ 与隔离度 $|S_{21}|$、执行互耦补偿波束赋形、导出标准 2 端口 `.s2p` 网络文件并归档离线工程规格书。
- **可复现命令与输入**：基于 `examples/phased_array_2el.nec`（30 段 2 端口耦合阵列）与 `examples/yagi_3el.nec`（45 段三单元八木）：
  ```bash
  node tools/nec2.cjs two-port --z0 50 examples/phased_array_2el.nec
  node tools/nec2.cjs s2p --z0 50 --out phased_array.s2p --exclusive examples/phased_array_2el.nec
  node tools/nec2.cjs audit examples/yagi_3el.nec
  node tools/nec2.cjs render-html --out yagi_report.html --exclusive examples/yagi_3el.nec
  ```
- **实测输出**：`two-port` 实测 $d=0.25\lambda$ 耦合阵列自阻抗 $Z_{11} = Z_{22} = \mathbf{70.32 + j3.13\ \Omega}$、互阻抗 $Z_{12} = Z_{21} = \mathbf{36.47 - j33.32\ \Omega}$、互耦 $|S_{21}| = \mathbf{-9.41\text{ dB}}$、洛伦兹互易误差 **`6.23e-16`**（严格无源 `is_passive: true`），利用所解 $[Z]$ 矩阵进行互耦补偿驱动可将端射心形波束前后比由 `3.40 dB` 提升至 **`26.71 dB`**，`s2p` 原子输出 5 频点标准 9 列 `# MHZ S RI R 50` `.s2p` 文件；3 单元八木 `audit` 8/8 通过（$Z_{\text{in}} = \mathbf{22.59 + j7.03\ \Omega}$、$D = \mathbf{8.44\text{ dBi}}$、$\text{F/B} = \mathbf{20.48\text{ dB}}$、坡印廷误差 **`4.75e-05`**）并生成含三张内嵌 SVG 与 `.s1p` 的离线 HTML5 规格书。

### 场景 3：有耗铜导线效率核算（`LD 5` + `LD 0`）与 `GS` 公制/英制单位不变性自动化比对

- **解决谁的问题**：天线量产前需定量核算铜导线趋肤效应损耗与加载电阻对辐射效率的影响，同时确保使用厘米（`GS 0 0 0.01`）或英寸（`GS 0 0 0.0254`）编写的 `.nec` 卡片与国际单位制米文件求解结果严格零漂移。
- **可复现命令与输入**：基于 `examples/dipole_loaded_copper.nec`、`examples/dipole_scaled_cm.nec` 与 `examples/dipole_scaled_inches.nec`：
  ```bash
  node tools/nec2.cjs audit examples/dipole_loaded_copper.nec
  node tools/nec2.cjs audit --min-efficiency 0.90 examples/dipole_loaded_copper.nec
  node tools/nec2.cjs diff --max-z-rel 1e-12 --max-vswr 1e-12 --max-gain-db 1e-12 examples/dipole_halfwave.nec examples/dipole_scaled_cm.nec
  node tools/nec2.cjs diff --max-z-rel 1e-12 --max-vswr 1e-12 --max-gain-db 1e-12 examples/dipole_halfwave.nec examples/dipole_scaled_inches.nec
  ```
- **实测输出**：有耗铜偶极子（$\sigma = 5.8\times 10^7\text{ S/m}$ + $25\ \Omega$ 串联负载）实测 $Z_{\text{in}} = \mathbf{98.15 + j4.48\ \Omega}$、方向性 $D = \mathbf{2.14\text{ dBi}}$、IEEE 增益 $G = \mathbf{0.85\text{ dBi}}$、辐射效率 $\eta = \mathbf{74.34\%}$、坡印廷守恒误差 **`7.24e-06`**，触发 `--min-efficiency 0.90` 时精确以退出码 `3` 拦截；米 vs 厘米与米 vs 英寸全 9 频点 `diff` 退出码均为 `0`，阻抗最大相对漂移分别仅 **`4.88e-14`** 与 **`4.45e-14`**（`< 1e-12`）。

---

## 5. 拟实现的核心功能与验证边界

### 5.1 规范内核心范围（In-Spec Core Scope — 已全部实现并验证）

| 模块文件 | 核心公开 API / 能力 | 实测验证结果 |
|---|---|---|
| `types.mbt` | 全套强类型 NEC-2 卡片、电磁结果与 2 端口网络数据结构（`Vec3`、`Complex`、`NecError`、`NecDeck`、`WireMesh`、`FrequencySolution`、`NecSimulationResult`、`TwoPortPoint`、`TwoPortNetworkResult`、`NecAuditCertificate`、`NecDiffReport`） | 全部实现 `#derive(Debug, Eq, ToJson)`，零警告 |
| `sha256.mbt` | 纯 MoonBit FIPS 180-4 SHA-256（`sha256_bytes_hex`、`sha256_string_hex`） | 通过 NIST 标准向量白盒测试（`invariants_wbtest.mbt`） |
| `complex.mbt` | 溢出安全复数算术（`c_add`..`c_div`、`asinh_d`）、修正贝塞尔圆柱导线趋肤效应表面阻抗 `wire_surface_impedance_per_m`、列主元复数稠密 LU 求解器 `solve_complex_linear` 与残差评估 `complex_residual_rel` | 通过 3×3 复线性方程与奇异矩阵拒绝测试；与 `scipy.special.ive` 及 `scipy.linalg.solve` 一致至 `1e-14` |
| `parser.mbt` & `writer.mbt` | 失败闭环 `parse_nec` & `parse_nec_bytes`（UTF-8 BOM、UTF-16 LE/BE BOM、CRLF/LF、逗号/空白、Fortran `D` 指数、1-based 行号诊断、零通配 `_ => ()`）、无损序列化 `serialize_nec` 及 Touchstone 1.0 导出 `export_touchstone_s1p` / `export_touchstone_s2p` | 全部算例无损往返字节一致；UTF-16 LE/BE 相对 UTF-8 阻抗漂移 `< 1e-14`；畸形编码/卡片全部拒绝 |
| `geometry.mbt` | 三维线网展开与细线校验 `build_wire_mesh`（`GW`/`GA`/`GH`/`GM`/`GS`/`GE`）、段寻址 `resolve_segment_index` 与负载映射 `resolve_load_segments` | 精确展开圆弧、螺旋、旋转复制与 `GS` 缩放（`< 1e-14 m`），拒绝零长/粗线/地下段 |
| `mom.mbt` & `pattern.mbt` | 双半段分段线性 Galerkin MPIE 矩阵装配（解析 $1/R$ 奇异项提取 + 2/4 点高斯-勒让德 + PEC 镜像 + KCL 多线节点）、`solve_nec_at_freq`、`simulate_nec`、2 端口网络求解 `solve_two_port_network`、闭式线性远场积分 `linear_piece_far_moment`、24×36 球面积分与主平面采样 `sample_principal_plane_cut` | 7 算例相对独立 Python+NumPy/SciPy 电磁对照器最大阻抗相对误差 **`4.76e-14`**、增益误差 **`4.00e-14 dB`**、F/B 误差 **`2.42e-13 dB`**、效率误差 **`7.77e-15`**；2 端口 $[Z]$/$[S]$ 相对误差 **`4.97e-15`** / **`2.08e-15`** |
| `audit.mbt` | 防幻觉 8 项独立物理与数值守恒审计 `audit_nec` / `audit_simulation`（从原始功率独立重算）与设计回归比较器 `diff_nec` | 7 算例及 `GA` 圆环、`GH` 螺旋全 8/8 通过；粗网格、低效率、超紧纵横比及篡改功率/残差/对称性/无源性/`NaN` 全部准确拒绝（`network_adversarial_test.mbt`） |
| `viz.mbt` | 零依赖纯 MoonBit `render_polar_pattern_svg`（E/H 双极坐标图）、`render_smith_chart_svg`（归一化史密斯圆图）、`render_vswr_sweep_svg`（VSWR 与 $|S_{11}|$ 双轴曲线）、`render_report_html`（自包含 HTML5 数据手册） | XML 安全转义，含 SHA-256、审计证书与 `.s1p` 预览 |
| `fixtures.mbt` + `cmd/*` + `examples/public_consumer` | 7 套原创经典 `.nec` 算例、`cmd/main`、`cmd/audit_suite`、`cmd/render_charts`、`cmd/render_report` 及独立外部消费端 | `moon test` 三后端 **60/60 PASS**（54 项单元/白盒/对抗测试 + 6 项 `README.mbt.md` 文档测试）；`tools/ci-public-consumer.py` 三后端完全一致 |
| `js/` + `tools/nec2.cjs` + 验证脚本 | CJS 导出、`tools/nec2.cjs` 11 大子命令（含 `two-port` 与 `s2p`，支持 `--stdin`/`-`、`--out --exclusive` 原子写、严格 UTF-8、退出码 `0/2/3`）、`tools/bench_perf.py`、`tools/ci-consumers.py`、`tools/ci-package.py`、`verification/verify_oracle.py` | **33/33** CLI 契约测试通过；**9/9** 恶意压缩包变异体全部拦截（含 `PROPOSAL.md` 与 `tools/bench_perf.py` 必选校验）；Release 5 次中位耗时（`cmd/audit_suite` 7 算例共 51 频点全 3D MoM + 2 端口 `[Z]`/`[S]` 求解）：`native 337.85 ms` / `js 569.82 ms` / `wasm-gc 603.51 ms` |

### 5.2 规范外非目标边界（Out-of-Spec Non-Goals）

以下功能明确属于 **本项目细线自由空间 / 理想导电地（PEC）核心矩量法范围之外的高级扩展模块或桌面交互层**，在解析器中均采用**严格失败闭环（显式诊断拒绝，绝不静默忽略）**策略，不与 §2–§3 声明矛盾：

- **有耗半空间索末菲-诺顿（Sommerfeld-Norton）地表积分地（`GN 0` / `GN 2`）与有限径向地网屏幕**：需要二维复平面索末菲特异积分插值表，属于超出理想导电地镜像理论的高级地质电磁扩展；解析器遇到 `GN 0`/`GN 2` 时以 `InvalidGround` 显式报错拒绝。
- **三维面片（Surface Patch `SP`/`SM`）与传输线/二端口网络卡片（`TL`/`NT`）以及平面波散射激励（`EX 1..5`）**：本项目聚焦三维细线天线辐射与电压源激励（`EX 0`）；遇到面片或平面波卡时分别以 `UnsupportedCard` / `InvalidExcitation` 显式报错拒绝。
- **近场网格扫描（`NE`/`NH`）与桌面交互式三维 OpenGL 天线建模 GUI**：本项目定位为可嵌入多端（JS / Wasm-GC / Native）的基础计算与编解码库，可视化交付为标准离线 SVG 与 HTML5 工程数据手册。

---

## 6. 项目原创性说明

- 本项目全部 MoonBit 源码（`types.mbt`、`sha256.mbt`、`complex.mbt`、`parser.mbt`、`writer.mbt`、`geometry.mbt`、`mom.mbt`、`pattern.mbt`、`audit.mbt`、`viz.mbt`、`fixtures.mbt`、`js/api.mbt`、`cmd/*`、`examples/public_consumer/main.mbt` 及全部测试文件）均为 **100% 独立净室原创（Clean-Room Implementation）**，未抄袭、未搬运任何 Fortran `NEC-2`、`nec2c`（GPL）、`4nec2` 或其他 C/C++/Python 电磁求解器源码。
- 核心 `.nec` 失败闭环文本/字节解析器、三维线网展开、双半段 Galerkin MPIE 奇异积分核、修正贝塞尔趋肤效应阻抗、复数稠密列主元 LU 求解器、多端口互阻抗 $[Z]$/$[S]$ 求解与 `.s1p`/`.s2p` 导出、闭式远场积分、防幻觉坡印廷功率守恒审计及三类 SVG / HTML5 渲染器完全由原生 MoonBit 1.0 实现并掌握全部核心计算；Node.js 包装层 `tools/nec2.cjs` 仅负责 CLI 参数解析、严格 UTF-8 读写、原子落盘与退出码映射。

---

## 7. 依赖与参考项目说明

1. **运行时依赖**：**零第三方依赖**，仅依赖 MoonBit 官方标准库 `moonbitlang/core`（`moonbitlang/core/math`、`moonbitlang/core/string`）。
2. **规范与测试算例三级溯源（详见 `SOURCES.md` 与 `NOTICE`）**：
   - **第一级（原创作品）**：全部 MoonBit 源码与 7 份经典天线 `.nec` 算例（`examples/dipole_halfwave.nec`、`examples/monopole_pec.nec`、`examples/yagi_3el.nec`、`examples/dipole_loaded_copper.nec`、`examples/dipole_scaled_cm.nec`、`examples/dipole_scaled_inches.nec`、`examples/phased_array_2el.nec`）均为基于标准电磁几何参数原创编写，未拷贝任何第三方私有或 GPL 算例。
   - **第二级（公有领域规范）**：`sha256.mbt` 依据美国联邦标准 NIST FIPS PUB 180-4（17 U.S.C. § 105 公有领域）实现；NEC-2 卡组语法参考劳伦斯利弗莫尔国家实验室公开技术报告 LLNL UCID-18834（1981）。
   - **第三级（技术标准事实互操作重编码）**：细线混合位积分方程（Harrington / Balanis）、PEC 镜像理论、圆柱导体修正贝塞尔趋肤阻抗公式与 Touchstone 1.0 `.s1p`/`.s2p` 文本格式均为公开科学工程事实与非版权协议规范，由本项目独立净室实现。
3. **离线对照工具声明**：独立电磁对照脚本 `verification/verify_oracle.py` 仅在本地开发与 `.github/workflows/ci.yml` 离线验证阶段调用 Python 3、NumPy 与 SciPy（`scipy.linalg.solve`、`scipy.special.ive`），**未链接、未拷贝、未随 MoonBit 运行时库分发**。
4. **许可证完整性**：本项目采用 **Apache-2.0** 许可证，`LICENSE` 文件通过官方 OSI 原文脚本逐字节安装（11,358 字节，LF 换行，`.gitattributes` 锁定 `LICENSE text eol=lf`），精确 SHA-256 为 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`，并由 `tools/verify-package.py` 与 `verification/verify_oracle.py` 在每次 CI 中强制校验。

---

## 8. GitHub 仓库、Mooncakes 包与提交记录

- **GitHub 公开仓库与实时 CI 绿灯证据**：
  - 公开代码仓库：`https://github.com/zuixing0369/moonbit-nec2`（完整可克隆仓库，`HEAD == origin/main`）
  - GitHub Actions 远程全绿 CI 记录：`https://github.com/zuixing0369/moonbit-nec2/actions/runs/52321484718`（Run `52321484718`，在 `ubuntu-24.04` + `moonc v1.0.0-rc3` 上全部通过格式、`.mbti` 冻结、`--deny-warn`、三后端 60/60 测试与 Release 构建、性能基准、9 变异体打包门禁、33 项 CLI 契约、独立三后端消费端与 Python+NumPy/SciPy 7 算例 + 2 端口电磁对照）
- **Mooncakes.io 实发上线包（`HTTP 200` 已核验）**：
  - 包页面链接：`https://mooncakes.io/docs/zuixing0369/nec2`（版本 **`zuixing0369/nec2@0.1.0`**，Apache-2.0，于 `2026-12-28` 完成 `moon publish` 实发上线，`HTTP 200` 与 `moon view zuixing0369/nec2` 已核验）
  - 安装命令：`moon add zuixing0369/nec2@0.1.0`
- **阶段性提交记录与全栈 CI 覆盖**：Git 仓库按工程阶段拆分为 **14 次清晰可追溯的阶段性提交**（项目脚手架与 verbatim OSI 许可 → 类型/SHA-256/复数 LU 与趋肤阻抗内核 → `.nec` 失败闭环编解码与三维线网展开 → 3D 细线 Galerkin MPIE 求解器与远场方向图 → 坡印廷守恒审计与离线 SVG/HTML5 可视化 → 6 份经典算例与 42 项测试含 `README.mbt.md` → 4 个 `cmd/*` 演示与独立 `examples/public_consumer` → Node.js CJS 导出与 CLI 及契约测试 → 打包门禁/性能基准/SciPy 对照脚本与 CI 工作流 → 初版 `README.md`/`VALIDATION.md`/`PROPOSAL.md` → 消除全部通配忽略 + 多端口互阻抗 $[Z]$/$[S]$ 与 `.s2p` 桥接 + UTF-16 `parse_nec_bytes` + 防幻觉篡改检测与 60 项测试/33 项 CLI 契约/7 算例 SciPy 对照升级 → 标杆级 `README.md`/`VALIDATION.md`/`PROPOSAL.md` 同步交付 → 正式绑定 `zuixing0369/nec2` 命名空间与公开仓库 → 回填 `mooncakes.io` 实发链接与绿灯 CI Run `52321484718` 证据）；`.github/workflows/ci.yml` 全量覆盖 `moonc >= 1.0.0-rc1` 版本门禁、`moon fmt --check`、`.mbti` 冻结比对、`moon check --target all --deny-warn`、三后端 60 项测试与发布构建、三后端 Release 性能基准（`tools/bench_perf.py`）、9 变异体打包门禁、33 项 CLI 契约测试、三后端独立消费端验证以及独立 Python+NumPy/SciPy 7 算例 + 2 端口电磁对照验证。
