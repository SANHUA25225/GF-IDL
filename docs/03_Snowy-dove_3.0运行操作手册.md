# 03 Snowy-dove 3.0 运行操作手册

本手册是**可直接照着操作**的分步教程。所有命令均对应真实程序入口：

| 入口 | 作用 |
|---|---|
| `sdCompileAll` | 统一编译 `src\*.pro` |
| `sdEnvCheck` | 环境与 ENVI 任务检查 |
| `sdSceneInspect` | 单景只读预检查（函数） |
| `sdMain` | 总入口（单景 / 多景 / tar.gz） |
| `sdBatchManager` | 批处理入口（`sdMain` 内部调用） |

本文示例路径：

- 源码：`H:\GF-IDL`
- 测试数据：`D:\aaaJZ\GF2_PMS1_E108.0_N21.7_20250402_L1A14547899001`
- 输出：`D:\aaaJZ\Snowy-Dove-Output`
- 临时：`D:\aaaJZ\Snowy-Dove-Temp`

请按实际路径替换。

---

## 步骤 1 启动 IDL

1. 从开始菜单启动 **IDL 8.8 Workbench**，等待出现 `IDL>` 控制台提示符。
2. 程序会自动建立 ENVI 会话：
   - 若当前已有 ENVI 会话，则复用；
   - 否则自动创建 headless ENVI 会话（需要 ENVI 许可）。
3. 如果 ENVI 中手动打开了本景的大 TIFF，请先关闭，避免内存与文件锁冲突。

> `sdMain` 结束时只会关闭它自己创建的 headless ENVI 会话，不会关闭你手动打开的 ENVI 窗口。

---

## 步骤 2 设置当前目录与路径

在 IDL 控制台逐行执行：

```idl
CD, 'H:\GF-IDL\src'
!PATH = 'H:\GF-IDL\src;' + !PATH
```

每次新开 IDL 会话都要执行一次。

---

## 步骤 3 编译程序

```idl
.compile sdCompileAll
sdCompileAll
```

预期输出：

```text
sdMain.pro | OK
sdApplyGainOffset.pro | OK
...
COMPILE RESULT: 0 error(s)
```

若显示 `ERROR`，先根据错误行修复或反馈，不要继续运行。

---

## 步骤 4 环境检查

```idl
sdEnvCheck
```

预期输出（节选）：

```text
IDL release : 8.8
IDL platform: Win32 / x86_64
ENVI        : OK
TASK RPCOrthorectification : OK
TASK ApplyGainOffset : OK
TASK QUAC : OK
TASK GramSchmidtPanSharpening : OK
ENV CHECK: PASS
```

可同时写入文件：

```idl
sdEnvCheck, outfile = 'D:\aaaJZ\env_check.txt'
```

若任一任务为 `MISSING`，不要继续，按 `docs/05_常见错误与故障排查.md` 处理。

---

## 步骤 5 数据预检查（只读）

```idl
r = sdSceneInspect('D:\aaaJZ\GF2_PMS1_E108.0_N21.7_20250402_L1A14547899001', /verbose)
print, 'valid    = ', r['valid']
print, 'errors   = ', r['errors']
print, 'warnings = ', r['warnings']
print, 'scene id = ', r['scene_id_base']
print, 'PAN      = ', r['pan_fn']
print, 'MSS      = ', r['mss_fn']
print, 'PAN size = ', r['pan_ns'], r['pan_nl'], r['pan_nb'], r['pan_dt']
print, 'MSS size = ', r['mss_ns'], r['mss_nl'], r['mss_nb'], r['mss_dt']
print, 'PAN coef = ', r['pan_abscoef']
print, 'MSS coef = ', r['mss_abscoef']
print, 'band src = ', r['band_source'], ' verified=', r['band_meta_verified']
```

**必须满足**：

- `valid = 1`
- `errors` 为空
- `pan_ns=29200, pan_nl=27680, pan_nb=1`
- `mss_ns=7300, mss_nl=6920, mss_nb=4`
- `pan_abscoef` 1 个值，`mss_abscoef` 4 个值

本景会稳定出现：

```text
warnings = BAND_WAVELENGTH_UNVERIFIED|BAND_ORDER_UNVERIFIED
band_source = （空）  band_meta_verified = 0
```

