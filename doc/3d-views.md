# 6.4 渲染纹理、副相机和后处理

沿用[主场景直绘](3d-direct.md)的挂接方式。默认没有副视图，`scene.postProcess` 为 `null`。只添加副相机时，主相机仍直接画到窗口。主相机启用分辨率缩放、FXAA、调色或景深后，后端才为它建立一个离屏颜色和深度目标，最后用一次全屏绘制合成。

## 用一个相机同时驱动材质和窗口

以下代码假定已挂接 `scene:Scene3D`，`actor:Node3D` 是场景中的角色，`screen:Mesh3D` 是由 `Geometry3D.plane()` 创建的屏幕，位于角色子树之外。

```haxe
var camera:Camera3D = new Camera3D();
camera.setPosition(0, 2, 5);
camera.lookAt(new Vector3D(0, 1, 0));

var target:RenderTexture3D = new RenderTexture3D(320, 180);
var view:CameraView3D = new CameraView3D(camera, target, new Rectangle(0.02, 0.04, 0.25, 0.25));
view.root = actor;
view.sky = false;
view.clearColor = 0x163350;
view.interval = 2;
scene.addView(view);

screen.material.texture = target;
screen.material.lit = false;
screen.scaleY = -1;
```

- [RenderTexture3D](../src/hx/material3d/RenderTexture3D.hx) 继承 `Texture3D`，没有 CPU 像素副本。颜色为 RGBA8，线性过滤，边缘钳制，无多级纹理。UV 原点在左下，示例通过翻转双面平面的 Y 轴适配普通图片的 UV。自定义网格也可直接反转 V。六面贴图与 CPU 烘焙需要像素，不能直接使用此目标。
- [CameraView3D](../src/hx/render3d/CameraView3D.hx) 的 `root` 默认为整个场景。设置子树时保留其祖先变换。每路相机独立裁剪和排序透明物体，按目标宽高比投影。副视图共用主场景的姿态、当前几何 LOD、主光阴影和资源缓存，不再推进动画。粒子、泛光与后处理只在主画面执行。
- `viewport = null` 只更新纹理。传入 `hx.geom.Rectangle` 时，位置和尺寸均为相对逻辑舞台的比例，原点在左上。矩形需完整落在舞台内，宽高为正。窗口会拉伸至指定矩形，建议让显示区域和目标宽高比一致。横屏锁定时仅旋转上屏结果。拾取仍需显式选择相机，并把输入转换到对应窗口内的局部坐标。
- 副视图按 `scene.addView(view)` 的顺序更新，之后绘制主画面、主后处理、泛光、各个窗口，最后由原二维渲染器绘制 UI。后注册的窗口覆盖先注册的窗口。窗口不参与二维布局和批次。
- 每张目标只允许一个写入者。后面的相机可以读取前面已刷新的结果。尚未更新的后续视图可能提供上一帧内容。未生成、已释放或正在写入的目标被采样时使用黑色占位，避免同一纹理读写反馈。需要相互独立的画面时，通过 `root` 排除显示屏。

## 刷新和释放

| 操作 | 结果 |
| --- | --- |
| `view.interval = 1` | 每个绘制帧刷新一次。大于 1 时每隔指定帧数刷新，间隔内保留纹理并继续合成窗口 |
| `view.interval = 0` | 首次提交后保留画面。相机、模型或灯光变化后调用 `view.requestRender()` 刷新 |
| `target.resize(640, 360)` | 尺寸改变后请求重绘，下一次提交重建该目标。宽高必须为正整数 |
| `view.enabled = false` | 停止更新和合成，下一次提交回收该路设备目标。重新启用时重建 |
| `scene.removeView(view)` | 注销并归还写入权，保留可再次使用的相机和目标描述 |
| `target.dispose()` | 注销相应视图并永久停用此目标。材质引用由调用方移除 |
| `Hxmaker.setScene3D(null)` | 释放设备资源。重新挂接或上下文恢复后会重建目标，手动视图也会重新绘制 |

注册、注销、开关、尺寸变化与 `view.requestRender()` 会请求场景重绘。关闭 `scene.autoRender` 后，直接更改窗口位置、后处理参数或其他场景内容需调用 `scene.requestRender()`。仅请求场景重绘不会强制刷新手动副相机。

## 主画面后处理

```haxe
var post:PostProcess3D = new PostProcess3D();
post.scale = 0.75;
post.fxaa = true;
post.contrast = 1.1;
post.saturation = 0.8;
post.focusDistance = 7.5;
post.focusRange = 2;
post.blurRadius = 4;
scene.postProcess = post;
```

[PostProcess3D](../src/hx/render3d/PostProcess3D.hx) 各项可以独立启用。恢复中性值或设置 `scene.postProcess = null` 即回到主画面直绘。仅调整焦点且散焦半径为零时不触发离屏。

