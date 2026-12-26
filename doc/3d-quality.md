# 5.6 设备能力、可选画质与兼容检查

5.6 只增加可选能力，不改变默认路径。`scene.quality = null` 时继续沿用原有三维提交、阴影、天空、泛光与局部光逻辑；未启用 `hxmaker_3d_profile` 的构建也不新增 GPU 计时探测。配置只限制调用方已经开启的效果，后端不会修改或复制 `Environment3D`、灯光、材质和模型，实时切换后可以恢复原请求。

## 设备能力快照

[DeviceCapabilities3D](../src/hx/render3d/DeviceCapabilities3D.hx) 是不依赖 GL 的只读类型，由渲染后端在设备建立时探测一次并写入 `scene.stats.device`。`Hxmaker.setScene3D(null)` 解绑、上下文丢失或后端暂停时随统计重置失效；重新挂接或上下文恢复后在新的设备上重新探测。

| 字段 | 含义 |
| --- | --- |
| `textureSlots` | 可用片段纹理槽数，阴影至少需要 5 个，多纹理合批需要 4 个 |
| `vertexUniformVectors` | 顶点 uniform 向量数，用于估算 GPU 蒙皮关节上限 |
| `maxTextureSize` / `maxCubeMapSize` / `maxRenderbufferSize` | 二维纹理、立方体贴图和渲染缓冲上限 |
| `maxShadowSize` | 阴影目标可用上限，取纹理与渲染缓冲上限并限制在 4096 以内 |
| `maxVertexAttribs` | 顶点属性数量上限 |
| `vao` / `instancing` / `uintIndices` / `multiTexture` | 顶点数组对象、硬件实例化、32 位索引与多纹理提交能力 |
| `gpuTimerCompiled` / `gpuTimerSupported` | 构建是否包含性能宏，以及设备是否提供可用 GPU 计时扩展 |
| `recommended` | 只按上述能力保守估算的推荐档位，不读取 UA，也不会自动切换 |
| `warning` | 探测阶段方法缺失或异常时的单条说明 |

推荐档位规则：纹理槽至少 16、顶点 uniform 至少 256、纹理上限至少 4096、阴影上限至少 1024，且具备 VAO、实例化和 32 位索引时推荐 `high`；纹理槽至少 8、uniform 至少 128、纹理上限至少 2048、阴影上限至少 512 且具备实例化时推荐 `medium`；其余推荐 `low`。实际路径可能因着色器编译失败、纹理槽不足、效果目标不完整或硬件实例绘制异常而再次降级，以 `scene.stats` 和 `scene.stats.effectWarning` 为准。

GPU 计时状态由 `scene.stats.gpuTimerState` 与 `DeviceCapabilities3D.gpuTimerStateWith()` 给出，取值为：

- `uncompiled`：构建未启用 `hxmaker_3d_profile`，未探测扩展。
- `unavailable`：已启用性能宏，但设备缺少扩展或运行期查询失败。
- `disabled`：扩展可用，但当前场景通过 `profile.gpuEnabled = false` 关闭了计时。
- `available`：扩展可用且当前开启，具体样本仍可能因未返回而为空。

`getParameter` 是直绘必需接口：适配层缺少它，或无法读取有效的深度位数时，后端抛出错误并暂停三维提交，二维界面继续绘制，`scene.stats.lastError` 记录原因，不能视为仍可正常直绘。其余可选扩展或方法缺失时，相关能力按保守值关闭并在能力字段与统计中体现；缺少 `getExtension`、扩展查询抛出异常或底层能力枚举取值异常触发回退时同时记录 `warning`，设备探测不会误报为完整。VAO 与实例化按创建、绑定、删除及 drawArraysInstanced、drawElementsInstanced、vertexAttribDivisor 的完整方法集探测（含 OES/ANGLE 变体），缺少任一所需方法时不启用对应路径，避免在布局、绑定或绘制阶段中断整个渲染。原生目标直接使用类型化 GL 调用，WebGL 适配层只在设备探测或低频操作中检查可选方法，上下文丢失检查不在渲染热路径重复反射或分配数组。渲染与效果异常继续走已有的 `lastError` 与 `effectWarning` 捕获，普通渲染路径不新增逐帧 GL 查询。

