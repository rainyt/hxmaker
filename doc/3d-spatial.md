# 5.5 空间索引、几何 LOD 与动画采样

四项能力分别启用。原有场景继续采用顺序遍历、原始几何和逐帧独立动画。常规主场景仍走 Direct 路径，无需额外的颜色目标。配置变动后，手动重绘的场景应调用 `scene.requestRender()`。

| 观察到的成本 | 可选调整 | 在实验室中观察 |
| --- | --- | --- |
| 大量网格在镜头外 | 为空间分布较稳定的容器开启索引 | 队列与裁剪耗时、层级访问、跳过物件、拾取耗时 |
| 远景三角形多 | 为同一几何准备不同细分级别 | 主场景三角形、降档物件、GPU 耗时 |
| 远处角色动画计算重 | 只降低姿态采样频率 | 动画 CPU、计算与跳过次数、动作流畅度 |
| 同模型在同一时间播放同一片段 | 显式指定姿态来源 | 对比同步独立和同步复用的动画 CPU、复用次数 |

这些处理不保证减少 DrawCall。逐物件提交仍很重时，结合[实例化与静态合批](3d-geometry.md)独立评估。先比较相同画面和相机下的 CPU、GPU、帧间隔，再检查显存和重复上传。

## 空间索引

```haxe
var group:Node3D = new Node3D();
scene.addChild(group);
group.spatialIndexEnabled = true;
for (mesh in meshes) group.addChild(mesh);
```

[SpatialIndex3D](../src/hx/render3d/SpatialIndex3D.hx) 在首次渲染或拾取时建立世界包围盒树。按最长轴划分区域，每个叶块最多八个直属网格。可为多个区域容器分别开启，索引覆盖没有子节点且允许裁剪的普通网格、实例组和静态批次。子树、蒙皮和关闭裁剪的网格继续逐节点处理。实例组内部仍沿用每 64 项一块的拾取缓存。

- 渲染查询保留与主相机或主光视锥相交的区域，再分别判断可见性和投影。候选对象按原子节点顺序提交，保留透明等深排序和射线等距命中优先级。
- 移动网格或改变实例变换时仅更新受影响的叶块及其祖先。父容器整体移动、材质透明度跨过零时会刷新包围盒树。只改实例颜色不会更新包围盒。增删节点、改变叶节点层级或切换裁剪模式后延迟重建。
- 大部分物件都可见或结构频繁变化时，索引可能增加成本。物件大范围重新分布后，可关闭再开启索引以重新划分空间。关闭会移除当前索引。
- 整块跳过时不会逐项刷新旧回收策略的离屏保留标记。独占资源较多、镜头反复往返的场景可搭配[显存软预算与闲置保留](3d-residency.md)，观察实际重传量。预算策略需显式启用。

## 几何 LOD

```haxe
var high:Geometry3D = Geometry3D.sphere(0.52, 24, 16);
var levels:GeometryLod3D = new GeometryLod3D(high)
    .add(64, Geometry3D.sphere(0.52, 12, 8))
    .add(30, Geometry3D.sphere(0.52, 8, 4));
var mesh:Mesh3D = new Mesh3D(high);
mesh.lod = levels;
scene.addChild(mesh);
```

[GeometryLod3D](../src/hx/geometry3d/GeometryLod3D.hx) 可由多个网格共享。每个网格保留独立档位，按主相机投影和实际视口高度估计像素直径。初次按阈值直接选档，后续默认留出 10% 的切换余量。例如 64 像素这档降档需小于 57.6 像素，升档需大于 70.4 像素。构造时第二个参数可调整余量。

- 基础几何须与网格一致。按像素阈值降序添加低模，逐档减少三角形，保持 UV 有无一致，低模不得越出基础包围盒。由调用方提供低模。蒙皮和已经烘焙的静态批次不支持切档。
- 实例组以组中心深度和最大实例缩放估算代表尺寸，整组共用一档。跨度较大的实例应先分块。正交镜头下相同大小的物件与距离无关，缩放视野仍会改变投影尺寸。
- 主场景和阴影使用同一档，档位改变会使对应的阴影缓存失效。包围盒沿用原几何，精确拾取采用最近一次选定的几何。首次选档前和清空 `mesh.lod` 后使用原几何。命中三角形编号对应当前档位。

## 动画降频与姿态复用

```haxe
var rates:AnimationLod3D = new AnimationLod3D(15, 32, 30, 15);
scene.onUpdate = function(dt:Float):Void {
    rates.beginFrame(camera);
    for (model in models) rates.update(model, dt);
};
```

[AnimationLod3D](../src/hx/animation3d/AnimationLod3D.hx) 读取一次相机世界位置，以角色原点的距离选择频率。示例中近于 15 个世界单位时逐帧计算，15 至 32 之间以 30 Hz 为目标，更远以 15 Hz 为目标。`rates.update` 已调用 `model.update`，每次更新只调用其中一个。退出距离控制后将 `model.animation.poseRate` 设回 0 即可恢复逐帧采样。

播放器仍按每次更新推进时间。跳过采样时保留上一姿态和挂点矩阵，循环、完成、过渡及主动跳转会更新姿态。暂停和速度变为零时补齐当前姿态。需要逐帧精确挂点的角色应使用全频。

```haxe
var source:Model3D = asset.instantiate();
var follower:Model3D = asset.instantiate();
follower.poseSource = source;
source.animation.play("Walk");
follower.animation.play("Walk");
scene.addChild(source);
scene.addChild(follower);
scene.onUpdate = function(dt:Float):Void {
    source.update(dt);
    follower.update(dt);
};
```

共享要求相同模型资产与 glTF 场景，先更新来源。片段、实际采样时间严格匹配且双方都未过渡时，复用局部姿态和关节计算结果。每个实例仍有独立的世界变换、挂点、蒙皮矩阵、时间和事件。不同步、切换动作或来源已释放时恢复独立计算。此功能不会自动同步播放器或合并骨骼绘制。

## 观测与对照

[实验室 5.5 对照](http://127.0.0.1:8766/?case=sky&scope=spatial)只在手动点击“开始采样”后执行。见[实验室说明](../samples/3d/performance/README.md)。几何降档统计仅计主场景可见物件。启用 `hxmaker_3d_profile` 后，空间索引测试、跳过、重建及更新叶块数由渲染队列记录。动画由调用方驱动，实验室通过 `poseVersion`、`reusedPose` 和 `animation.skippedPose` 统计，并调用 `scene.stats.profile.addPoses` 汇总到显示帧。

正式对照使用固定镜头和预热。首次构建、首次生成天空图和切场景的耗时不包含在稳态均值内。可在手动预览时移动相机观察边界、投影和细节切换，或点击物件观察拾取。单次点击耗时会受浏览器计时精度影响。