这是**预期结果**：本景 XML 没有波段名称/中心波长。它不阻止正射、定标、融合，但会让 QUAC 明确停止（`QUAC_WAVELENGTH_UNVERIFIED`），NDVI 因没有反射率被标记 `SKIPPED`。进入步骤 6 前，必须先按 `docs/02` 第 3 节在 ENVI 5.6 中核实波段顺序，并填写配置中的 `band_metadata_confirmed`、`band_wavelength_nm`、`red_band`、`nir_band`。

出现其它 `warnings` 时记录到测试表（例如 `MSS_BANDS_FROM_XML`）。

---

## 步骤 6 正式处理第一景

在 IDL 控制台执行（单行命令）：

```idl
sdMain, 'D:\aaaJZ\GF2_PMS1_E108.0_N21.7_20250402_L1A14547899001', $
        root    = 'D:\aaaJZ\Snowy-Dove-Output', $
        tempdir = 'D:\aaaJZ\Snowy-Dove-Temp', /verbose
```

若使用配置文件：

```idl
sdMain, 'D:\aaaJZ\GF2_PMS1_E108.0_N21.7_20250402_L1A14547899001', $
        config = 'H:\GF-IDL\config\sd3_config.json', /verbose
```

> 第一次运行时，配置里的 `band_metadata_confirmed` 必须是 `false`，除非你已在 ENVI 5.6 中人工核实并填写了四波段波长与 Red/NIR 序号。未确认时程序会在 QUAC/NDVI 阶段输出 `QUAC_WAVELENGTH_UNVERIFIED` / `NDVI_BAND_ORDER_UNVERIFIED`，这是**保护性停止**，不是程序缺陷。

> 定标阶段会执行，但 `state.json` 会明确写入 `calibration_verified = 0` 与 `calibration_note`：**XML 系数解析成功 ≠ 定标公式/单位/偏移已权威验证**。在拿到官方说明前，辐射亮度、QUAC 反射率与 NDVI 只能作为流程验证成果，不能用于定量结论。

执行顺序（固定）：

```text
输入检查
  -> PAN/MSS 分别 RPC 正射
  -> PAN/MSS 分别辐射定标（强制，XML AbsCeof）
  -> MSS QUAC（失败不中断，记 PARTIAL）
  -> PAN/MSS GS 融合（失败转 AWAITING_DECISION）
  -> 由 MSS 反射率计算 NDVI
  -> 三份 GeoTIFF 导出（保留 ENVI 原始成果）
```

---

## 步骤 7 查看运行进度

### 7.1 控制台

带 `/verbose` 时，控制台会实时打印每个阶段：

```text
2026-... INFO  orthorectification done
2026-... INFO  radiance calibration done (gains 0.1884,0.1374,0.1784,0.1723,0.1894)
2026-... INFO  MSS QUAC done
2026-... INFO  GS fusion done
2026-... INFO  NDVI done ...
```

`WARN` / `ERROR` 无需 `/verbose` 也会打印。

### 7.2 日志文件

| 日志 | 路径 |
|---|---|
| 会话日志 | `D:\aaaJZ\Snowy-Dove-Output\07_Logs\session_<时间>.log` |
| 单景日志 | `D:\aaaJZ\Snowy-Dove-Output\GF2_PMS1_20250402\07_Logs\GF2_PMS1_20250402.log` |

单景日志包含每个阶段的开始、完成、失败原因。

### 7.3 状态文件

每景根目录的 `state.json` 实时更新，可用记事本打开查看：

```json
{
  "scene_id": "GF2_PMS1_20250402",
  "input_source": "D:\\aaaJZ\\GF2_PMS1_...",
  "satellite": "GF2",
  "sensor": "PMS1",
  "acquisition_date": "20250402",
  "overall_status": "DONE",
  "calibration_status": "SUCCESS",
  "ortho_status": "SUCCESS",
  "fusion_status": "SUCCESS",
  "fusion_algorithm": "GS",
  "quac_status": "SUCCESS",
  "ndvi_status": "SUCCESS",
  "export_status": "SUCCESS",
  "last_completed_stage": "export",
  "calibration_source": "XML_ABSCOEF_UNVERIFIED",
  "calibration_verified": 0,
  "calibration_formula": "L = DN * AbsCeof (offset = 0)",
  "calibration_note": "XML AbsCeof parsed successfully, but the formula, physical unit and zero offset are NOT authoritatively verified ...",
  "band_source": "USER_CONFIRMED_CONFIG",
  "band_meta_verified": 1,
  "brovey_approved": 0,
  "brovey_approved_time": "",
  "brovey_scene": "",
  "brovey_algorithm": "",
  "brovey_reason": "",
  "decision_reason": "",
  "attempts": 1,
  "errors": "",
  "outputs": "...|...",
  "updated_time": "..."
}
```

