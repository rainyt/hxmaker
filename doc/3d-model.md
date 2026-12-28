# 第三阶段 · GLB 模型与骨骼动画

[直绘示例](../samples/3d/direct/Source/RobotGallery.hx) 默认展示三个机器人。示例模型来自本项目旧分支 `3d-engine` 中的 `samples/3d/textured-character/Assets/robot.glb`，是项目自制的测试资源。文件内有 3 张基础贴图、15 个关节、16 个网格以及 Idle 和 Walk 两段动画。

## 加载与实例化

项目须启用 `hxmaker_3d` 并使用配套的 hxmaker-openfl。按[直绘接入说明](3d-direct.md)挂接场景后，用 `Assets` 加载 GLB。示例项目把 Assets 目录映射到 assets。以下代码假定已有主场景 scene。

```haxe
var assets:Assets = new Assets();
var actor:Model3D = null;
assets.loadModel("assets/robot.glb");
assets.onError(function(error:FutureErrorEvent):Void {
    assets.stop();
    trace(error.error);
});
assets.onComplete(function(result:AssetObject<Assets>):Void {
    var model:ModelAsset = result.data.getModel("robot");
    actor = model.instantiate();
    actor.y = -1.55;
    scene.addChild(actor);
    actor.animation.play("Idle");
});
scene.onUpdate = function(dt:Float):Void {
    if (actor != null) actor.update(dt);
};
assets.start();
```

- `loadModel` 使用现有请求队列。完成通知涵盖 GLB 解析和基础色贴图解码。资源名与普通 JSON 对象分开保存。
- `instantiate()` 默认使用文件指定的场景，也可以传场景索引。多实例共用几何、贴图像素和动画片段，材质参数、节点树、播放时间与关节变换相互独立。
- `model.meshes` 按场景遍历顺序列出实际网格。可读取网格名称、修改材质颜色，或使用 `mesh.material.clone()` 将共享材质拆成独立材质。
- 每次业务帧只需要调用一次 `model.update(dt)`，单位为秒。绘制和拾取都不会推进播放时间。若启用按需重绘，需要在姿态变化时调用 `scene.requestRender()`。
- 销毁角色时调用 `actor.dispose()`，解除父子关系和播放器回调。释放所有实例后调用 `assets.clean()`，并移除不再需要的更新回调。最后一个使用者移除后，设备缓冲和贴图在下一次主场景绘制结束时回收。解绑主场景会立即清理其设备资源。

## 动作与挂件

```haxe
actor.animation.crossFade("Walk", 0.45);
actor.animation.speed = 1.2;
var wrist:Node3D = actor.findNode("Wrist.R");
if (wrist != null) {
    var baton:Mesh3D = new Mesh3D(Geometry3D.box(0.13, 0.74, 0.13), 0xffb453);
    baton.setPosition(0, 0.13, 0.22);
    wrist.addChild(baton);
}
```

`animation.names` 返回可用动作。默认循环，`play(name, false)` 单次播放。支持 `pause()`、`resume()`、`seek(seconds)`、`stop()`。停止会恢复导入姿态。平移和缩放采用线性插值，四元数沿最短路径球面插值。中断过渡时以当前混合姿态继续。

`AnimationEvent3D` 提供 START、LOOP、COMPLETE 和 FADE_COMPLETE。一次更新跨过多个周期时，LOOP 通过 loopCount 合并通知。事件回调中发起的播放控制延迟到当前事件批次结束后执行。

`findNode` 返回第一个同名导入节点。将武器等附属物加到节点下，局部偏移会保留。导入骨架由动画姿态驱动，不支持通过直接编辑挂点节点来反向驱动蒙皮。

## 蒙皮与设备资源

默认优先使用 GPU 蒙皮。每个顶点最多四个关节权重，骨架矩阵按实例和蒙皮共享。着色程序按无纹理、单纹理和多纹理区分，每类包含普通顶点和 GPU 蒙皮两种变体，首次使用时创建。关节上限按设备可用顶点着色器常量计算，当前最多 64 个。超出容量或骨骼着色器编译、链接失败时回退 CPU。可设置 `actor.gpuSkinning = false` 强制走 CPU。

GPU 绘制使用静态顶点缓冲，CPU 回退使用独立的动态缓冲，姿态版本不变时跳过重复上传。视锥裁剪使用受影响关节变换后的保守包围盒。射线通过包围盒后才按当前姿态计算三角形顶点，结果按姿态版本复用。拾取按几何表面计算，尚未按透明贴图像素过滤。

`scene.stats.textures` 表示当前驻留的三维纹理数，`gpuSkinnedMeshes` 和 `cpuSkinnedMeshes` 是最近一帧两条路径各自绘制的网格数。

## 蒙皮网格合批

