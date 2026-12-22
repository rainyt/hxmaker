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
- `ambientColor`、`groundColor` 和 `ambientIntensity` 控制上下半球环境光。`skyTexture` 可使用等距柱状全景纹理，未指定时使用渐变天空。背景在不透明物体之后、半透明物体之前绘制，只填充未被场景遮住的像素。环境反射采用半球近似，不从全景纹理计算预过滤反射。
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

`assets.loadModel("assets/robot.glb", true)` 会额外解码金属度与粗糙度贴图、环境遮蔽贴图和自发光贴图。默认第二个参数为 false，保留原有的基础色贴图加载成本。材质标量不影响多纹理合批。带额外表面贴图的材质会使用单材质路径。当前使用几何法线，切线空间法线贴图尚未接入。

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
- **统计与降级**：`scene.stats.skyMode`（`gradient`、`procedural`、`cube`、`panorama`、`cubeBlend`、`panoramaBlend` 或关闭时为 null）、`skyBlend`、`skyClouds`、`skyTextureReads`、`skySun`、`skyMoon`、`skyWarning` 记录实际结果；`skyTextureReads` 是着色器每像素纹理采样估算（单层 1、双纹理 2、程序化/渐变 0），不是硬件实际采样次数，也不含云函数内部噪声计算。关闭、未提交或重置时清零。扩展着色器按有限功能位缓存并按实际使用声明 uniform，索引与泛光程序分离：无纹理且无云的渐变/程序化不声明旋转参数；打包后最坏情况约 16 个片元向量（细节以驱动与真实设备为准）。失败时回退基础天空并缓存原因，切换天空配置、实际选中纹理或第二张纹理后重试；关闭天空或错误恢复后释放错误/失败缓存对纹理的强引用。多槽 Cubemap/全景独立绑定并恢复各槽位的二维与立方体绑定、原始 `activeTexture`；上传失败恢复原绑定并清除对应绑定缓存，且不登记驻留统计。
- **边界与限制**：混合仅支持同类纹理；程序化天空不叠加环境贴图；没有体积云、真实大气散射、云阴影或从天空纹理计算的 IBL（6.2 后续）。示例驱动云偏移，引擎本身不包含时间、天气或日历逻辑。

示例入口：[程序化天空与高云](http://127.0.0.1:8766/?case=sky&sky=procedural&clouds=high)、[双六面混合 50%](http://127.0.0.1:8766/?case=sky&sky=blend&mix=50)、[天空对照套件](http://127.0.0.1:8766/?case=sky&scope=sky)；直绘示例支持 `?sky=procedural&clouds=high`、`?sky=blend&mix=50` 与 `sun=follow|noon|dusk|off`、`moon=night|follow|off`。程序化/混合未显式指定日月时示例默认使用朝前可见的 `dusk` 与 `night` 预设；`follow` 保持真实主光反向跟随。直绘按钮自动开启的日月在切回原渐变/六面/关闭时会取消，URL 显式指定的预设保留。旧 `sky=gradient|cube|off` 默认仍不叠加日月和云，保留原有场景。另可在混合页使用 `mix=33` 等任意 0..100 权重。以上界面、着色器兼容性、实际帧耗时和移动端表现均待人工在浏览器与真机验证。