状态取值：

| 状态 | 含义 |
|---|---|
| `PENDING` | 尚未开始 |
| `PROCESSING` | 正在执行（若程序中断会停留在此） |
| `SUCCESS` | 该阶段成功（融合阶段表示 GS 成功） |
| `GS_FAILED` | GS 融合失败，等待人工决定（fusion） |
| `BROVEY_APPROVED` | 已记录人工批准，即将执行 Brovey（fusion） |
| `BROVEY_SUCCESS` | Brovey 执行成功（fusion） |
| `BROVEY_FAILED` | 人工批准后 Brovey 仍失败（fusion） |
| `FAILED` | 该阶段失败 |
| `SKIPPED` | 该阶段被跳过（仅 NDVI：反射率不可用） |
| `PARTIAL` | 部分成果可用（仅 overall） |
| `AWAITING_DECISION` | 需要人工决定（仅 overall） |
| `DONE` | 所有必需成果已生成并通过检查（仅 overall；GS 或已批准的 Brovey 均可） |

> `calibration_verified=0` 是**正常且必须显示**的字段：它表示 XML 系数已解析，但定标公式/单位/偏移尚未权威验证。`DONE` 只代表流程与文件检查通过，不代表定标已被权威确认。
>
> 只有 `band_meta_verified=1` 时，QUAC/NDVI 才会执行；该字段来源记录在 `band_source`（`XML` 或 `USER_CONFIRMED_CONFIG`）。

> `DONE` 的判定包含：正射、定标、QUAC、反射率、融合、NDVI 的 `.dat`、三份 `.tif` 均存在且非空，且每个 `.dat` 都有头文件。

---

## 步骤 8 查看输出目录

```text
D:\aaaJZ\Snowy-Dove-Output\
  07_Logs\
    session_<时间>.log
  GF2_PMS1_20250402\
    00_Metadata\
      scene_meta.json
      GF2_PMS1_...-PAN1.xml
      GF2_PMS1_...-MSS1.xml
      GF2_PMS1_....xml
      ...-PAN1.rpb
      ...-MSS1.rpb
    01_Radiance\
      PAN_RADIANCE.dat / .hdr
      MSS_RADIANCE.dat / .hdr
    02_Orthorectified\
      PAN_ORTHO.dat / .hdr
      MSS_ORTHO.dat / .hdr
    03_Reflectance\
      MSS_QUAC_UInt16.dat / .hdr
      MSS_Reflectance_Float32.dat / .hdr
      MSS_Reflectance_Float32.tif
    04_Fusion\
      FUSED_1M.dat / .hdr
      FUSED_1M.tif
    05_NDVI\
      NDVI.dat / .hdr
      NDVI.tif
    06_QC\
      quality.json
      quality_report.md
    07_Logs\
      GF2_PMS1_20250402.log
    state.json
    quality.json
```

---

## 步骤 9 查看质量报告

打开：

- `06_QC\quality_report.md`（人读）
- `06_QC\quality.json` / 场景根 `quality.json`（机读）

报告包含：总体状态、各阶段状态、处理起止时间、耗时、定标来源、成果文件与大小、失败原因、是否需要人工处理。

几何精度、辐射精度、融合精度在 Alpha 中一律标记 `NOT_TESTED`，必须人工验收（见 `docs/04_成果检查与人工验收.md`）。

---

## 步骤 10 处理 GS 融合失败

GS 失败时程序**不会**自动改用 Brovey，而是：

1. `state.json` 中：

   ```text
   fusion_status   = FAILED
   overall_status  = AWAITING_DECISION
   decision_reason = GS_FAILED
   errors          = fusion: <错误原文>
   ```

2. 场景进入待决队列：

   ```text
   D:\aaaJZ\Snowy-Dove-Output\decision_queue.txt
   ```

3. 该景的其它已完成成果（正射、定标、QUAC、反射率、NDVI）**全部保留**。
4. 批处理继续处理下一景，不受影响。

### 10.1 人工决定前先排查

