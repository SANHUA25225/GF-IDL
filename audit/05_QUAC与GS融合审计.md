# 05 QUAC 与 GS 融合审计

---

## 1. QUAC 的实际输入与输出

### 1.1 输入是融合影像（确定）

```idl
; sdProcessor_PMS.pro:42-48
if sdstruct.flag_quac or sdstruct.flag_quacdivide then begin
  fns = sdValidTempFilename(/IO, /TWO)
  sdPanSharpen, fns[0], fns[1], fns[2]     ; pan, ms → 临时文件 fns[2]
endif else begin
  ...
  sdPanSharpen, fns[0], fns[1], sdstruct.outputfn
endelse
```

```idl
; sdCommonProcess.pro:9-16
if sdstruct.flag_quac then begin
  if sdstruct.flag_quacdivide then begin
    fns = sdValidTempFilename(/IO)          ; [最后一个可读, 第一个不存在]
    sdQUAC, fns[0], fns[1]                  ; 输入 = 融合结果
  endif else begin
    sdQUAC, sdValidTempFilename(/READABLE), sdstruct.outputfn
  endelse
endif
```

`sdValidTempFilename(/READABLE)`（sdValidTempFilename.pro:38）返回
`sdstruct.tempfiles[rid[-1]]`，即**最后写入的可读文件**，此时就是融合输出。

**结论：QUAC 处理的是 1m 融合影像（4 波段），不是 4m MSS。**

### 1.3 3.0 决策

| 项目 | 决策 |
|---|---|
| 输入 | 改为 **MSS 辐射亮度**（定标后、正射后） |
| 执行 | 必须执行；整景为**优先测试方案**，不保证成功 |
| 输出 | 独立保存 `<景名>_MSS_REFL` |
| 失败影响 | **不影响融合支线**；本景标记 `PARTIAL`/`FAILED`，不得标记全部完成 |
| 分块 | 整景失败后再研究；分块必须共享统一场景级参数，禁止各块独立估算后拼接 |

### 1.2 为什么这样设计

若不做 QUAC（`/q` 未开），融合结果直接写入 `outputfn`；
若做 QUAC，融合先写临时文件，再由 QUAC 输出 `outputfn`——**融合的辐射亮度版本不会保留**。

---

## 2. sdQUAC 内部行为

```idl
; sdQUAC.pro:12-26
sdLog, 'QUAC [I]: ', fileIn
sdAddMetadata, fileIn, 'wavelength = {...}'        ; 追加到输入 hdr
sdAddMetadata, fileIn, 'wavelength units = Nanometers'
raster                 = e.OpenRaster(fileIn)
Task                   = ENVITASK('QUAC')
Task.INPUT_RASTER      = raster
Task.OUTPUT_RASTER_URI = fileOut
Task.Execute
Task.OUTPUT_RASTER.Close
raster.Close
sdLog, 'QUAC [O]: ', fileOut
```

| 检查项 | 结果 |
|---|---|
| 是否修改输入文件 | ✅ 修改输入 `.hdr`（追加两行） |
| 是否幂等 | ❌ 每次调用都会追加，重复运行会产生重复 `wavelength` 行 |
| 是否捕获异常 | ❌ 无 CATCH |
| 失败时是否误报成功 | ❌ 不会（`Task.Execute` 抛错后不会走到 `[O]`） |
| 是否有质量检查 | ❌ 无（不检查输出是否存在、波段数、值域） |

### 2.1 失败传播链

```
Task.Execute 抛错
  → sdQUAC 无 CATCH
  → sdCommonProcess 无 CATCH
  → sdProcessor_PMS 无 CATCH
  → sdMain ON_ERROR,2（sdMain.pro:187）
  → 整个 sdMain 终止
  → sdDelTempFiles 不执行
```

后果：
- 不导出 TIFF、不建金字塔；
- 临时文件与解压目录残留（可占满系统盘）；
- 多景批次中，后续所有景都不处理。

### 2.2 输出类型与缩放

| 项目 | 现状 |
|---|---|
| QUAC 输出 | ENVI QUAC 任务输出反射率栅格（通常 ×10000 存储） |
| 是否显式设置数据类型 | ❌ 未设置，由 ENVITask 默认决定 |
| 缩放方式 | `/scale` → `sdQUACDivide` 调用 `sd_radcal.exe` 乘 0.0001 |
| 缩放实现 | sdQUACDivide.pro:16-26，外部 exe，**无返回码检查** |
| 风险 | 该 exe 在本地历史运行中出现过 0xC0000005 访问冲突；失败仍记 `[O]` |

**确定缺陷 C-05**：`sdQUACDivide.pro:26-28` 只执行 SPAWN，不检查退出码、
不检查输出文件是否生成，随后直接写 `[O]` 日志——**异常会被误报为成功**。

`sdNDVIGenerate.pro:22-23` 存在完全相同的问题。

---

## 3. GS 融合审计

### 3.1 当前是否实现 GS

**没有。** `sdPanSharpen.pro` 全文无 Gram-Schmidt 相关调用。

### 3.1.1 ENVI 5.6 GS 任务静态核对（未执行）

从 `ENVI56\resource\templates\tasks\GramSchmidtPanSharpening.task` 读取：

| 项目 | 值 |
|---|---|
| 任务名 | `GramSchmidtPanSharpening` |
| routine | `PanSharpGSS` |
| 必需输入 | `INPUT_LOW_RESOLUTION_RASTER`、`INPUT_HIGH_RESOLUTION_RASTER` |
| 可选输入 | `SENSOR`（小写字符串）、`RESAMPLING`（默认 Bilinear）、`OUTPUT_RASTER_URI` |
| 输出 | `OUTPUT_RASTER` |

