# 07 Snowy-dove 3.0 逐文件改造清单

> 原则：**最小改造**，不整体重写；保留已验证可用的正射、定标、系数、工具函数。
> 本轮仅列改造方案，**未修改任何生产源码**。

---

## 1. 改造总览

| 优先级 | 含义 |
|---|---|
| P0 | 不做就无法满足 3.0 核心需求 |
| P1 | 影响稳定性/可复现性 |
| P2 | 增强项，可在 P0 完成后补 |

| 文件 | 动作 | 优先级 |
|---|---|---|
| sdMain.pro | 修改 | P0 |
| sdStructDefine.pro | 修改 | P0 |
| sdProcessor_PMS.pro | 修改 | P0 |
| sdCommonProcess.pro | 修改 | P0 |
| sdPanSharpen.pro | 修改（新增 GS） | P0 |
| sdNDVIGenerate.pro | 修改 | P0 |
| sdQUAC.pro | 修改 | P0 |
| sdConvertToGeoTIFF.pro | 修改 | P0 |
| sdDelTempFiles.pro | 修改 | P0 |
| sdLog.pro | 修改 | P1 |
| sdQUACDivide.pro | 修改/替换 | P1 |
| sdPyramidCreate.pro | 修改 | P1 |
| sdRPCWarp.pro | 小改 | P1 |
| sdGetPANMS.pro | 小改 | P1 |
| 新增 sdSceneState.pro | 新增 | P0 |
| 新增 sdQualityReport.pro | 新增 | P1 |
| 新增 sdGSSharpen.pro | 新增 | P0 |
| 其余 | 保留 | - |

---

## 2. 逐文件说明

### 2.1 sdMain.pro（修改，P0）

| 现状 | 改造 |
|---|---|
| :210-211 启动即递归删除输出目录 | 改为"只创建不删除"；新增 `CLEAN` 关键字时才清空 |
| :212 整批一个 logfn | 每景生成独立日志：`<输出目录>\<景名>\<景名>.log` |
| :252-265 逐景无异常隔离 | 循环体内加 `CATCH`；单景失败写状态 `failed` 并继续下一景 |
| 无状态文件 | 每景开始写 `state.json`（pending/processing/done/failed + 时间 + 输出清单） |
| 无续跑 | 启动时扫描 `state.json`，跳过 `done`，重试 `failed`/`processing` |
| 无人工决策 | GS 失败写 `AWAITING_DECISION`，批量模式入待决队列，**不得自动切换 Brovey** |
| 无白名单 | 入口校验仅允许 GF-2 PMS1/PMS2，其他传感器直接拒绝并记录 |
| 新增参数 | `/GS`、`/BROVEY`、`/KEEP`、`FCFG=`（可选）、`OUTSUB=` |

**注意**：不要改变 `.compile sdMain` 优先的公共块约定（sdMain.pro:186 的 6 变量声明必须保留在该文件）。

### 2.2 sdStructDefine.pro（修改，P0）

| 新增字段 | 用途 |
|---|---|
| `mss_refl_fn` | MSS 反射率输出路径 |
| `fused_fn` | 1m 融合输出路径 |
| `scene_dir` | 每景子目录 |
| `quality_fn` | 质量报告路径 |
| `flag_gs` / `flag_brovey` | 融合方法选择 |
| `flag_keep` | 是否保留中间成果 |
| `state_fn` | 状态文件路径 |

其它：

- `tempfiles` 由 20 增加到 **30**（GS + 双输出 + NDVI 后临时文件增多）；
- `information[4]` 解析增加长度校验（不足 5 段时报错并跳过该景）；
- `satellite`/`sensor` 做 `STRUPCASE` 归一化，避免大小写导致系数未定义。

### 2.3 sdProcessor_PMS.pro（修改，P0）

目标顺序（对应 3.0，两条支线独立）：

```
解压 → PAN/MSS 正射 → PAN/MSS 定标（强制+校验）
     ├─ 支线 A：GS 融合 → 成功/失败决策 → fused_fn
     └─ 支线 B：MSS QUAC → ÷10000 → mss_refl_fn → NDVI
```

关键改动：

| 行 | 现状 | 改造 |
|---|---|---|
| :23-25 | 正射 | 保留 |
| :35-39 | 定标 | 保留实现，改为**强制**并增加波段/系数/输出校验 |
| :42-48 | 融合输出到 `outputfn` 或临时 | 改为独立 `fused_fn`，QUAC **不得覆盖** |
| 新增 | - | MSS 独立支线：QUAC(MSS 辐射亮度) → `mss_refl_fn`，独立 `TRY/CATCH` |
| :51 | 调用 sdCommonProcess | 拆分为融合后处理与 MSS 后处理 |

### 2.4 sdCommonProcess.pro（修改，P0）

