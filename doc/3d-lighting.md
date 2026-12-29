# 第四阶段 · 前向光照、阴影和特效

[主场景示例](../samples/3d/direct/Source/LightingPanel.hx) 使用同一套机器人模型对比三种金属度与粗糙度。默认开启方向光、局部光、柔和阴影、渐变天空和距离雾。泛光与粒子拖尾需手动打开。

引擎默认保留 `scene.environment = null`。没有光照环境时继续使用原来的顶点亮度和基础贴图，顶点缓冲不含法线，也不创建阴影目标或泛光目标。切换光照开关会改变顶点格式，首次启用还需要编译着色程序。比较耗时时请避开模式切换帧。

## 最小接入

```haxe
import hx.light.Environment3D;
import hx.light.PointLight3D;

var env:Environment3D = new Environment3D();
env.sun.direction.setTo(0.82, -1.1, -0.62);
env.sun.shadows = true;
env.sun.shadowResolution = 512;
env.sun.shadowExtent = 10;
env.sun.softShadows = true;
env.skyEnabled = true;
env.fogStart = 9;
env.fogEnd = 23;

var fill:PointLight3D = new PointLight3D(0x69baff, 14, 6);
fill.position.setTo(-3.5, 2.4, 1.6);
env.addLight(fill);
scene.environment = env;
```

- 主方向光的 `direction` 表示世界空间中的光线传播方向。局部光使用世界坐标，最多三盏。给点光源设置非零 `direction` 即可作为聚光灯，`innerAngle` 与 `outerAngle` 是以度为单位的内外半角。
- `ambientColor`、`groundColor` 和 `ambientIntensity` 控制上下半球环境光。`skyTexture` 可使用等距柱状全景纹理，未指定时使用渐变天空。背景在不透明物体之后、半透明物体之前绘制，只填充未被场景遮住的像素。未设置 `Environment3D.ibl` 时环境反射仍采用原半球近似，不从全景纹理计算预过滤反射；可选的 6.2 IBL 资源与局部反射探针见下文。
- `fogEnd > fogStart` 时启用距离雾。`exposure` 控制曝光，`toneMapping` 控制电影色调映射近似。环境、材质和节点参数发生变化时，手动重绘模式需调用 `scene.requestRender()`。

## 材质与 GLB

```haxe
mesh.material.metallic = 0.7;
mesh.material.roughness = 0.28;
mesh.material.emissive = 0xffb453;
mesh.material.emissiveIntensity = 1.2;
mesh.material.receiveShadow = true;
mesh.castShadow = true;
```

光照采用 GGX 微表面分布、Schlick 菲涅耳与几何遮蔽近似。使用近似伽马转换，颜色输出为预乘透明度。内置球体使用平滑径向法线，普通三角形缺少法线时生成面法线。GPU 与 CPU 蒙皮都变换法线，模型缩放通过逆转置处理。

`assets.loadModel("assets/robot.glb", true)` 会额外解码金属度与粗糙度贴图、法线贴图、环境遮蔽贴图和自发光贴图。默认第二个参数为 false，保留原有的基础色贴图加载成本，不额外解码法线或切线上传。材质标量不影响多纹理合批；启用额外表面贴图的材质（含法线）使用单材质路径。材质可用 `normalTexture`、`normalScale` 启用切线空间法线贴图，详见下文 6.2 节。

## 阴影与缓存

主方向光使用一张正交阴影图。设置 `shadowCenter` 和 `shadowExtent` 使光源视锥覆盖角色、接收面及需要投影的物体。扩大区域会降低单位面积的阴影精度。默认使用单点比较，开启 `softShadows` 时使用四次比较过滤。可用 `shadowBias` 缓解表面自遮挡，偏移过大会使阴影离开物体。

主相机和光源共享一次场景遍历、世界矩阵和包围盒计算，独立判断可见性。相机外的物体仍可投影。只有不透明和透明裁剪网格参与投影，半透明网格只接收光照。阴影与主场景复用几何缓冲和合批布局。

投影矩阵、投影物列表、变换版本、骨骼姿态版本和透明裁剪参数均未变化时复用上次阴影图。移动主相机不会单独使固定范围的阴影失效。资源尺寸变化或设备恢复后重新分配。阴影使用 RGBA8 与 16 位深度，512 × 512 约占 1.5 MiB，1024 × 1024 约占 6 MiB，未计驱动开销。

## 泛光和粒子

- `env.bloomStrength > 0` 时在二维 UI 之前复制当前三维颜色，按 `bloomThreshold` 提取亮部，使用四分之一宽高的双缓冲进行模糊，最后一次纵向采样同时加色合成。总计三次额外提交和一次 GPU 内部复制。当前是色调映射后的低动态范围泛光，关闭时释放目标。960 × 640 下估算约 2.64 MiB。
- `scene.particles = new ParticleSystem3D(180)` 绑定固定容量的世界空间粒子池。`emit` 接收位置、速度、颜色、尺寸和秒数。可创建 `new Trail3D(scene.particles, color)`，在每帧更新挂件后调用 `sample(x, y, z)`。瞬移后调用 `reset()`，避免连接跨场景轨迹。
- 每业务帧调用一次 `scene.particles.update(dt)`。普通粒子和拖尾段共用一份动态顶点流，使用加色混合和深度检测，不写入深度。粒子池为空时不提交绘制。