`SENSOR` 可用值来自 `resource\filterfuncs`：`gf2-pms1`、`gf2-pms2`、`gf2_pms1_mss`、`gf2_pms2_mss`。

**注意**：
1. 任务能创建**不等于**能执行成功；
2. 必须用小型示例影像实测；
3. 不得静默回退 Brovey；
4. 质量报告在实测前不得标记"GS 成功"。

`sdPanSharpen.pro:40-45` 注释原文：

```
;custom Brovey fusion with plain file I/O.
;ENVI Raster::GetData with ROWS/COLUMNS subset may hang
;for large rasters on some systems, and ENVI_GS_SHARPEN_DOIT
;and the GramSchmidt ENVITask hang as well, so neither is used.
```

即：**ENVI GS 两条实现路径都被明确禁用**，改用内联 Brovey。

### 3.2 当前两条融合路径

| 路径 | 触发条件 | 实现 | 失败处理（3.0） |
|---|---|---|---|
| GS | 优先 | `GramSchmidtPanSharpening`（待实测） | 进入 `AWAITING_DECISION` |
| Brovey | **仅人工批准后** | 内联 IDL | 失败即本景失败 |
| Python GDAL | 可选 | `external/pysharpen.py` | 不建议作为生产主路径 |

### 3.3 Python 路径的问题

```idl
; sdPanSharpen.pro:27-35
SPAWN, strCLI, msg, err, /HIDE
if msg eq '-1' or err eq '-1' then goto, enviSharpen
```

| 问题 | 说明 |
|---|---|
| 失败判定脆弱 | 只认字符串 `'-1'`；Python 抛异常、退出码非 0、文件未生成但 stdout 正常时，会被判为成功 |
| 脚本未入库 | `external/pysharpen.py` 不在仓库，无法审计其算法与输出格式 |
| 无输出校验 | 不检查 `fileOut` 是否存在、波段数是否正确 |
| 同样问题 | `sdRPCWarp.pro:30` 的 Python 判定完全一致 |

### 3.4 Brovey 实现细节

| 项目 | 实现 | 位置 |
|---|---|---|
| 读 MSS | 整幅读入 `FLTARR(nsMS, nlMS, nbMS)` | :57-63 |
| PAN 读取 | 按行块 1024 行顺序读 | :71-96 |
| 上采样 | `CONGRID(..., nsPan, nr, /INTERP)` 双线性 | :85-86 |
| 分母 | `sumb = TOTAL(upall, 2)`（各波段之和） | :88 |
| 公式 | `out_k = MS_k × PAN / sumb` | :93 |
| 输出格式 | float32、BIL | :119-127 |
| 地理参考 | 从 PAN 的 `.hdr` 复制 `map info`、`coordinate system string` | :101-116 |
| 波段数 | `nbMS`（MSS 波段数） | :122 |

**公式含义**：把 PAN 的亮度按各波段占"多光谱总和"的比例分配，
属于典型 Brovey，**不是 GS**。

### 3.5 Brovey 的风险

| 编号 | 风险 | 说明 |
|---|---|---|
| D-02 | 内存 | MSS 全图 float 约 1.17GB（8690×8453×4×4B）；更大景会线性增长 |
| D-03 | 行对齐 | `fnl = nlPan/nlMS` 假设整数比例；非整数比会半像元错位 |
| D-04 | 列方向 | 直接 CONGRID 到 `nsPan`；若 ns/nl 比例不同会几何变形 |
| D-05 | 地理参考 | 只复制两行，可能缺少 datum/units/projection 等 |
| D-06 | 量纲 | 若输入 MSS 是反射率而 PAN 是辐射亮度，结果量纲错误 |
| D-07 | 类型 | 输出 float32；QUAC/NDVI 是否接受需实测 |

### 3.6 PAN/MSS 配准

- 两者分别用同一个 DEM 做 RPC 正射，但**代码没有把二者重采样到同一网格**；
- 融合以 PAN 的尺寸为目标，MSS 用 CONGRIID 拉伸；
- 若两景正射输出的范围/分辨率/像素对齐不一致，Brovey 会引入配准误差。

**结论 B-06：配准精度无法由代码保证，必须实景验证。**

---

## 4. 与 3.0 需求的对照

| 3.0 要求 | 当前 | 差距 |
|---|---|---|
| MSS 独立 QUAC，必须执行 | ❌ | QUAC 在融合影像上 |
| GS 融合 | ❌ | 仅 Brovey；3.0 需新增 GS |
| GS 失败后暂停询问 | ❌ | 3.0 采用持久化状态机，非静默回退 |
| 独立保存 1m 融合 | ⚠️ | 有融合，但与 QUAC 输出共用 `outputfn`，QUAC 时融合辐射亮度被丢弃 |
| 独立保存 MSS 反射率 | ❌ | 无 |
| 保留中间成果 | ❌ | 临时文件全删 |

---

## 5. 结论

1. **QUAC 当前处理对象 = 融合影像**，不是 MSS，确定。
2. **GS 完全未实现**，当前是 Brovey，确定。
3. **不存在"GS 失败暂停"机制**，确定。
4. **QUAC 失败无捕获**，会中止整批，确定（历史运行已复现）。
5. **缩放与 NDVI 依赖外部 exe 且不校验结果**，存在误报成功，确定。
6. 融合的地理参考完整性、配准精度、BigTIFF 兼容性，必须实景验证。