使用 `scene.batchMode` 切换策略。默认优先使用多纹理。切换后自动请求重绘，示例右上角的三个按钮可以在同一相机和姿态下对照。

| 模式 | HTML5 示例参数 | 完整机器人场景的预期 DrawCall |
| --- | --- | ---: |
| `BatchMode3D.OFF` | `?batch=off` | 54 |
| `BatchMode3D.MATERIAL` | `?batch=material` | 15 |
| `BatchMode3D.MULTI_TEXTURE` | `?batch=multi` 或不加参数 | 9 |

第四阶段示例请先关闭“实时光照”或在地址中加入 `lighting=off`，以移除地面和效果开销。以上计数假设三个机器人、三个挂件和三个底座全部可见，且设备支持选中的路径。每个角色有 16 个蒙皮部件和 3 种材质。同材质模式将每个角色合成 3 次绘制，多纹理模式可以合成 1 次。角色之间保留独立的骨骼矩阵，不跨角色合并。可在地址中加 `&skin=cpu` 直接查看 CPU 蒙皮路径。

- **统计口径**　`visibleMeshes` 是裁剪后进入队列的原始网格数，`mainDrawCalls` 按主场景网格绘制命令计数。`savedDrawCalls` 为二者之差。`drawCalls` 另包含阴影、天空、粒子和泛光。`multiTextureBatches` 为使用多纹理着色程序的提交次数。蒙皮网格数仍按原始部件计数。这些数字不含二维 UI，也不能直接换算成帧率提升。
- **资源共享**　首次实例化时根据场景、骨架和材质生成布局。首次绘制时直接写入合并缓冲，GPU 路径的不同实例共享静态顶点，CPU 路径使用各自的动态缓冲。切换策略时可能发生着色程序编译和缓冲重建，性能对照应在画面稳定后进行。
- **可见性和交互**　原节点、网格、包围盒、挂点和拾取三角形编号均保留。先做逐部件裁剪，再合并符合条件的连续网格。已有 GPU 合并缓冲支持按连续区间跳过被隐藏、裁掉或单独修改的部件。没有可复用区间时按原网格提交。
- **兼容条件**　仅处理同一实例中共用骨架、不透明、无独立局部偏移的导入网格。每批最多四个材质槽。多纹理要求有效 UV 和基础贴图，不支持透明裁剪或依赖多级纹理的采样。设备纹理单元不足、着色程序失败或采样条件不满足时，完整批次降级到同材质绘制。半透明队列仍按深度排序。
- **顺序限制**　多纹理路径按原始顺序打包。同材质路径会按材质分组，完全共面的不同材质表面可能受深度相等时的绘制顺序影响。对顺序敏感的模型可关闭合批。

## 本阶段范围

当前支持自包含的 GLB 2.0 三角形模型、单个 BIN、内嵌 PNG/JPEG、OPAQUE/MASK/BLEND、节点变换、逆绑定矩阵以及 LINEAR/STEP 骨骼动画。非二次幂纹理按兼容路径限制到边缘并关闭多级采样。默认按双面绘制，无光照时明暗由局部法线生成。

- `assets.loadModel(path)` 默认解码基础色贴图。使用 `assets.loadModel(path, true)` 可额外解码金属度与粗糙度、法线、环境遮蔽和自发光贴图，详见[光照与材质](3d-lighting.md)。
- [GLB 解析器](../src/hx/formats/gltf/GlbParser.hx)和[模型资产](../src/hx/assets/ModelAsset.hx)已保留 `COLOR_0` 和第二套 UV（`TEXCOORD_1`）。可在引擎材质中显式使用顶点色或为 Lightmap 选择 UV1。GLB 内置材质贴图仍只接受 `texCoord = 0`，指定其他坐标集或纹理坐标扩展会在解析时报错。
- 暂不支持外部 URI、稀疏访问器、压缩网格、形变目标和 CUBICSPLINE 插值。

## 手动验收

| 操作 | 观察项 |
| --- | --- |
| 打开页面，读取统计 | 三个角色共用三张贴图。默认视角下应有 48 个蒙皮网格，右上角显示实际绘制路径 |
| 暂停后依次点击关闭合批、同材质、多纹理 | 观察三维绘制计数、模型颜色、部件位置和三角形总数。确认 UI 纹理及文字不受影响 |
| 暂停后切换蒙皮 | 角色保持同一姿态，检查轮廓、贴图及手腕挂件，读取统计观察 CPU 与 GPU 计数 |
| 继续播放，连续切换动作 | 中间与两侧动作互换，过渡期间手腕挂件应跟随手臂 |
| 点击角色不同部位 | 显示网格名和三角形编号，点击背景时取消命中 |
| 切换展示场景 | 按角色、深度遮挡、几何拾取的顺序循环。回到角色场景时应恢复贴图和骨骼姿态 |