| 行 | 现状 | 改造 |
|---|---|---|
| :9-21 | QUAC/QUACDivide 处理融合影像 | 移到 `sdProcessor_PMS` 的 MSS 分支；本过程不再处理 QUAC |
| :30-32 | NDVI 基于 `outputfn` | 改为基于 `mss_refl_fn` |
| :35-41 | TIFF 导出后可能删除成果 | 传 `KEEP_ENVI` 参数，默认保留 |
| :44-45 | 金字塔 + 清理 | 金字塔对 `mss_refl_fn`、`fused_fn`、NDVI、TIFF 分别处理；清理按策略 |

### 2.5 新增 sdGSSharpen.pro（P0）

```
输入：pan_fn, ms_fn, out_fn, sensor（'gf2-pms1' / 'gf2-pms2'）
流程：
  1. 校验 PAN/MSS 尺寸、范围、投影一致（不一致则先重采样 MSS）
  2. 调用 ENVITask('GramSchmidtPanSharpening')
       INPUT_LOW_RESOLUTION_RASTER  = MSS
       INPUT_HIGH_RESOLUTION_RASTER = PAN
       SENSOR                       = 'gf2-pms1' / 'gf2-pms2'（小写）
       RESAMPLING                   = 'Bilinear'
       OUTPUT_RASTER_URI            = out_fn
  3. 校验输出存在、波段数=4、地理参考可读
  4. 成功 → GS_SUCCESS；失败 → GS_FAILED → AWAITING_DECISION
  5. 绝不静默回退 Brovey
```

### 2.6 sdPanSharpen.pro（修改，P0）

| 改动 | 说明 |
|---|---|
| 保留 Brovey 实现 | 作为 GS 失败后的备选 |
| 去掉 Python 优先逻辑或保留为可选 | 当前 Python 路径失败判定脆弱 |
| 返回结构化状态 | `status, msg`，而不是只写日志 |
| 增加输入尺寸/投影校验 | 解决 D-03/D-04 |
| 地理参考继承补全 | 复制 `map info`、`projection info`、`coordinate system string`、`datum`、`units` |
| 量纲检查 | 若 MSS 为反射率、PAN 为辐射亮度，先归一化或拒绝 |

### 2.7 sdQUAC.pro（修改，P0）

| 改动 | 说明 |
|---|---|
| 增加 `CATCH, err` | 失败返回状态，不中止整批 |
| 元数据幂等 | 写 wavelength 前先检查是否已存在，避免重复行 |
| 输出校验 | `Task.OUTPUT_RASTER` 是否存在、波段数是否一致 |
| 日志分级 | 失败写 ERROR 并记录 `!ERROR_STATE.MSG` |
| 支线隔离 | QUAC 失败只影响 MSS 反射率支线，不改写/不删除 `fused_fn` |

### 2.8 sdQUACDivide.pro（修改，P1）

| 方案 | 说明 |
|---|---|
| 方案 A（推荐） | 用 ENVI 栅格运算（如 `ENVITask('SpectralMath')` 或 Band Math）替代 `sd_radcal.exe` |
| 方案 B | 保留 exe，但检查 `FILE_TEST(fileOut)` 与 SPAWN 返回码，失败回退方案 A |

目的：消除对外部 exe 的依赖与"崩溃仍报成功"的风险。

### 2.9 sdNDVIGenerate.pro（修改，P0）

| 改动 | 说明 |
|---|---|
| 输入改为 `mss_refl_fn` | 满足"基于 MSS 反射率" |
| 波段索引显式化 | 从 sdstruct 或 hdr 的 wavelength 判断红（≈665nm）与 NIR（≈821nm） |
| 用 IDL/ENVI 计算替代 exe | NDVI = (NIR−R)/(NIR+R)，避免外部依赖 |
| 输出校验 | 值域应在 [-1,1]，越界记 ERROR |

### 2.10 sdConvertToGeoTIFF.pro（修改，P0）

| 改动 | 说明 |
|---|---|
| 增加 `KEEP_ENVI` 参数 | 默认**不删除** ENVI 成果 |
| BigTIFF | 显式检测文件大小，必要时启用 BigTIFF 选项 |
| 导出校验 | 检查 `_TIFF.tiff` 是否存在、大小是否合理 |
| 头文件补全 | 写 `byte order`，尽量保留 `map info`/`projection info` |
| 命名 | 保留 `_TIFF.tiff`，避免与 `.dat` 同名 |

### 2.11 sdDelTempFiles.pro（修改，P0）

| 改动 | 说明 |
|---|---|
| 增加 `KEEP_TEMP` 参数 | 保留中间成果时跳过删除 |
| 只删除真正的临时文件 | 不删除 `mss_refl_fn`、`fused_fn` |
| 解压目录 | 由 `KEEP_L1` 控制，默认保留原始解压件 |

### 2.12 sdLog.pro（修改，P1）

