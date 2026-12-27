# 6.5 相机面片、贴花、风场和水面

[湖心灯塔](http://127.0.0.1:8766/?case=effects&scope=effects) 展示两种植被面片、浮叶贴花和湖面。示例资源和交互位于 [LakeGallery.hx](../samples/3d/performance/Source/LakeGallery.hx)。使用启用 `hxmaker_3d` 的配套 hxmaker 和 hxmaker-openfl。

## 面向相机的实例

[BillboardBatch3D](../src/hx/display3d/BillboardBatch3D.hx) 继承 [InstancedMesh3D](../src/hx/display3d/InstancedMesh3D.hx)。同一组共用单位面片和材质，以底边中心为锚点。以下假定 `scene` 已挂接，`grassTexture` 为带透明通道的纹理。

```haxe
var grassMaterial:Material3D = new Material3D();
grassMaterial.texture = grassTexture;
grassMaterial.alphaCutoff = 0.38;
var grass:BillboardBatch3D = new BillboardBatch3D(grassMaterial, 512, true);
grass.windResponse = 0.8;
var id:Int = grass.add(1, 0, -2, 0.6, 0.9, 0xb3de72);
scene.addChild(grass);
var wind:Wind3D = new Wind3D(1, 0.32);
wind.strength = 0.25;
scene.wind = wind;
```

- `upright = true` 保持世界 Y 轴竖直，适合草木。设为 `false` 时使用当前相机的右轴和上轴。主视图和副视图各自展开面片。
- `add` 和 `moveAt` 使用组内坐标和尺寸。旋转镜头和推进风场只更新着色器参数。颜色更新、移除补位、分块裁剪与硬件实例化回退沿用[实例组规则](3d-geometry.md)。面片默认不参与拾取与投影，组包围盒预留了朝向和风偏移空间。
- 每次场景更新调用一次 `wind.update(dt)`，时间单位为秒。[Wind3D](../src/hx/effect3d/Wind3D.hx) 的 `setDirection(x, z)` 设置水平风向，`frequency` 控制空间频率，`speed` 控制相位速度。顶端位移系数为风力与组响应的乘积，上限为面片高度的一半。底边固定。风场为空或响应为零时使用无风程序。

## 表面贴花

[DecalBatch3D](../src/hx/display3d/DecalBatch3D.hx) 在指定位置沿法线建立切平面，可给平地、墙面或水面加标记。输入点和法线均使用组内坐标。以下示例在水平面放置一张旋转 30 度的贴花。

```haxe
var leaf:Material3D = new Material3D();
leaf.texture = leafTexture;
leaf.alphaCutoff = 0.4;
var decals:DecalBatch3D = new DecalBatch3D(leaf, 64);
decals.offset = 0.04;
decals.add(2, 0, 1, 0, 1, 0, 0.55, 0.55, 30, 0x8cc364);
scene.addChild(decals);
```

偏移沿归一化法线生效，用于避免深度冲突。贴花不会自动包裹曲面或裁剪超出表面边缘的部分。软透明贴花可设置 `blendTextureAlpha`，透明排序以组为单位。默认关闭拾取和阴影投射。

## 水面与镜像捕获

[WaterSurface3D](../src/hx/display3d/WaterSurface3D.hx) 使用 [6.3 材质扩展](3d-lighting.md) 计算世界空间波面法线、掠射角反光、主光高光和一次扩散冲击。水面需保持水平，场景需要 `Environment3D`。反射使用 [6.4 副视图](3d-views.md)，只把需要捕获的岸上节点放入 `shore`。

```haxe
var shore:Node3D = new Node3D();
scene.addChild(shore);
var water:WaterSurface3D = new WaterSurface3D(80, 80);
scene.addChild(water);
water.enableReflection(scene, shore, 480, 270, 2);
water.ripple(1.2, 2.0);
scene.onUpdate = function(dt:Float):Void {
    wind.update(dt);
    water.update(dt, camera);
};
```

- 在主镜头移动后调用 `water.update(dt, camera)`。时间为零也会同步镜头。手动重绘模式下由调用方请求场景重绘。
- `waveStrength` 控制法线起伏，`speed` 控制波浪速度。波纹使用世界 XZ 坐标，最近一次冲击替换上一次，约 2.4 秒衰减。效果改变着色与倒影，拾取和轮廓保持平面。
- 反射默认关闭。启用后按水面高度镜像相机位置与视线，支持透视和正交。反射子树应与水面分开，不自动裁掉水下几何。降低刷新频率会在镜头运动时保留较早的倒影。关闭或移除水面前调用 `water.disableReflection()` 释放独立目标。
- `scene.stats.billboardInstances`、`windInstances`、`decalInstances` 只计主画面实际提交的实例。风动数包含在面片数内。反射的提交和目标字节计入 `viewDrawCalls`、`viewBytes`。设备降级查看 `extensionWarning`、`customWarning` 和 `viewWarning`。

## 2026-12-27 桌面画面检查

在 Apple M1 Pro 的 Chrome WebGL 2 环境下检查了 960 × 540 预览。修正岩石、远山、草丛和浮叶生成公式中的取余顺序，避免尺寸随实例序号增长。透明区域延续纹理底色以消除黑边。水面在反射纹理边界内只减小波纹偏移，避免边缘出现亮度突变。

默认机位能同时看到塔尖和倒影。侧上方与低机位检查了栈桥、浮叶和倒影。关闭风、波浪和涟漪后，同机位两次截图一致。打开风场后，390 个面片及其倒影随风变化。点击水面可触发扩散环。此次未运行性能套件，移动端和小游戏仍待验收。