| 字段 | 默认值 | 含义 |
| --- | --- | --- |
| `scale` | 1 | 主视口宽高分别乘以 0.25～2，四舍五入且至少 1 像素，二维 UI 和副相机分辨率保持独立 |
| `fxaa` | false | 根据局部亮度差沿边缘平滑，含中心最多读取 9 次颜色 |
| `exposure`、`contrast`、`saturation` | 1 | 在已着色画面上调节，曝光倍率 0～8，对比度与饱和度 0～3。与灯光环境中的曝光独立 |
| `focusDistance`、`focusRange` | 5、2 | 正焦平面距相机的轴向距离、离焦过渡距离，按场景单位计算 |
| `blurRadius` | 0 | 0～12 个渲染像素。启用后读取一次深度，失焦处最多增加 8 次邻域颜色读取 |
| `clearColor` | `0x101827` | 离屏目标的不透明底色，在无天空或天空未覆盖处可见。主后处理结果会覆盖原窗口底色 |

景深使用透视或正交投影的深度还原相机距离，依据中心点深度做有限半径模糊。透明网格和粒子不写入深度，会沿用其背后的深度。前后景交界处可能有颜色渗出。设备不支持深度纹理或景深程序失败时跳过景深，保留其他生效项。尺寸超过设备上限、主目标或主合成程序创建失败时回到直绘。副视图失败后可修正参数并调用 `view.requestRender()` 重试。

## 统计与验收

在 `scene.stats` 读取上一帧结果。原 `mainDrawCalls`、`triangles`、`visibleMeshes`、蒙皮和材质数量继续描述主画面。

| 字段 | 口径 |
| --- | --- |
| `viewCount`、`viewUpdates` | 有效的副视图数量和当帧实际刷新数量 |
| `viewDrawCalls`、`viewTriangles` | 所有副相机的提交次数和几何三角形，含描边。天空计提交，不计几何三角形 |
| `postDrawCalls` | 主后处理加视口合成。纯材质输出无窗口提交，缓存窗口仍需合成 |
| `postWidth`、`postHeight` | 主离屏实际尺寸，直绘时为零 |
| `postFxaa`、`postColor`、`postDepthOfField`、`viewWarning` | 实际生效的后处理和降级提示 |
| `viewBytes` | 副相机目标按每像素 6 字节估算。主画面按深度格式计 6 或 8 字节。已包含在 `targetBytes` 和驻留预算中 |
| `profile.viewMs`、`profile.postMs` | 仅性能构建提供。前者含副视图收集、绘制和目标准备，后者含主后处理和视口合成的 CPU 提交耗时 |

`drawCalls` 包含副视图和合成。两路 320 × 180 目标合计 691,200 字节。WebGL 2 主帧缓冲深度达到 24 位时，主离屏优先使用 24 位深度并按 32 位对齐估算，避免切换后处理时相邻表面出现深度冲突。分配失败时回退 16 位。加上 960 × 540 主离屏后，使用 24 位深度合计 4,838,400 字节（4.61 MiB），使用 16 位深度合计 3,801,600 字节（3.63 MiB）。不含阴影、泛光或驱动内部副本。

### 复测步骤

1. 在[性能实验室](../samples/3d/performance/README.md)比较关闭、副相机单开和双开。确认展台屏幕方向正确、俯视窗口看到屏幕、角色动作同步，主相机拖拽不改变副相机视角。
2. 切到手动刷新，检查画面冻结与按键刷新。切换分辨率、开关、场景、解绑和模拟上下文恢复，观察 `viewBytes` 和重新创建后的首帧。
3. 切换 FXAA、调色和景深，检查组合时主画面只增加一次合成。检查无深度纹理时的实际开关与警告。
4. 在[直绘示例](../samples/3d/direct/)使用 `?views=inset&fxaa=on&blur=4`，切换透视与正交、透明平面、二维遮罩、泛光和横屏锁定，检查视口、混合与深度恢复。

### 2026-12-27 桌面浏览器验证

使用 Haxe 4.3.7 编译直绘示例和性能实验室的 HTML5 发布版。测试环境为 Apple M1 Pro、Chrome 159 和 WebGL 2。验证范围如下。

- 固定镜头下，主画面直绘为 9 次提交，两台副相机每帧更新时共 21 次，额外开启 FXAA、曝光、对比度、饱和度与景深后共 22 次。主画面网格保持 8 次提交，静止帧复用阴影。关闭全部效果后与基准画面逐像素一致。
- 两路 320 × 180 副视图目标共 0.66 MiB，切换为两路 640 × 360 后为 2.64 MiB。手动模式下主角色继续运动，两路窗口冻结，点击刷新后两路内容均更新。
- 修复了主画面离屏时屏幕与边框的深度冲突。采用 24 位深度后，同机位的调色、抗锯齿和景深画面不再出现斜纹。直绘示例同时检查了俯视窗口、描边、泛光、二维遮罩、透明平面和正交投影。
- 重新挂接与模拟 WebGL 上下文恢复后，固定镜头截图与操作前一致。后端在上下文丢失时清理绑定到该上下文的默认二维着色器程序引用，防止恢复后使用过期句柄。
- 另以 WebGL 1 禁用 `WEBGL_depth_texture` 模拟兼容路径。面板报告关闭景深，FXAA、调色和双副视图继续生效。移动设备、原生 GL、小游戏和横屏锁定仍需单独验证。