## 统计与成本

`scene.stats.drawCalls` 是三维总提交次数，包含 `mainDrawCalls`、`shadowDrawCalls`、`skyDrawCalls`、`particleDrawCalls`、`bloomDrawCalls`。二维 UI、纹理复制与上传不计入。合批节省量只比较可见网格和主场景绘制次数。`shadowCached` 表示本帧复用阴影，`targetBytes` 估算效果目标显存，`effectWarning` 记录效果降级原因。

在 960 × 640 的三机器人示例里，多纹理模式下地面增加一次主场景绘制，底座和手腕挂件只接收阴影。以下为完整可见且着色程序可用时的预算，实际以页面统计为准。

| 场景 | 主网格 | 阴影 | 天空 | 粒子 | 泛光 | 合计 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 关闭光照和地面 | 9 | 0 | 0 | 0 | 0 | 9 |
| 默认效果，复用阴影 | 10 | 0 | 1 | 0 | 0 | 11 |
| 默认效果，更新阴影 | 10 | 3 | 1 | 0 | 0 | 14 |
| 更新阴影并开启粒子和泛光 | 10 | 3 | 1 | 1 | 3 | 18 |

HTML5 示例支持 `?lighting=off`、`?shadow=off`、`?shadow=hard`、`?particles=on&bloom=on`，可与原有 `batch`、`skin` 和 `quality=default|auto|low|medium|high` 参数组合。移动端优先关闭泛光，使用 512 阴影或关闭阴影，按需启用局部光；也可以用 `SceneQuality3D` 在运行时限制这些效果，详见[5.6 画质与设备能力](3d-quality.md)。绘制次数不能替代目标设备上的 CPU、GPU 帧耗时测量。

## 六面天空盒

可在原有 `Environment3D` 上配置六面 Cubemap。以下变量均为已准备好的 `Texture3D`，顺序为正 X、负 X、正 Y、负 Y、正 Z、负 Z。

```haxe
import hx.material3d.CubeTexture3D;

env.skyCube = new CubeTexture3D(px, nx, py, ny, pz, nz, true);
env.skyEnabled = true;
env.skyRotationY = 30;
env.skyExposure = 1.1;
env.skyTint = 0xffffff;
```

六面必须是同边长、左上角起始的 RGBA8 正方形。最后一个参数开启多级纹理，开启时边长须为二的幂。六面作为一个 GPU 纹理对象参与[显存预算](3d-residency.md)，例如 256 像素边长的六面基础层为 1.5 MiB，加完整多级纹理后约 2 MiB。额外的 CPU 像素副本不包含在该值中。

当 `skyEnabled` 为真时优先使用 `skyCube`，其次为 `skyTexture` 全景，最后使用渐变。旋转角以度为单位，曝光是背景亮度乘数，乘色使用 RGB 整数。这些参数不会改变光源方向、阴影或物理材质反射。天空绘制沿用一个全屏三角形和深度检测，未新增整屏离屏合成。切换背景或旋转时，可按需调用 `scene.requestRender()`。

