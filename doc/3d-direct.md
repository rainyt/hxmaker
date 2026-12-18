# 三维主场景直绘（第一阶段）

本阶段在 OpenFL 的主帧缓冲中先画一次三维世界，再由原有 hxmaker 二维渲染器绘制 UI。仅支持一个主场景、一台透视相机和不透明三角形。HTML5 调试版已编译并完成初步试用。性能和设备兼容性仍待专项验收。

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
- `Geometry3D` 接收静态三角形列表，每个顶点按 x、y、z、亮度排列。亮度直接乘以网格颜色。多份网格共享同一份几何对象时只上传一份顶点缓冲。
- `scene.autoRender` 默认开启。关闭后，修改相机、节点或材质颜色需要调用 `scene.requestRender()`。关闭自动重绘不会暂停 `onUpdate`。窗口因其他内容重画时仍需重画主场景。
- `Hxmaker.setScene3D(null)` 立即解绑并释放三维设备资源，原场景可重新挂接。若要一并解除业务回调和根节点引用，再调用 `scene.dispose()`。直接释放正在显示的场景时，引擎在下一次更新中解绑。

## 后端边界

主场景使用 `MainRender3DDisplay`，与二维批次容器同级，在 OpenFL 的 `RENDER_OPENGL` 事件中提交三角形。三维更新仅使该原生显示对象失效。常规二维舞台依然由原有脏标记决定是否重建批次。

`OpenFLRenderBridge3D` 依赖本地 OpenFL 9.2.8 的渲染器和 Context3D 内部接口。升级 OpenFL 时应复核自定义绘制事件的前后顺序、状态缓存及主视口大小。主场景独占其绘制区域内的深度内容，保留主颜色与模板内容。若其他原生渲染器需要跨过该层共享深度，当前方案不适用。

三维层使用 OpenFL 的缓存切换深度、模板、混合和面剔除，保存并恢复原生程序、数组缓冲和清深度值。支持顶点数组对象时隔离三维顶点输入，其他设备走属性 0 的保存与恢复路径。主场景不创建离屏颜色纹理，也不读回像素。二维滤镜仍使用原有的离屏处理流程。

不可用的深度缓冲、非 GL 后端、着色程序异常或无效相机参数会暂停三维提交。可通过 `scene.stats.lastError` 查看原因，修复后重新调用 `Hxmaker.setScene3D(scene, camera)`。Lime 报告上下文丢失后会丢弃旧句柄，恢复后在下次绘制时重建。不可见几何的缓冲在下一次成功提交结束时回收，频繁切换可见性可能触发重复上传。

## 待验收

[直绘示例](../samples/3d/direct/) 的 HTML5 调试入口为在该目录执行 `openfl test html5 -debug`。以下是预期结果，均待实际验证。

| 操作 | 预期 |
| --- | --- |
| 关闭三维宏构建已有二维项目 | 现有布局、文字、遮罩、滤镜及合批行为保持一致 |
| 运行示例，点击“读取统计” | 深度位数大于零，两个方块合计 2 次绘制、24 个三角形、1 份顶点缓冲 |
| 暂停后多次交换提交顺序 | 重叠区域中青色方块始终遮住橙色方块，模型自身背面不穿透 |
| 观察标题下方色条和中央遮罩，切换标题描边 | 色条从左到右为青色、橙色，中央半透明条在白线处截断，描边不影响模型 |
| 调试模式下隔几秒读取统计 | 动画使三维提交累计值增长，静态二维界面无需每帧重建。点击按钮和更新统计文字本身会引起二维重建 |
| 反复解绑、恢复，再调整窗口和像素比 | 解绑后 UI 可操作，恢复后缓冲数量稳定，几何比例正确 |
| 模拟上下文丢失及恢复，观察资源和控制台 | 使用新设备资源恢复三维，原有二维内容正常，旧句柄不被重用 |
| 在无深度或非 GL 的窗口上挂接 | 保留二维界面，记录三维错误，避免每帧重复报错 |

主场景直绘不包含任意二维层级中的三维视口、RenderTexture、模型导入、动态光源和后处理。直绘与离屏方案的耗时差异需要同场景、同分辨率的实测数据。