## 可选画质

```haxe
import hx.render3d.SceneQuality3D;

scene.quality = SceneQuality3D.low();     // 关闭阴影、泛光、局部光与 IBL，法线上限 256
scene.quality = SceneQuality3D.medium();  // 阴影上限 512，局部光至多 1，关闭泛光；法线上限 1024，IBL 宽度上限 128
scene.quality = SceneQuality3D.high();    // 保留全部请求
scene.quality = SceneQuality3D.auto();    // 按设备推荐档保守生效

var custom:SceneQuality3D = SceneQuality3D.auto();
custom.allowBloom = true;                  // 仍受调用方 bloomStrength 与推荐档共同限制
custom.maxLocalLights = 0;
custom.maxShadowSize = 256;
scene.quality = custom;
scene.requestRender();                     // 手动重绘场景在修改字段后请求重绘
```

- `tier` 切换到不同档位会重置阴影、泛光、局部光以及 6.2 的 `allowNormalMaps`、`maxNormalTextureSize`、`allowIBL`、`maxIBLSize` 为该档默认值，之后可继续单独修改。低档法线保留但上限 256、IBL 与探针关闭、`allowOutlines = false`；中档法线上限 1024、IBL 图集宽度上限 128、允许描边；高档/默认档不额外限制。6.3 扩展材质（Toon/Rim/顶点色/Lightmap/自定义 Shader）不受低档强制关闭，仅描边可被画质关闭并记录 `outlineWarning`。
- `maxShadowSize = 0` 与 `maxLocalLights < 0` 表示不额外限制。实际阴影边长还会被 `sun.shadowResolution`、画质上限和设备 `maxShadowSize` 共同截断；实际局部光数量还会被 `environment.lights.length` 与 `Environment3D.MAX_LOCAL_LIGHTS` 截断。
- 自动档先取 `device.recommended` 的档位上限，再叠加配置对象上的自定义上限。设备能力尚未建立时保守按低档处理，重新挂接后会恢复。
- 后端每帧只把有效结果解析到标量字段，不创建数组或对象，不逐物件判断画质。关闭阴影时释放阴影目标且不传主光视锥给队列；关闭泛光时释放泛光目标；关闭局部光时不编译或使用局部光程序，并把打包数量设为 0。切回高档后按原请求重新分配和提交。6.1 动态云层同样按生效档位限制：低档关闭、中档至多低档、高档或默认档尊重 `Sky3D.clouds` 请求，自动档跟随设备推荐档；详见 [6.1 扩展天空](3d-lighting.md#61-扩展天空混合程序化日月与动态云)。6.2 的法线贴图、环境 IBL 与反射探针只限制调用方已开启的效果，关闭或超限时回退几何法线/原半球环境并写入 `normalWarning`、`iblWarning` 与实际路径字段；详见 [6.2 说明](3d-lighting.md#62-法线贴图环境-ibl-与局部反射探针)。6.3 描边受 `allowOutlines` 约束，扩展着色程序失败、槽位或 UV 不足时只降级该扩展并记录 `customWarning`、`lightmapWarning`、`outlineWarning`、`extensionWarning` 与实际统计。
- `scene.stats` 记录实际生效结果：`requestedQuality`（`default` 或档位字符串）、`effectiveQuality`、`effectiveShadows`、`effectiveShadowSize`、`effectiveLocalLights`、`effectiveBloom` 和 `gpuTimerState`。启用性能宏时，`profile.shadowSize` 与 `profile.localLights` 也记录同样结果。
- 关闭所有已请求的效果也不会新增绘制次数或离屏合成；泛光、阴影等仍使用原有按需目标。

## 性能实验室

[性能实验室说明](../samples/3d/performance/README.md) 已增加画质选择与设备能力面板。可用地址：

- [角色低画质并请求泛光与两盏局部光](http://127.0.0.1:8766/?case=actors&count=30&quality=low&lights=2&bloom=on)
- [预选画质对照](http://127.0.0.1:8766/?case=actors&count=30&scope=quality)
- 支持的 `quality=default|auto|low|medium|high`、`bloom=on|off`、`lights=0|1|2`、`shadow=0|256|512|1024|2048` 与 `scope=quality` 参数。`lights` 是独立的局部光请求，默认仍为一盏，不随泛光开关改变；`shadow` 只改变阴影请求。

“画质对照”固定五个项目：默认、高、中、低、自动。五项使用相同的 30 个角色、相机、渐变天空、1024 阴影请求、`lights=2` 两盏局部光与泛光请求，仅在手动点击“开始采样”后运行。默认和高档通常为阴影 1024、局部光 2、泛光开启；中档为阴影 512、局部光 1、泛光关闭；低档为无阴影、局部光 0、泛光关闭；自动档以设备推荐档为准。报告和基线记录请求档、请求局部光、实际档、实际阴影边长、局部光数量、泛光与设备能力；旧记录缺少画质或局部光字段时按 `default` 和一盏补光兼容显示。默认档在未发生实际降级时保持旧签名，可继续与旧基线比较；出现设备能力或编译失败导致的阴影尺寸、局部光或泛光降级时附加实际路径，避免错误比较。

## 移动端与小游戏检查清单（未上真机，待验证）

以下项目只完成了 HTML5 构建编译与静态检查，未执行功能、性能、浏览器或真机测试。真机、小游戏平台和上下文恢复结果均待人工验证。

1. **构建**
   - [ ] 在示例目录导出目标平台工程，确认 `hxmaker_3d` 与使用的 `hxmaker-openfl` 版本一致，窗口开启深度缓冲。
   - [ ] 关闭 `hxmaker_3d_profile` 直接构建，确认普通构建不增加 GPU 计时扩展查询，`gpuTimerState` 显示 `uncompiled`。
   - [ ] 小游戏构建确认未引用 `window`、`document`、`URLSearchParams` 等 DOM API 的必需路径；`samples/3d/direct` 的查询参数通过无 DOM 保护的辅助类读取，`OrbitPreview` 在 DOM 缺失时退回舞台事件。
2. **输入**
   - [ ] 桌面浏览器：拖拽旋转、滚轮缩放、双击或 R 复位、单击拾取与原有鼠标行为一致。
   - [ ] 移动浏览器：单指拖拽旋转、单指点击拾取、双指缩放；触控期间不触发页面滚动，缩放倍率限制在 0.4～8 倍。
   - [ ] 小游戏/无 DOM：`OrbitPreview` 通过舞台 `TouchEvent` 与 `MouseEvent` 工作，没有 DOM 时不调用浏览器查询 API；观察触控与鼠标事件是否重复或坐标偏移。
   - [ ] 性能实验室开始采样后触控、拖拽和滚轮均被锁定，结束后恢复；页面切后台或上下文丢失时采样中止。
   - [ ] 直绘示例“画质”按钮用鼠标或触控切换默认/自动/低/中/高，右上角宽度不遮挡其他按钮，观察画面和统计可恢复。
3. **降级**
   - [ ] 记录 `scene.stats.device` 各项与推荐档，确认自动档只随设备能力变化，不随 UA 切换。
   - [ ] 在缺少实例化、VAO、32 位索引或计时扩展的设备上确认回退路径计数、`fallbackInstances`、`effectWarning` 与实际绘制一致。
   - [ ] 关闭多个纹理槽或使用不完整帧缓冲时，确认阴影/泛光降级并保留二维界面，三维可重新挂接恢复。
   - [ ] 低、中、高依次实时切换后，阴影目标、泛光目标和局部光数量按要求分配与释放，切回高档时原环境与材质效果恢复，无每帧新建对象或额外 GL 查询。
4. **设备恢复**
   - [ ] `Hxmaker.setScene3D(null)` 解绑后 `scene.stats.device` 为空、设备资源释放，二维界面继续操作；重新挂接后重建快照。
   - [ ] 模拟上下文丢失并恢复：旧句柄不复用，阴影、天空、贴图、实例流与画质结果重建，画质配置仍作用于同一场景。
   - [ ] 采样期间发生上下文丢失会中止未完成项；恢复后检查面板设备能力、GPU 计时状态和实际阴影/局部光/泛光一致。
   - [ ] 连续切换画质与模拟恢复多轮后，驻留资源、上传量与绘制次数回到稳定状态。