[实验室天空盒与环境](http://127.0.0.1:8766/?case=sky)提供关闭、渐变和六面天空盒三种背景，支持选择旋转角度、拖拽观察和滚轮缩放。将材质球数量设为 0 可单独观察天空。其他有光照的实验场景也可选择六面天空盒，选择后使用透视相机。切换背景对照时请保持相同的视角和投影。

[六面天空预览](http://127.0.0.1:8765/?sky=cube) 与[旋转预览](http://127.0.0.1:8765/?sky=cube&spin=on) 使用示例生成的六张方向连续的测试图。可通过 `yaw=90` 指定初始角度。示例中的山脊和光盘是贴图图案。

## 6.1 扩展天空：混合、程序化、日月与动态云

`Environment3D.sky` 是可选的高级天空参数，默认 `null`。未设置或所有扩展均关闭时继续走原有的轻量天空 shader、`skyCube > skyTexture > 渐变` 优先级以及旋转、曝光和乘色。扩展天空仍使用原有全屏三角形与深度测试单次提交，核心路径不新增离屏目标或 DrawCall。

```haxe
import hx.light.CloudQuality3D;
import hx.light.Sky3D;

var sky:Sky3D = new Sky3D();
sky.clouds = HIGH;                 // off / low / high，实际受 scene.quality 限制
sky.secondCube = secondCube;       // 与 env.skyCube 同级；第二全景用 secondTexture
sky.blend = 0.5;                   // 0 主天空，1 第二天空，中间值双采样
sky.cloudCoverage = 0.48;          // 0 无云，越大云越多
sky.sunVisible = true;
sky.sunFollowMainLight = true;     // 取主光传播方向的反向
sky.moonVisible = true;
sky.moonDirection.setTo(-0.45, 0.18, -1.0);
env.sky = sky;
sky.cloudOffsetX += dt * 0.018;    // 云偏移由调用方推进
scene.requestRender();
```

- **双天空混合**：主纹理沿用 `env.skyCube` / `env.skyTexture`，第二纹理使用 `sky.secondCube` / `sky.secondTexture`。支持两张 Cubemap 或两张全景同类混合；异类混合不受支持，此时忽略第二纹理，使用主天空并在 `stats.skyWarning` 给出原因。权重 `<= 0` 使用主纹理，`>= 1` 使用第二纹理，两者为同一对象或缺少有效第二纹理时只采样一次；中间权重才使用双采样。轻量路径也按解析后的选中纹理绑定；只有扩展路径真正失败时才回退单层基础天空并释放失败缓存中的纹理引用。程序化天空优先于环境纹理。
- **程序化天空**：`sky.procedural = true` 时使用 `env.skyColor`（天顶）、`env.horizonColor`、`sky.groundColor`（下半球）和低成本渐变；`sky.sunVisible` 控制太阳圆盘与光晕，`sky.sunColor`、`sky.sunRadius`（角半径，度）与 `sky.sunGlow` 可调。
- **太阳与月亮**：均由 `visible` 独立开关；方向为从世界原点指向天体的世界空间单位向量，不随 `skyRotationY` 旋转。设置 `sunFollowMainLight` / `moonFollowMainLight` 为真时取 `env.sun.direction` 的反向。方向为零向量或含非有限值时该天体不绘制，不会产生 NaN；颜色、半径和光晕会做范围限制。
- **动态云层**：`sky.clouds` 为 `off`、`low` 或 `high`，`cloudScale`、`cloudCoverage`（0..1，0 无云，越大云越多，默认 0.48）、`cloudSoftness`（默认 0.28）与 `cloudOffsetX/Y` 控制尺度、云量、柔和度和风向偏移。云使用单遍解析二维噪声平面投影：低档 2 层、高档 3 层并做权重归一化，同一覆盖值在低/高云下云量一致；散列不使用三角函数且中间值保持有界，适合 mediump 精度，避免大常数在低精度下失去小数。云不生成纹理、不使用体积步进；无云档请求、当前档被画质关闭或无提交时不产生云计算。
- **画质约束**：按 `SceneQuality3D` 的生效档位限制，低档关闭云，中档至多低档，高档或默认档尊重请求，自动档按设备推荐档；引擎不修改调用方 `Sky3D` 或 `Environment3D`。
- **统计与降级**：`scene.stats.skyMode`（`gradient`、`procedural`、`cube`、`panorama`、`cubeBlend`、`panoramaBlend` 或关闭时为 null）、`skyBlend`、`skyClouds`、`skyTextureReads`、`skySun`、`skyMoon`、`skyStars`、`skyAtmosphere`、`skyWarning` 记录实际结果；`skyTextureReads` 是着色器每像素纹理采样估算（单层 1、双纹理 2、程序化/渐变 0），不是硬件实际采样次数，也不含云/星空函数内部散列计算。关闭、未提交或重置时清零。扩展着色器按有限功能位缓存并按实际使用声明 uniform，索引与泛光程序分离：无纹理且无云的渐变/程序化不声明旋转参数；P2 只增加程序化天空变体位并避开旧位；打包后最坏情况不超过 16 个片元向量（细节以驱动与真实设备为准）。失败时缓存原因：P2 变体优先尝试同基础天空的 P1 变体，仍失败再回退基础天空；切换天空配置、实际选中纹理、第二张纹理或设备恢复后重试/清理；关闭天空或错误恢复后释放错误/失败缓存对纹理的强引用。多槽 Cubemap/全景独立绑定并恢复各槽位的二维与立方体绑定、原始 `activeTexture`；上传失败恢复原绑定并清除对应绑定缓存，且不登记驻留统计。
- **边界与限制**：混合仅支持同类纹理；程序化天空不叠加环境贴图；P2 为可控星空与有界美术近似大气（不是物理散射模拟）；P3 为有界步进的体积云近似与单采样云影，不是物理流体或体积光散射；6.2 起可从调用方提供的 Cubemap 显式烘焙环境 IBL 与局部反射探针，详见下一节；不做逐帧六面场景捕获。示例驱动云偏移、星相位与体积云风偏移，引擎本身不包含时间、天气或日历逻辑。

示例入口：[程序化天空与高云](http://127.0.0.1:8766/?case=sky&sky=procedural&clouds=high)、[双六面混合 50%](http://127.0.0.1:8766/?case=sky&sky=blend&mix=50)、[天空对照套件](http://127.0.0.1:8766/?case=sky&scope=sky)；直绘示例支持 `?sky=procedural&clouds=high`、`?sky=blend&mix=50` 与 `sun=follow|noon|dusk|off`、`moon=night|follow|off`。程序化/混合未显式指定日月时示例默认使用朝前可见的 `dusk` 与 `night` 预设；`follow` 保持真实主光反向跟随。直绘按钮自动开启的日月在切回原渐变/六面/关闭时会取消，URL 显式指定的预设保留。旧 `sky=gradient|cube|off` 默认仍不叠加日月和云，保留原有场景。另可在混合页使用 `mix=33` 等任意 0..100 权重。以上界面、着色器兼容性、实际帧耗时和移动端表现均待人工在浏览器与真机验证。

### 可控星空与轻量大气近似（6.1 P2）

星空与大气仅在 `sky.procedural = true` 时生效，默认关闭；非程序化天空的请求会被忽略并在 `skyWarning` 说明。两者共享现有单次全屏三角形提交和深度检测，不新增离屏目标或 DrawCall；关闭新效果时沿用 P1 路径及成本，不执行对应分支。

```haxe
var sky:Sky3D = env.sky;
sky.stars = true;                    // 默认 false；强度或密度为 0 时不启用星空 shader
sky.starIntensity = 1.0;             // 0..4
sky.starDensity = 0.55;              // 0..1；0 禁用
sky.starPhase = 0.25;                // 周期 0..1，由调用方推进
sky.starTwinkle = 0.25;              // 0..1 闪烁幅度
sky.atmosphere = true;               // 默认 false；强度为 0 时不启用大气 shader
sky.atmosphereIntensity = 1.0;       // 0..1
sky.atmosphereHaze = 0.35;           // 0..1，雾霾/地平线暖带
sky.atmosphereForward = 0.65;        // 0..1，Mie 风格前向光晕
```

- **星空**：以相机世界射线为锚点，相机平移不产生星点漂移；方位角按 `env.skyRotationY` 旋转。使用有界立体投影 `rayRot.xz / (1 + rayRot.y)` 与稳定低成本散列生成单元星点，避免经线缝、极点奇点、条纹网格和每像素高频 `sin`；含数量阈值、亮度和色温变化、平滑上下沿、低档 2 层/高档 3 层，下半球与地平线渐隐。星点位置由独立散列混合确定，不随密度阈值形成横向窄带，密度或相位变化时既有星位不跳。地平线与白昼/晨昏光照会抑制星点，日月盘和云层会遮挡星空；不修改环境或灯光原值。`starPhase`、`starTwinkle` 由调用方提供并保持有界，示例每帧小幅推进相位。
- **大气近似**：按太阳高度、视线高度、太阳与视线夹角给出天空色近似；包含 Rayleigh 风格的蓝天渐变、低空暖色日落带、Mie 风格前向光晕和低于地平线平滑衰减，并回落到地面色。前向光晕随太阳高度平滑衰减，太阳深处地平线下时趋近于零，避免夜景出现持续亮斑。它是低成本美术近似，不做体积步进、数值积分或逐像素循环。太阳方向复用 `sunFollowMainLight` 反推主光或 `sunDirection`；即使 `sunVisible = false` 也可驱动大气，与显示日轮解耦；P2 下日轮及其光晕在地平线以下隐藏，关闭日轮仍可保留散射；P1 旧外观不变。无效/零向量会安全回退并记录警告，`pow` 底数保持正数，避免除零、反向 `smoothstep` 和 mediump 溢出。
- **画质约束**：按 `SceneQuality3D` 生效档位限制。低档回退 P1（正常画质策略关闭星空和大气，实际档位记录为 `off`，与请求差异保留在面板/报告/签名中，不设置降级警告，因此正常质量对照不会被丢弃）；中档使用低成本变体（星空 2 层、大气简化渐变/前向项），高档及默认档尊重请求，自动档遵循设备推荐有效档；强度/密度为 0 时不走对应 shader。只有实际着色器失败、缺少有效方向等异常才记录警告。示例可在 `?quality=low|medium|high|auto` 组合下观察档位，实际档位写入统计。
- **开销与回退**：只在程序化基础天空上增加有限功能位变体，不使用每帧对象/字符串拼接或额外 draw。P2 变体编译或绘制失败时缓存原因，优先回退可用 P1 变体，仍失败再回退基础天空；切换配置、纹理或设备恢复后清理，GL 状态照常恢复。关闭或重置后实际星空/大气档位归零，不保留视觉效果。`scene.stats.skyStars`、`skyAtmosphere` 为 `off|low|high`，`skyTextureReads` 仍按基础天空模式计算（程序化 0）。
- **示例入口**：性能实验室支持 `?case=sky&sky=night`（默认可见星空、夜空渐变与月亮）、`?case=sky&sky=sunset`（默认可见低角度太阳、暖色日落与散射）、`?case=sky&sky=day`，可组合 `stars=on|off`、`atmosphere=on|off`、`clouds=off|low|high`、`starDensity=0..100`、`sunHeight=-90..90` 与 `quality`；固定 P2 对照为 `?case=sky&scope=atmosphere`（6 项：夜景星空关/开、日落大气关/开、白天大气关/开，保持相同色板、日月、相机与前景）。直绘支持 `?sky=night|sunset|day` 及同类 `stars`、`atmosphere`、`starDensity`、`sunHeight`、`clouds`、`quality` 参数，按钮循环 8 种天空模式；URL 显式值保留，自动日月/星空/大气/太阳高度随模式切换。非天空配置相同时示例复用场景、镜头与动画，星空密度与混合滑块走现有对象快路径，采样准备仍重置到固定初始状态。
- **待验证与后续**：以上仅完成 Haxe 编译与静态检查；真实 WebGL1/WebGL2、移动端和小游戏上的 GLSL ES 1.00 编译、mediump 精度、视觉质量、实际耗时、显存和上下文恢复均待人工验证。P3 体积云与云影见下一节；6.2 法线贴图、IBL 与反射探针见文末 6.2 节。

### 体积云与云影（6.1 P3）

`Sky3D.volume`（默认 `null`）是独立可选配置对象 `hx.light.VolumeClouds3D`，仅在 `sky.procedural = true` 时生效；`null`、质量 `off`、零覆盖、零密度或低画质时不会创建噪声资源，也不执行体积或云影计算。P3 与原 P1 解析云互斥：体积云实际生效时 P1 云档记为 `off`，原 `sky.clouds` 请求保留为 P3 失败时的解析云回退；未启用时 P1/P2/P0 与二维路径保持原样。

```haxe
import hx.light.CloudQuality3D;
import hx.light.VolumeClouds3D;

var vol:VolumeClouds3D = new VolumeClouds3D();
vol.quality = HIGH;               // 低档最多 4 次、高档最多 8 次纹理采样
vol.baseHeight = 16;               // 云底世界高度
vol.thickness = 12;                // 厚度
vol.worldScale = 160;              // 世界尺度（越小云团越密）
vol.coverage = 0.55;               // 0..1；0 跳过体积与云影
vol.density = 0.85;                // 0..4；0 跳过体积与云影
vol.offsetX = 0;                   // 风偏移二维 UV，由调用方推进并按周期包裹
vol.offsetY = 0;
vol.cloudShadow = true;            // 独立云影开关，默认 false
vol.cloudShadowStrength = 0.72;    // 0..1；0 只关云影
env.sky.volume = vol;
```

#### 远景与采样预算

体积云与日月、星空、大气共用一次天空绘制。着色器先求视线在云层中的区间，再累积散射光和透射率。不透明物件已经写入的深度可以遮挡天空。没有新增离屏目标、额外绘制或沿光线的第二次步进。

| 生效档 | 边缘细节采样 | 密度积分步数上限 | 每个天空片元读取上限 |
| --- | --- | --- | --- |
| 关闭 | 0 | 0 | 0 |
| 低 | 1 | 3 | 4 |
| 高 | 1 | 7 | 8 |

- **近景** 共享纹理的两个通道分别保存精细密度和大尺度密度，另两个通道保存横向坡度。云团轮廓与细节共用风偏移。额外的一次细节采样给云缘增加起伏，着色时根据太阳方向与坡度区分受光面和暗部。
- **远景** 透视镜头根据视场角、绘制高度和距离估算一个像素投影到云层的宽度。正交镜头按可见高度估算。远处逐渐减少小于像素的细节，保留大云团。掠射角下围绕云层中部收窄横向采样间距，减弱等距步进产生的重复横纹。
- **地平线** 从云层下方观察时使用轻微弧度近似，避免水平视线把云团无限压扁。远处逐渐混入天空颜色。云影仍按水平云层的平均高度投影，远景轮廓与地面阴影不保证逐点重合。
- **纹理与内存** 首次启用时生成可平铺的 256×256 RGBA8 纹理。CPU 原始像素和 GPU 基础层各约 256 KiB，使用线性过滤，不生成多级纹理。设备纹理上限在 128 至 255 之间时使用 128×128，各约 64 KiB。所有档位共享同一份数据，风动只更新参数。GPU 资源按驻留预算回收，解绑或释放渲染器时释放 CPU 引用。

- **云影**：`VolumeClouds3D.cloudShadow` 默认关闭，`cloudShadowStrength` 为 0 只关闭云影而不关闭体积云。启用时在受光材质主通道按世界坐标沿主方向光投影到近似云层有效高度，用与体积云相同的世界尺度、风偏移、覆盖权重与 UV 最多额外采样一次（槽 5），只衰减主光直射项，保留局部光、环境光、自发光、雾和原阴影图，不修改灯光参数或投影缓存；太阳低于地平线、接收点在层内/上方或近平行、远距离时平滑淡出而非硬截断，不会增加无光照与深度程序的开销。只有同时满足体积天空实际绘制、请求且未失败、存在队列中的受光网格、主光强度/颜色有效、主光与世界太阳方向均在地平线以上时才绑定槽 5 并启用主通道云影掩码；深度 pass 始终不带云影，掩码按帧预计算，不按材质逐物件重判。关闭时无额外采样、uniform 上传或槽位绑定。实际统计 `skyCloudShadow` 只在该帧确有受光云影绘制提交时记为 true 并计 1 次额外采样上限，否则为 false/0；请求值保留在配置、JSON 与签名中。P3 专用 `clouds` 场景的六项固定对照均将主方向光对齐天空太阳方向，其余旧负载保持原默认灯光；关闭云影或调覆盖滑块不重建场景、不重置镜头与风相位，示例关闭体积后恢复主光原方向。
- **画质、降级与回退**：低档关闭 P3 作为正常画质策略（实际体积档为 `off`，不写降级警告）；中档最多低档（3 步积分和 1 次细节采样）；高档/默认档尊重请求；自动档遵循设备推荐有效档。`maxTextureSize < 128` 时关闭体积云并记录原因；纹理槽 `< 6` 时仅关闭云影、保留体积云并记录原因；参数做有限值/范围保护。存在致命天空错误 `_skyError` 时不再预检或投影云影。主场景提交前预检 P3 变体、噪声上传与所需槽位，失败时缓存原因：云影槽 5 绑定/着色器失败只在设备会话内禁用云影并保留原光照，同时尽力在槽 0 上传噪声保留体积天空；体积路径失败再回退请求的解析云/P2/P1/基础天空，避免无云仍投影。云影着色器失败只重试关闭云影的受光程序，不误关投射阴影、实例化或 GPU 蒙皮，不逐帧重复编译/绑定/拼接原因；设备重建后重新探测。失败缓存、噪声 GPU 资源（按纹理预算回收）、程序在切换配置、关闭、解绑或上下文恢复后按既有生命周期清理。
- **统计**：`scene.stats.skyVolume` 为 `off|low|high`（无天空提交为 null），`skyVolumeSteps` 为 0/3/7 步积分预算，`skyVolumeReads` 为体积估算采样上限 0/4/8（启用时包含 1 次细节采样），`skyCloudShadow` 与 `skyCloudShadowReads`（0/1）只按实际已提交的受光云影绘制记录，`skyWarning` 记录回退原因；`skyTextureReads` 仍只估算基础天空纹理模式（程序化为 0）。这些是着色器采样/步数估算而非硬件计数器；关闭、重置或失效时同步清零。
- **示例入口**：性能实验室新增 `?case=clouds`（体积云与云影场景：天空、日光、浅色大地面、参照球体，默认高档体积与云影，可拖拽/缩放）和 `?case=clouds&scope=volume` 六项固定对照（无云、原解析云高清、低档无影/有影、高档无影/有影，同相机/主光方向、光照、地面与前景）；支持 `?case=sky&sky=day&volume=high`、`?sky=night&volume=high`、`?sky=sunset&volume=low`，参数 `volume=off|low|high`、`cloudShadow=on|off`、`volumeCoverage=0..100` 与 `quality`。面板提供体积云档位、云影开关和覆盖滑块；已有 `Sky3D`/`VolumeClouds3D` 时覆盖滑块只改参数不重建场景、镜头或风相位，切换天空/体积参数沿用环境与镜头并保留显式预设，风偏移按周期 1 包裹保持有界。直绘支持 `?sky=day&volume=high&cloudShadow=on` 及同类 `volume`、`cloudShadow`、`volumeCoverage` 参数。旧 URL、套件、基线与默认路径不触发 P3 资源。
- **验证范围** 已用本地浏览器固定视角截图比较云团轮廓和地平线过渡。运动稳定性、GPU 耗时、移动端精度、设备降级及上下文恢复仍需单独验证。

## 6.2 法线贴图、环境 IBL 与局部反射探针

[摄影棚材质球](http://127.0.0.1:8766/?case=ibl) · [镜像与蒙皮](http://127.0.0.1:8766/?case=ibl&view=skin) · [固定对照](http://127.0.0.1:8766/?case=ibl&scope=ibl)

三项功能都在已有的受光材质主通道内计算。未配置时仍使用几何法线和半球环境光。背景贴图、环境照明和局部反射可独立设置。启用这些效果不会触发场景重绘到额外的颜色目标，也不需要每帧捕获六面图。

### 切线空间法线贴图

```haxe
// 模型加载时显式开启扩展表面贴图。
assets.loadModel("assets/robot.glb", true);

// 也可以给有 UV 的自建网格单独赋值。
mesh.material.normalTexture = normalMap;
mesh.material.normalScale = 0.8;
```

法线纹理按线性 RGB 解码，`normalScale` 只缩放局部 XY，零值跳过扰动。GLB 扩展加载保留模型的 `normalTexture.scale`、`TEXCOORD_0` 和显式 `TANGENT`。默认模型加载不解码独立法线纹理，也不保留额外的切线流。

缺少显式切线时，`Geometry3D.ensureTangents()` 首次按三角形 UV 导数生成并缓存切线与手性。退化梯度留下零切线，使该点回到几何法线。存在镜像 UV 接缝的模型应在接缝处拆顶点，优先携带烘焙时的切线。GPU 蒙皮、CPU 蒙皮、实例化和静态合批都会处理切线方向与镜像符号。深度绘制可复用相同的顶点缓冲，不采样法线贴图。

### 环境光照与预过滤反射

```haxe
import hx.light.Environment3D;
import hx.light.EnvironmentIBL3D;
import hx.light.ReflectionProbe3D;

var env:Environment3D = new Environment3D();
// cube 是调用方已准备好的六面 RGBA8 资源。在场景加载阶段预处理。
var light:EnvironmentIBL3D = EnvironmentIBL3D.shared(cube, 128, 16);
env.ibl = light;
env.iblEnabled = true;
env.iblDiffuseIntensity = 1;
env.iblSpecularIntensity = 1;
env.iblRotationY = 0;
scene.environment = env;
```

`shared` 对同一六面源、图集宽度和精度复用结果。也可通过 `new EnvironmentIBL3D(cube, 128, 16)` 创建独立实例，再调用 `bake()`。烘焙为同步 CPU 操作，应放在加载阶段。首次预滤、贴图解码与上传要和稳态帧耗时分别观察。资源可读取 `bakeMs`、`bakeCount`、`atlasBytes`。宽度限制为 32～256，精度参数 `samples` 范围为 4～32，控制六面输入的积分网格密度。

- 输入按 sRGB 转为线性颜色。预处理按六面方向分区，每格用最多 4×4 个分层样本估计辐亮度，再按立体角、入射余弦和 GGX 权重卷积。镜面最清晰一档直接采样原图，低频档在较小球面网格上计算。粗糙度为 1 时复用余弦漫射结果。
- 一张 RGBA8 图集包含一条漫射带与四条镜面带。首末列同向，着色器在每条带的纹素中心范围内插值。128×320 图集每份约 160 KiB，192×480 约 360 KiB。图集为低动态范围近似，未实现 HDR 输入、实时场景反射或多重散射。
- 更换独立资源可调用 `update(cube)`。共享对象的刷新会影响所有引用者。释放共享缓存键使用 `EnvironmentIBL3D.releaseShared(cube)`，已持有的引用仍可继续使用。确认无其他引用者后再调用 `dispose()`。GPU 纹理由既有驻留预算和上下文恢复路径管理。

### 局部反射探针

```haxe
var probe:ReflectionProbe3D = new ReflectionProbe3D(localCube, 128, 16);
probe.center.setTo(-2.4, 1, 1.4);
probe.halfExtents.setTo(1.8, 1.7, 1.9);
probe.edgeBlend = 0.16;
probe.bake();
scene.addReflectionProbe(probe);
```

探针使用调用方提供的静态六面资源。更换资源后调用 `setCube(newCube)` 和 `bake()`，原数据变化时可用 `bake(true)` 刷新共享结果。调整盒体中心或半尺寸后调用 `invalidate()`。手动重绘场景还要执行 `scene.requestRender()`。

材质可显式指定 `material.reflectionProbe`。其余对象按网格世界原点选择包含该点、归一化距离最近的可用探针。实例组和静态批次以整体包围盒中心选择，跨区物件应按空间拆组。每次提交只读取一张环境图集。没有选中探针时使用可用的全局 IBL，否则使用半球光。选中探针后，镜面方向按盒投影校正，盒边缘的片元渐变至半球照明，不与第二张全局图集或相邻探针逐像素混合。因此跨越探针边界时可能出现亮度变化。用 `scene.removeReflectionProbe(probe)` 取消注册，并清理材质上的显式引用。

### 性能与验证范围

| 功能 | 每个受光片元的额外纹理读取上限 | 成本与回退 |
| --- | --- | --- |
| 法线贴图 | 1 | 使用槽 6。启用时每顶点多 4 个浮点数，带表面贴图的角色可能按材质拆批 |
| 环境漫射 | 1 | 使用槽 7 的辐照度带，强度为零时跳过 |
| 预过滤镜面 | 2 | 同一张图集按粗糙度混合相邻档位，局部探针复用同一槽位 |

低档关闭 IBL 和探针，法线贴图最大边长为 256。中档允许最大边长 1024 的法线贴图和宽度不超过 128 的 IBL 图集。高档与默认档尊重请求。自动档遵循设备推荐。纹理超过上限时回退，调用方可事先创建小档资源。全局 IBL 不会单独禁用多纹理合批。槽位不足、缺 UV、程序编译失败等情况可通过 `scene.stats.normalWarning`、`iblWarning`、`iblMode` 和实际网格数识别。

已在本地 Chrome 固定视角查看法线开关、全局与局部反射、低画质、镜像面板、CPU/GPU 蒙皮及直绘场景。未运行性能套件。移动端精度、真机耗时、设备恢复和跨区域连续运动仍需验证。

## 6.3 通用材质扩展、自定义 Shader、Toon、描边与 Lightmap

[实时预览](http://127.0.0.1:8766/?case=toon) · [固定姿态](http://127.0.0.1:8766/?case=toon&animation=off) · [七项固定对照](http://127.0.0.1:8766/?case=toon&scope=toon)

这些效果需要受光主通道。先给场景设置 `Environment3D`，保持 `material.lit = true`。所有新属性默认关闭。除了外轮廓描边，其他效果在原主通道中计算，无需额外离屏合成。手动重绘的场景在修改参数后调用 `scene.requestRender()`。

### 自定义材质着色器

仅使用项目内受信任的 GLSL ES 1.00 函数。引擎不从 URL 或 GLB 解析可执行源码。

```haxe
import hx.material3d.MaterialShader3D;
import hx.material3d.MaterialShader3D.MaterialParamKind3D;
import hx.material3d.MaterialShader3D.MaterialShaderParam3D;

var shader:MaterialShader3D = new MaterialShader3D(
    "void customSurface(inout vec3 albedo, inout float metallic, inout float roughness, inout vec3 emission, "
    + "vec3 worldPos, vec3 normal, vec3 viewDir, vec2 uv, vec4 p0, vec4 p1, vec4 p2, vec4 p3) {"
    + "  float wave = 0.5 + 0.5 * sin((uv.x * p0.x + uv.y * p0.y + p3.x) * 6.2831853);"
    + "  albedo = mix(p1.rgb, p2.rgb, wave); metallic = 0.0; roughness = 0.45; emission = p2.rgb * 0.03; }",
    "vec3 customShade(vec3 color, vec3 worldPos, vec3 normal, vec3 viewDir, vec2 uv, vec3 albedo, "
    + "vec4 p0, vec4 p1, vec4 p2, vec4 p3) {"
    + "  return color + p2.rgb * pow(clamp(1.0 - dot(normal, viewDir), 0.0, 1.0), 2.0) * 0.12; }",
    [
        new MaterialShaderParam3D("Pattern", VECTOR, [3.0, 4.0, 1.0]),
        new MaterialShaderParam3D("Coral", COLOR, [0.82, 0.20, 0.08]),
        new MaterialShaderParam3D("Teal", COLOR, [0.04, 0.55, 0.62]),
        new MaterialShaderParam3D("Phase", SCALAR, [0.1])
    ]
);
mesh.material.shader = shader;                 // clone 共享 shader，shaderParams 独立复制
mesh.material.setShaderVector(0, 4.0, 3.0, 1.0);
mesh.material.setShaderColor(1, 0xff7a4d);
mesh.material.setShaderColor(2, 0x35c7d6);
mesh.material.setShaderScalar(3, 0.25);
```

- `customSurface` 在基础色、顶点色和法线计算后执行，可写入线性基础色、金属度、粗糙度与自发光。`customShade` 接收光照后的线性颜色，输出仍经过雾、曝光、色调映射和预乘透明度。没有第一套 UV 时，函数接收零坐标。
- `customAlpha` 是第三个可选函数，签名与 `customShade` 相同，返回逐片元的透明度倍率（0 到 1），在雾与色调映射之后与材质、顶点透明度相乘，输出仍是预乘透明度。返回值小于 1 的网格需位于透明队列（例如材质 `alpha` 小于 1 或开启 `blendTextureAlpha`），否则按不透明网格绘制。
- 三个函数至少提供一个。描述对象在多个材质间复用，最多四个 `vec4` 参数槽，编号从 0 开始。标量读 `.x`，向量读 `.xyz`，颜色读线性 `.rgb`。构造时颜色默认值已在线性空间，`setShaderColor` 会将十六进制 sRGB 转为线性值。
- 参数按材质独立保存，克隆时复制。动态效果应更新参数，避免逐帧创建新描述。自定义程序按描述编号与变体缓存到渲染器释放。编译或链接失败时保留可用的内置效果，并在 `customWarning` 中说明原因。同一个失败变体不会每帧重新尝试。

### Toon、边缘光和外轮廓

```haxe
var mat:hx.material3d.Material3D = mesh.material;
mat.toon = true;
mat.toonBands = 3;
mat.toonThreshold = 0.35;
mat.toonSoftness = 0.03;
mat.toonLightColor = 0xffebd9;
mat.toonShadowColor = 0x41528a;
mat.toonSpecular = 0.12;
mat.toonSpecularThreshold = 0.94;
mat.rim = true;
mat.rimColor = 0x66e5f2;
mat.rimStrength = 0.3;
mat.rimPower = 3.4;
mat.outline = true;
mat.outlineWidth = 2;
mat.outlineColor = 0x10131f;
```

`toonBands` 支持 2～4 阶。阈值决定首个明暗分界，过渡宽度在着色器中限制为 0.001～0.5。边缘光按视线与法线夹角计算，可独立打开。色阶不改变主光阴影贴图或体积云的提交方式。

外轮廓在绘制不透明网格前沿屏幕空间法线外扩背面。宽度以渲染像素为单位，正值限制在 0.05～8。每个符合条件的可见批次增加一次绘制，复用已有顶点与骨骼缓冲。描边结束恢复主程序，退出直绘回调时恢复剔除模式与正面方向。倒壳法适合封闭网格，开口、硬边、相交部件可能出现断线。

透明材质、透明裁剪材质、无光照布局和实例组跳过描边。低画质默认关闭描边。查看 `outlineRequestedMeshes`、`outlineDrawCalls`、`outlineTriangles` 和 `outlineWarning` 可区分请求与实际开销。`drawCalls` 包含描边，原有 `mainDrawCalls`、`triangles` 与合批节省数不重复计入。

### 顶点色和烘焙光照

```haxe
mesh.material.useVertexColor = true;
mesh.material.lightmapTexture = atlas;
mesh.material.lightmapUV = 1;
mesh.material.lightmapStrength = 1.0;
mesh.material.lightmapScaleU = 0.5;
mesh.material.lightmapScaleV = 0.5;
mesh.material.lightmapOffsetU = 0.5;
mesh.material.lightmapOffsetV = 0.0;
```

`Geometry3D` 构造函数末尾可传线性 RGB 或 RGBA 顶点色及第二套 UV。GLB 导入 `COLOR_0` 和 `TEXCOORD_1`。使用顶点色时每个顶点增加四个浮点数，缺少 alpha 补 1。颜色乘入线性基础色，透明度乘入最终 alpha，存在半透明顶点的受光网格进入透明队列，按网格排序。静态合批只接受不透明输入。

Lightmap 由调用方提供，示例用预生成图集表示地面接触暗部、冷暖光池与展台光环。按 `uv * scale + offset` 取样。RGB 按现有引擎的平方近似解码，alpha 控制间接漫射覆盖比例。强度为零时跳过。镜面、主光阴影、环境遮蔽、自发光及雾继续生效。UV1 比 UV0 每顶点多两个浮点数。缺少 UV1 时使用 UV0，两套坐标都缺少时关闭该路径。此阶段只提供图集接入，不含场景烘焙器。

### 成本和兼容性

- Lightmap 每个有效片元最多多读取一次纹理，优先使用槽 8，设备槽位较少时从空闲的 4～7 选择。找不到槽位或超过纹理尺寸上限时回退到环境漫射。共享图集按已有纹理预算管理。
- 色阶、边缘光、描边参数和顶点布局一致的蒙皮部件可继续多纹理合批。参数不兼容、带自定义片元函数、额外表面贴图或 Lightmap 的部件按材质提交。实例组超出顶点属性上限时仅该组回退逐实例提交。
- `scene.stats` 记录生效网格数量、贴图读取上限、描边次数及降级提示。已用本地 Chrome 固定镜头截图查看各项开关。未运行性能套件，移动设备精度、长时间运行及上下文恢复仍需验证。