按 `docs/05_常见错误与故障排查.md` 中的 “GS 挂起/失败” 检查：

- PAN 与 MSS 是否都已正射且网格一致；
- 可用内存是否足够；
- ENVI 中 `GramSchmidtPanSharpening` 任务是否可单独运行；
- 融合参数 `SENSOR` 是否为 `gf2-pms1`。

### 10.2 用户明确批准后重试

**只重试 GS（保留其它阶段成果）**：

```idl
sdMain, 'D:\aaaJZ\GF2_PMS1_E108.0_N21.7_20250402_L1A14547899001', $
        root    = 'D:\aaaJZ\Snowy-Dove-Output', $
        tempdir = 'D:\aaaJZ\Snowy-Dove-Temp', $
        /retry_awaiting, /verbose
```

**批准使用 Brovey 备选融合（必须指定具体场景号）**：

```idl
sdMain, 'D:\aaaJZ\GF2_PMS1_E108.0_N21.7_20250402_L1A14547899001', $
        root    = 'D:\aaaJZ\Snowy-Dove-Output', $
        tempdir = 'D:\aaaJZ\Snowy-Dove-Temp', $
        /retry_awaiting, $
        approve_brovey_scene = 'GF2_PMS1_20250402', $
        brovey_reason = '人工确认：PAN/MSS 网格一致，GS 多次失败，同意使用 Brovey', $
        /verbose
```

说明：

- 程序**没有**全局自动 Brovey 开关。旧的 `/allow_brovey` 与配置项 `allow_brovey` 会被忽略并打印警告。
- 批准必须精确匹配场景号（`state.json` 的 `scene_id` 或 `scene_id_base`）。批处理中**不会**因为某一景被批准，就对所有 GS 失败景执行 Brovey。
- 执行 Brovey 之前，程序先把批准记录写入该景 `state.json`：
  `brovey_approved=1`、`brovey_approved_time`、`brovey_scene`、`brovey_algorithm='BROVEY'`、`brovey_reason`，并把 `fusion_status` 置为 `BROVEY_APPROVED`；随后才运行 Brovey。
- Brovey 成功：`fusion_status=BROVEY_SUCCESS`、`fusion_algorithm=BROVEY`、`decision_reason=GS_FAILED_BROVEY_APPROVED_USED`。
- Brovey 失败：`fusion_status=BROVEY_FAILED`，仍为 `AWAITING_DECISION`，需再次人工决定。
- Brovey 结果同样是**辐射亮度基准**，不能当作地表反射率用于定量反演。
- 若只写了批准参数而没有 `/retry_awaiting`，已处于 `AWAITING_DECISION` 的景仍只会入队，不会重跑。

---

## 步骤 11 重新运行失败任务

### 11.1 直接重跑（推荐）

再次执行步骤 6 的 `sdMain` 命令即可。程序会：

- `SUCCESS` 且成果存在 → 跳过；
- `FAILED` / `PARTIAL` / `PROCESSING` → 从该阶段继续；
- `DONE` 且成果校验通过 → 整景跳过；
- `AWAITING_DECISION` → 默认只入队，需加 `/retry_awaiting` 才重跑。

### 11.2 全量重跑（第一景测试期间慎用）

```idl
sdMain, input, root=..., tempdir=..., /overwrite
```

`/overwrite` 会把该景所有阶段重置为 `PENDING` 并重新执行，可能覆盖已有成功成果。

> **第一景测试期间不得随意使用 `/overwrite`。** 只有在明确要丢弃该景现有成果、且已确认磁盘空间足够时才使用。若只是想重算某个失败阶段，请用 11.1 或 11.3 的安全做法。

### 11.3 只重算某一阶段（安全做法）

程序本身会根据“阶段状态 + 真实文件”自动补算，**通常不需要手工删除成果**。确需重算某阶段时，先把旧成果**移动到隔离目录**（不要直接删除），再重跑：

```idl
;以重算融合为例：先备份，不删除
fusedDir = 'D:\aaaJZ\Snowy-Dove-Output\GF2_PMS1_20250402\04_Fusion'
quarantine = 'D:\aaaJZ\Snowy-Dove-Output\_quarantine\GF2_PMS1_20250402\04_Fusion'
if ~FILE_TEST(quarantine, /DIRECTORY) then FILE_MKDIR, quarantine
foreach f, FILE_SEARCH(FILEPATH('*', ROOT_DIR=fusedDir)) do begin
  FILE_MOVE, f, FILEPATH(FILE_BASENAME(f), ROOT_DIR=quarantine)
endforeach
sdMain, input, root=..., tempdir=...
```