| 改动 | 说明 |
|---|---|
| 增加 `LOGFN=` 参数 | 支持每景独立日志 |
| 增加级别 | INFO/WARN/ERROR |
| 修复 `FILE_BASENAME` 风险 | 将 `if N_PARAMS() then` 改为 `if N_PARAMS() eq 1 then`；修正后第二参数必须为字符型（现有 46 处调用已满足） |
| 可选：同时写 JSON | 便于质量报告汇总 |

### 2.13 sdPyramidCreate.pro（修改，P1）

| 改动 | 说明 |
|---|---|
| 参数化文件列表 | 不再硬编码 `sdstruct.outputfn` |
| 跳过不存在的文件 | 已有逻辑保留 |
| 记录 .enp 大小 | 供质量报告 |

### 2.14 sdRPCWarp.pro（小改，P1）

| 改动 | 说明 |
|---|---|
| Python 失败判定 | 不只看 `'-1'`，同时检查 `FILE_TEST(fileOut)` |
| 统一网格 | 可选：输出前把 PAN/MSS 对齐到同一网格（3.0 建议在融合前做） |
| 保留现有 ENVI 回退 | 已验证可用 |

### 2.15 sdGetPANMS.pro（小改，P1）

| 改动 | 说明 |
|---|---|
| 数量校验 | `n` 不是 2/6 时给出明确错误并跳过该景 |
| 空白检查 | `WHERE` 结果为空时不要直接取 `[0]` |
| 大小写 | Windows 不敏感、Linux 敏感，统一 `FILE_SEARCH` 模式 |

---

## 3. 可直接保留（不改）

| 文件 | 理由 |
|---|---|
| sdRadianceCalibration.pro | ApplyGainOffset 版本已验证，波段映射正确 |
| sdRPCRedefine.pro | GF6 专用，GF2 阶段不触发 |
| sdSubsetByShp.pro / sdShpValid.pro | 逻辑独立，无 3.0 冲突 |
| sdDecompress.pro | 解压逻辑可用 |
| sdReadHeader.pro / sdWriteHeader.pro | 工具函数 |
| sdAddMetadata.pro | 可用（建议调用方做幂等） |
| sdTimeStr.pro / sdPoint2Underscore.pro | 纯工具 |
| sdDelImageFile.pro | 可用，由调用方决定何时调用 |
| sd_wavelength.pro | 与官方响应函数一致 |
| sd_wavelength_max_response.pro | 孤儿文件，保留不影响运行 |
| sd_radcalcoeff_2013~2021.pro | 系数原样保留（2022+ 待补） |
| sdMosaicGF6.pro / sdProcessor_GF1_WFV.pro / sdProcessor_GF6_WFV.pro | 本阶段不涉及 |
| sdLonLatRangeIntersect.pro | 辅助函数 |
| sdPreLog.pro | 可用（需增加 GS/输出路径回显） |
| sdValidTempFilename.pro | 可用（建议增加数量不足时的保护） |

---

## 4. 新增文件建议

| 文件 | 作用 |
|---|---|
| sdSceneState.pro | 读写 `state.json`，实现断点续跑 |
| sdQualityReport.pro | 生成每景 `quality.json` + 可读报告 |
| sdGSSharpen.pro | GS 融合封装 + 失败交互 + Brovey 回退 |
| sdSceneDir.pro（可选） | 统一每景子目录结构 |

建议目录结构：

```
Sonwy-Dove-Output/
└── GF2_PMS1_E108.0_N21.7_20250402_L1A.../
    ├── state.json
    ├── quality.json
    ├── <景名>.log
    ├── <景名>_MSS_REFL.dat / .hdr
    ├── <景名>_MSS_REFL_NDVI.dat / .hdr
    ├── <景名>_FUSED_1M.dat / .hdr
    └── <景名>_FUSED_1M_TIFF.tiff
```

---

## 5. 最小改造路径（按顺序）

| 步 | 内容 | 验收 |
|---|---|---|
| 1 | 新增 MSS 反射率独立输出（定标→QUAC→÷10000→`mss_refl_fn`） | 单景产出 MSS 反射率 |
| 2 | 融合独立输出 `fused_fn`，不再被 QUAC 覆盖 | 同时存在两套成果 |
| 3 | NDVI 改基于 `mss_refl_fn` | NDVI 值域合理、波段正确 |
| 4 | QUAC 增加 CATCH + 输出校验 | QUAC 失败不中止整批 |
| 5 | GS 封装 + 失败询问 + Brovey 回退 | 交互可选 |
| 6 | 不删输出目录/中间成果；TIFF 不删 ENVI | 成果完整 |
| 7 | 每景子目录 + 独立日志 + 质量报告 + 状态文件 | 可续跑、可追踪 |

**不建议**：整体重写、改变公共块机制、替换正射/定标实现。
