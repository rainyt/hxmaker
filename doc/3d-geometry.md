# 5.2 与 5.3 · 几何提交、实例化与静态合批

三种方式都通过原来的三维主场景绘制。索引复用降低顶点存储和运算量，实例化及静态合批减少提交次数。普通 Mesh3D 不会自动改为实例组或静态批次。

## 5.2 索引几何

```haxe
var geometry:Geometry3D = new Geometry3D([
    -1., -1., 0., 1.,  1., -1., 0., 1.,
     1.,  1., 0., 1., -1.,  1., 0., 1.
], null, null, null, [0, 1, 2, 0, 2, 3]);
```

- 每个顶点仍为 x、y、z、亮度。原有不传索引的构造方式继续可用。索引为最后一个参数，按三角形顺序提供。索引范围必须落在顶点数组内。
- `vertexCount` 表示存储的顶点数量，`elementCount` 表示提交的元素数量。前例分别为 4 和 6。三角形数量为 `elementCount / 3`。遍历几何时用 `geometry.indexAt(i)` 取得第 i 个绘制元素对应的顶点编号。
- 内置长方体每个面保留四个顶点以保持硬边，平面共用四个顶点，球体复用经线接缝与两极。未提供法线的自定义索引几何按相邻面加权生成法线，硬边需要拆开顶点。
- GLB 以源索引为准，按首次引用顺序紧凑排列，保留 UV 接缝、硬边和不同权重。缺少法线的 GLB 延续逐三角形面法线。无重复引用的 GLB 图元无需索引。蒙皮、阴影、合批区间和射线拾取使用一致的三角形顺序。
- OpenFL 后端在每个上传批次中重映射索引。最多 65535 个顶点时选用 16 位，保留最大索引值供图元重启。更大批次在支持的设备使用 32 位，缺少相应能力时展开为 drawArrays。设置 `scene.useIndices = false` 可强制对照展开路径，改变该设置会触发几何缓冲重建。它不改变 CPU 层的三角形编号。

## 5.3 重复物件

```haxe
var group:InstancedMesh3D = new InstancedMesh3D(Geometry3D.box(), new Material3D(), 1000);
var matrix:Matrix3D = new Matrix3D();
for (i in 0...1000) {
    matrix.rawData[12] = (i % 40) * 1.2;
    matrix.rawData[14] = Std.int(i / 40) * 1.2;
    group.addInstance(matrix, 0x8ec451);
}
scene.addChild(group);
group.setColorAt(12, 0xf5bc49);
group.getTransformAt(12, matrix);
matrix.rawData[13] = 0.2;
group.setTransformAt(12, matrix);
```

每个实例在一份连续数组中占用 64 字节，保存三行仿射变换和 RGB 乘色。整个组共享材质及几何。首次分配按容量计算，之后根据版本只上传从最早变动项到最晚变动项的连续区间。仅改变一项时上传 64 字节。主场景和阴影共享同一个设备缓冲。分散的大量修改建议按地图区块组织成独立的组。

- `addInstance` 返回从零开始的编号。容量固定，`removeAt` 用末项填洞，返回被搬移的旧编号；删除末项返回 -1。业务 ID 映射要同步更新。`clearInstances()` 清空有效数量。
- 组的局部包围盒按 64 项缓存。更新变换时重算发生变化的块并合并块范围，改变颜色不会使包围盒失效。视锥裁剪单位为整个组，拾取会在组内进一步筛选块和每个实例。命中时读取 `hit.instanceIndex`。
- 面向同一静态几何的重复物件。独立骨骼动画仍走蒙皮合批路径。建议使用不透明或透明裁剪材质。半透明实例仅按组排序，组内按存入顺序绘制。
- WebGL 2 和具备相应能力的原生 GL 使用原生实例化，WebGL 1 可使用 ANGLE_instanced_arrays。不具备硬件支持、顶点槽不足或实例程序编译失败时回退逐实例绘制。硬件与回退路径分别计数。
- 采用手动重绘时，修改节点或实例后调用 `scene.requestRender()`。

## 静态几何

```haxe
var chunks:Array<StaticBatch3D> = StaticBatch3D.build(sources, 16);
for (chunk in chunks) scene.addChild(chunk);
```

`sources` 为静止的普通网格数组。可合并不同几何，按共享材质对象、UV 布局、阴影与拾取开关、裁剪状态和 XZ 位置分组。第二个参数以世界单位计量，零表示不按空间切分。位置、法线及索引只在构建时烘焙，世界矩阵必须可逆。返回值使用世界坐标，应挂到无额外变换的根节点。源网格不会被修改或自动移除，不能同时显示两套内容。

拾取返回的 `hit.partIndex` 对应构建时输入数组的下标，`hit.triangle` 是合并后网格的三角形编号。后续移动源网格不会改变已烘焙的批次。需要改变单个部件时重建所在区块，或改用实例化。处理共面且对绘制顺序敏感的物体时保留原网格。静态合批会复制变换后的几何，对大量重复的高面数模型应优先考虑 GPU 实例化。

## 性能对照

[性能实验室](../samples/3d/performance/README.md) 提供三种几何提交方式、索引开关和区块边长。场景中的区块边长以格数计量。示例中按网格行列先分区，再对各区块调用静态合批或创建实例组。

- `scene.stats.indexedDrawCalls`、`instancedDrawCalls` 仅统计主场景，两者可以重叠。阴影仍计入 `shadowDrawCalls`。
- `hardwareInstances`、`fallbackInstances` 统计实际提交的实例数。可见和剔除数量按整个提交组包含的逻辑物件计数，不代表每个物件都逐一做了视锥测试。
- 性能构建提供 `residentVertices`、`indexBytes`、`instanceBytes`、`indexUploadBytes`、`instanceUploadBytes`。驻留顶点按实际上传的几何缓冲计算，不随同一几何的实例数相乘。比较性能需同时查看 CPU、GPU、绘制次数、三角形数和显存，尤其注意大区块可能导致额外的离屏绘制。

## 6.3 可选顶点色与第二套 UV

`Geometry3D` 在原参数后追加 `colors` 和 `uvs1`。顶点色可传每顶点 3 或 4 项的线性浮点数，分量范围为 0～1。RGB 会补齐 alpha。第二套纹理坐标每顶点两项。GLB 导入支持 `COLOR_0` 的 VEC3、VEC4 和 `TEXCOORD_1` 的 VEC2，支持浮点或归一化无符号字节、短整型。

静态合批和骨骼批处理按属性是否存在分组。镜像变换烘入静态网格时同步修正三角形绕序。使用顶点色或第二套 UV 才需要相应的 GPU 顶点流。详见[材质与合批说明](3d-lighting.md#顶点色和烘焙光照)。
