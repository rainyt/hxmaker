# 三维主场景直绘

默认在 OpenFL 主帧缓冲中绘制三维世界，再由原有 hxmaker 二维渲染器绘制 UI。一个主场景绑定一台主相机，可按需添加[独立副视图与主画面后处理](3d-views.md)。最新 HTML5 调试版在 [GLB 角色与骨骼动画](3d-model.md) 上展示[第四阶段实时光照与阴影](3d-lighting.md)。点击“切换展示场景”可依次查看深度遮挡与几何拾取。

## 示例镜头操作

在上下两排控件之间按住鼠标左键拖拽，横向环绕场景，纵向调整俯仰角。滚轮向上放大，向下缩小。触控设备可单指拖拽旋转、双指缩放，触控期间不触发页面滚动。双击画面、按 R 或点击“复位镜头”恢复默认视角。单击仍可拾取部件，移动达到 4 个舞台单位后按拖拽处理。暂停动画时也可以操作镜头。无 DOM 的小游戏环境不调用浏览器画布查询 API，沿用舞台鼠标与触控事件。

右上角“画质”按钮在默认、自动、低、中、高之间循环，并显示实际档位；也可在 DOM 可用时通过 `?quality=low` 等地址参数预选。切换只限制场景已开启的效果，不修改环境、灯光、材质或模型。光照展示页的天空按钮还可切换关闭、渐变、六面、程序化、双六面混合、夜空、日落和白天，并支持 `?sky=procedural&clouds=high`、`?sky=blend&mix=50`、`?sky=night`、`?sky=sunset`、`?sky=day`、`stars=on|off`、`atmosphere=on|off`、`starDensity=0..100`、`sunHeight=-90..90`、`mix=0..100`、`sun=follow|noon|dusk|off`、`moon=night|follow|off` 等参数；程序化/混合未显式指定日月时默认使用视角内可见的 `dusk`/`night` 预设，`night`/`sunset`/`day` 默认开启对应可见星月、低角度太阳或日光并叠加轻量大气，`follow` 保持真实主光跟随，显式 `mix=0` 只显示主天空；旧场景默认参数和灯光保持不变。星空/大气仅程序化天空生效且默认关闭，受 `quality` 档位约束，低档作为正常策略回退 P1 并记录实际 `off`（不设降级警告），非程序化天空不传递这些参数，P2 着色器失败先回退 P1 再基础天空。P3 支持 `?sky=day&volume=high&cloudShadow=on`、`?sky=night&volume=high` 及 `volume=off|low|high`、`cloudShadow=on|off`、`volumeCoverage=0..100`：体积云与 P1 解析云互斥、低画质正常关闭、中画质最多低档，云影独立默认关且只衰减主光；启用体积云时示例主光对齐天空太阳方向。完整接口见 [6.1 扩展天空](3d-lighting.md#61-扩展天空混合程序化日月与动态云)、[P2 说明](3d-lighting.md#可控星空与轻量大气近似61-p2) 与 [P3 说明](3d-lighting.md#体积云与云影61-p3)。 6.3 支持显式 `?toon=on|off`、`?rim=on|off`、`?outline=on|off` 作用于蒙皮角色，`?lightmap=on`、`?vertexColor=on`、`?custom=on` 在示例展示地面/材质上启用对应扩展；参数默认全部关闭，旧二维 UI、PBR 与 6.1/6.2 入口不变。实现与限制见 [6.3 说明](3d-lighting.md#63-通用材质扩展自定义-shader-toon描边与-lightmap)。6.2 支持显式 `?ibl=on`、`?normal=on`、`?probe=on` 及其组合，`ibl=on` 时可加 `diffuse`、`specular` 百分比：`normal=on` 给蒙皮角色和两个侧前材质球加示例法线贴图，`ibl=on` 启用摄影棚全局 IBL（未指定 `sky` 时同时显示摄影棚六面背景），`probe=on` 添加覆盖左侧的局部反射探针；这些参数默认全部关闭，原入口与 P3 不变。算法、限制与 6.2 示例 URL 见 [6.2 说明](3d-lighting.md#62-法线贴图环境-ibl-与局部反射探针)。

透视模式调整视场角，正交模式调整可见高度，倍率范围为 0.4～8 倍。切换投影保留当前角度和倍率，切换展示场景时恢复该场景的默认取景。镜头逻辑位于[示例共用代码](../samples/3d/shared/OrbitPreview.hx)，不会给普通引擎项目添加输入监听。

6.4 可用 `?views=inset&viewSize=320&viewInterval=2&renderScale=75&fxaa=on` 在左上角显示俯视窗口，或用 `?contrast=110&saturation=80&blur=4&focus=7.5&focusRange=2` 观察调色与景深。点击“读取统计”查看主画面尺寸、副视图与合成提交、额外显存或降级提示。双相机与材质屏幕示例见[性能实验室](../samples/3d/performance/README.md)。

## 接入

使用配套的 hxmaker 和 hxmaker-openfl 代码，在项目中添加 `<haxedef name="hxmaker_3d" />`，窗口开启 `depth-buffer="true"`。不启用该宏时，原有的引擎初始化、帧更新及释放流程不包含三维分支。后端通过可选的 `IEngine3D` 接入，原有 `IEngine` 和 `IRender` 接口保持不变。

应用入口继承仓库现有的 `hx.core.HxmakerApplication`。引擎初始化后，可以在业务舞台的 `onStageInit` 中挂接场景。

```haxe
var scene:Scene3D = new Scene3D();
var camera:Camera3D = new Camera3D();
camera.z = 5;
scene.addChild(camera);

var box:Mesh3D = new Mesh3D(Geometry3D.box(), 0x44e6d4);
box.rotationX = 20;
scene.addChild(box);
scene.onUpdate = function(dt:Float):Void {
    box.rotationY = (box.rotationY + 30 * dt) % 360;
};
Hxmaker.setScene3D(scene, camera);
```

完整导入与示例见 [GameStage.hx](../samples/3d/direct/Source/GameStage.hx) 和 [project.xml](../samples/3d/direct/project.xml)。

- 坐标采用右手系，Y 轴向上，相机默认朝向局部负 Z 轴。欧拉角和垂直视场角使用度，更新间隔使用秒。
- `Node3D` 支持层级、平移、旋转、缩放和可见性。父节点先更新，未发生变化的世界矩阵通过版本号复用。
- `Geometry3D` 接收静态三角形列表，每个顶点按 x、y、z、亮度排列。多份网格共享同一份几何对象时只上传一份顶点缓冲。
- `scene.autoRender` 默认开启。关闭后，修改相机、节点或材质颜色需要调用 `scene.requestRender()`。关闭自动重绘不会暂停 `onUpdate`。窗口因其他内容重画时仍需重画主场景。
- `Hxmaker.setScene3D(null)` 立即解绑并释放三维设备资源，原场景可重新挂接。若要一并解除业务回调和根节点引用，再调用 `scene.dispose()`。直接释放正在显示的场景时，引擎在下一次更新中解绑。
- 设备建立后会缓存一份只读能力快照到 `scene.stats.device`，解绑、上下文丢失和恢复时失效并重建，包含纹理槽、顶点 uniform、纹理与阴影上限、VAO、实例化、32 位索引和 GPU 计时状态。推荐档位只按能力估算，不读取 UA，也不会自动切换。
- `scene.quality` 默认 `null`，完全沿用旧行为；可选低、中、高和自动档，只限制调用方已开启的阴影、泛光和局部光，不修改环境、灯光、材质或模型。自定义字段、实际生效统计与移动端/小游戏检查清单见[5.6 说明](3d-quality.md)。

## 几何体和材质

索引缓冲、GPU 实例化与静态场景的分块合并见[几何提交指南](3d-geometry.md)。

`Geometry3D.box(width, height, depth)` 创建长方体。`plane(width, height)` 位于 XY 平面，朝向正 Z。`sphere(radius, segments, rings)` 创建经纬球体。三种几何体都以局部原点为中心。

```haxe
var panel:Mesh3D = new Mesh3D(Geometry3D.plane(2, 1), 0x50afff);
panel.material.alpha = 0.6;
panel.material.vertexLighting = false;
scene.addChild(panel);
```

`Mesh3D.color` 直接读写当前材质。共享同一 `Material3D` 时，修改颜色会影响所有引用。要单独修改其中一份，先执行 `mesh.material = mesh.material.clone()`。顶点亮度来自几何数据，不随场景灯光变化。关闭 `vertexLighting` 可以使用纯色。

透明度为零的网格跳过绘制和拾取。不透明网格按场景树顺序入队并写入深度，导入的蒙皮网格可在提交时进行[同材质或多纹理合批](3d-model.md#蒙皮网格合批)。半透明网格按世界包围盒中心由远及近稳定排序，保留深度检测、关闭深度写入并使用预乘透明度混合。排序粒度为整个网格。相交的透明表面和网格自身的重叠三角形可能出现混合顺序误差。

## 投影和拾取

相机的 `orthographicHeight` 为零时使用透视投影，正值表示正交视野的垂直世界高度。`camera.lookAt(target)` 接受相机父节点坐标系中的目标，重置滚转角。用逻辑舞台坐标拾取时，传入与事件坐标相同单位的舞台宽高。

```haxe
var hit:PickResult3D = scene.pick(camera, event.stageX, event.stageY, stageWidth, stageHeight);
if (hit != null) {
    trace(hit.point, hit.distance, hit.triangle);
}
```

`scene.pick` 将查询限制在近、远裁剪面之间。`hit.point` 为世界坐标，`hit.distance` 从近裁剪面算起，`hit.triangle` 从零编号。自定义世界射线用 `scene.raycast(new Ray3D(origin, direction, maxDistance))`，此时距离从给定起点算起。两者都先筛选世界包围盒，再在局部空间求最近的双面三角形交点。不可逆的网格变换将被跳过。

二维输入分发保持原样。业务层可在处理三维拾取前排除按钮区域。装饰性网格设置 `mesh.pickable = false` 可让射线穿透。手动重绘模式下，业务侧改变相机、材质或节点后需调用 `scene.requestRender()`。

## 后端边界

主场景使用 `MainRender3DDisplay`，与二维批次容器同级，在 OpenFL 的 `RENDER_OPENGL` 事件中提交三角形。三维更新仅使该原生显示对象失效。常规二维舞台依然由原有脏标记决定是否重建批次。

`OpenFLRenderBridge3D` 依赖本地 OpenFL 9.2.8 的渲染器和 Context3D 内部接口。升级 OpenFL 时应复核自定义绘制事件的前后顺序、状态缓存及主视口大小。主场景独占其绘制区域内的深度内容，保留主颜色与模板内容。若其他原生渲染器需要跨过该层共享深度，当前方案不适用。

三维层使用 OpenFL 的缓存切换深度、模板、混合和面剔除，保存并恢复原生程序、数组缓冲和清深度值。支持顶点数组对象时隔离三维顶点输入，其他设备按着色器实际占用的属性数量保存与恢复顶点输入。基础直绘路径不创建离屏颜色纹理，也不读回像素。开启泛光时会在 GPU 内部复制三维颜色。二维滤镜仍使用原有的离屏处理流程。

不可用的深度缓冲、非 GL 后端、着色程序异常或无效相机参数会暂停三维提交。可通过 `scene.stats.lastError` 查看原因，修复后重新调用 `Hxmaker.setScene3D(scene, camera)`。Lime 报告上下文丢失后会丢弃旧句柄，恢复后在下次绘制时重建。

世界包围盒按节点变换版本更新，供拾取和视锥裁剪共用。网格整体离开主相机视锥后不提交主场景绘制，但仍可参与阴影投射，已经上传的几何缓冲仍然保留。未进入过视锥的几何不主动上传。隐藏、移除或完全透明的网格若无其他实例使用同一几何，则在下一次成功绘制结束时回收缓冲。可用 `mesh.frustumCulling = false` 单独关闭网格裁剪。父节点的网格被裁剪不会导致子节点一起被裁剪。

## 待验收

[直绘示例](../samples/3d/direct/) 的 HTML5 调试入口为在该目录执行 `openfl test html5 -debug`。以下是预期结果，均待实际验证。

| 操作 | 预期 |
| --- | --- |
| 关闭三维宏构建已有二维项目 | 现有布局、文字、遮罩、滤镜及合批行为保持一致 |
| 切到深度遮挡场景，点击“读取统计” | 深度位数大于零，两个方块合计 2 次绘制、24 个三角形、1 份顶点缓冲 |
| 暂停后多次交换提交顺序 | 重叠区域中青色方块始终遮住橙色方块，模型自身背面不穿透 |
| 观察标题下方色条和中央遮罩，切换标题描边 | 色条从左到右为青色、橙色，中央半透明条在白线处截断，描边不影响模型 |
| 调试模式下隔几秒读取统计 | 动画使三维提交累计值增长，静态二维界面无需每帧重建。点击按钮和更新统计文字本身会引起二维重建 |
| 反复解绑、恢复，再调整窗口和像素比 | 解绑后 UI 可操作，恢复后缓冲数量稳定，几何比例正确 |
| 模拟上下文丢失及恢复，观察资源和控制台 | 使用新设备资源恢复三维，原有二维内容正常，旧句柄不被重用 |
| 在无深度或非 GL 的窗口上挂接 | 保留二维界面，记录三维错误，避免每帧重复报错 |
| 点击“切换展示场景”，再点击球体、方块、透明平面或背景 | 最近命中的网格变黄并显示交点，背景取消选择，底部小方块只有被选中的一块变色 |
| 在几何体展示中切换正交与透视投影 | 球体轮廓保持圆形，点击轮廓内外能区分命中和未命中 |
| 交替改变两个透明平面的加入顺序，再切换标题描边 | 透明重叠区域保持同色，二维文字和色条继续正常绘制 |
| 在默认 960 × 640 窗口、几何体展示场景中读取统计 | 透明网格为 2，顶点缓冲为 4，剔除数量大于零。绘制次数加剔除数量为 39 |

默认主画面仍直接绘制到窗口。副视口合成位于二维 UI 之前，暂不支持任意二维层级中的三维视口。离屏与直绘的差异可使用 [6.4 对照](3d-views.md) 验收。