程序发现 `fusion_status=SUCCESS/BROVEY_SUCCESS` 但融合文件不存在，会重跑融合阶段；其它阶段成果保持不变。

> 不要用 `FILE_DELETE` 直接删除成果来触发重算。第一景测试期间更不要批量删除输出目录。
>
> 不要手动把 `state.json` 改成 `SUCCESS` 而不生成成果：`DONE` 校验会失败，且后续断点判断会混乱。

---

## 步骤 12 断点续跑

### 12.1 直接再次运行

处理中断（断电、Ctrl+C、内存错误）后，重新按步骤 2–3 编译，再执行步骤 6 的 `sdMain` 即可。

- `PROCESSING` 状态的阶段会重新执行；
- 已 `SUCCESS` 且成果通过的阶段跳过；
- 不会删除任何已存在的成果目录；
- 不会删除原始数据。

### 12.2 场景目录重名

同一景若换了输入路径（例如先解压目录、后 tar.gz），程序视为不同输入，会在输出根下创建 `GF2_PMS1_20250402_02`，不会覆盖已有成果。

同一输入路径再次运行则复用原目录（读取 `state.json` 的 `input_source` 判断归属）。

### 12.3 临时文件清理

默认**不删除**任何中间成果。仅当显式加 `/cleantemp` 时，才会删除由 tar.gz 解压出的临时目录：

```idl
sdMain, 'D:\aaaJZ\scenes\sceneA.tar.gz', root=..., tempdir=..., /cleantemp
```

该清理只发生在该景处理完成后，不影响输出成果。

---

## 步骤 13 多景批处理

### 13.1 目录内多个 tar.gz

```idl
sdMain, 'D:\aaaJZ\scenes', $
        root    = 'D:\aaaJZ\Snowy-Dove-Output', $
        tempdir = 'D:\aaaJZ\Snowy-Dove-Temp', /verbose
```

`sdMain` 会扫描目录内所有 `*.tar.gz`，逐景串行处理。

### 13.2 目录内是已解压单景

```idl
sdMain, 'D:\aaaJZ\GF2_PMS1_E108.0_N21.7_20250402_L1A14547899001', ...
```

### 13.3 直接调用批处理

```idl
inputs = ['D:\aaaJZ\sceneA.tar.gz', 'D:\aaaJZ\sceneB.tar.gz']
sdBatchManager, inputs, root='D:\aaaJZ\Snowy-Dove-Output', $
                tempdir='D:\aaaJZ\Snowy-Dove-Temp', /verbose
```

每景独立目录、独立日志、独立 `state.json`、独立质量报告；单景失败不影响后续景。

---

## 步骤 14 运行结束后

1. 确认控制台最后一行为 `THANKS FOR USING`。
2. 打开 `decision_queue.txt`，确认是否有待决景。
3. 打开各景 `06_QC\quality_report.md`，记录总体状态。
4. 按 `docs/04_成果检查与人工验收.md` 检查成果，并填写 `docs/06_第一景人工测试记录表.md`。

---

## 附：参数速查

```idl
sdMain, input                ; 单景目录 / 单 tar.gz / 含 tar.gz 的目录
       [, DEM=dem]           ; DEM 路径（默认 ENVI GMTED2010.jp2）
       [, ROOT=root]         ; 输出根目录
       [, TEMPDIR=temp]      ; 临时目录
       [, /RESUME]           ; 兼容关键字（续跑本来就是默认行为）
       [, /OVERWRITE]        ; 全量重跑
       [, /CLEANTEMP]        ; 处理后删除 tar.gz 解压目录
       [, /RETRY_AWAITING]   ; 重跑 AWAITING_DECISION 景
       [, APPROVE_BROVEY_SCENE='GF2_PMS1_20250402'] ; 仅批准指定场景使用 Brovey
       [, BROVEY_REASON='...'] ; 写入 state 的人工决策原因
       [, /VERBOSE]          ; 控制台输出 INFO 级日志
       [, CONFIG=json]       ; 读取 config\sd3_config.json
```

> `/ALLOW_BROVEY` 已废弃且被忽略；Brovey 只能按场景号显式批准。
