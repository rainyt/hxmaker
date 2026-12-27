# 8.x 场景、预制体与分块地形

[场景示例](http://127.0.0.1:8769/)提供地形编辑、预制体放置、JSON 导入导出和往返加载。[Blender 导出脚本](../tools/blender/export_scene.py)使用同一文件格式。

## 场景与引用

`hx.scene3d.SceneAsset3D` 是可以反复实例化的资产。`capture` 接收场景、主相机、节点标识表和可选的外部模型表。保存后可以直接实例化，也可以写入 JSON。主相机可以放在场景树内或作为独立节点。

```haxe
var ids:Map<String, Node3D> = ["main" => camera, "ground" => terrain];
var source:SceneAsset3D = SceneAsset3D.capture(scene, camera, ids);
var json:String = source.toJson();
var loaded:SceneInstance3D = SceneAsset3D.parse(json).instantiate();
var restored:Terrain3D = cast loaded.getNode("ground");
Hxmaker.setScene3D(loaded.scene, loaded.camera);
```

- 节点的 `name` 可以重复，引用使用文件内唯一的字符串 ID。未指定 ID 的节点按遍历顺序分配。实例化后可以调用 `loaded.bindNode(id, node)` 为新挂接的节点分配标识，`loaded.capture()` 再次保存时沿用已有标识。
- 加载先建立节点表，再绑定父子关系、主相机、副视图相机、视图子树、模型挂点和姿态来源。支持前向引用。重复 ID、悬空引用、循环层级、错误的资源下标和无效矩阵会在解析或实例化时报告错误。
- 直接读取文件可使用 `Assets.loadString("assets/level.json")`，加载完成后调用 `SceneAsset3D.parse(assets.getString("level"))`。已有 GLB 通过 `Assets.loadModel` 加载，将同一份 `Map<String, ModelAsset>` 传给 `capture` 的第四个参数和 `parse` 的第二个参数。文件中的模型键由项目定义。
- GLB 的层级、蒙皮和动作来自原模型资产，普通挂件通过模型节点索引恢复。保留模型的场景编号、GPU 蒙皮开关与姿态共享来源。模型内部的临时姿态、播放进度与实例材质覆盖由项目重新应用。
- 用新实例替换显示内容后，调用旧实例的 `dispose()`，它会释放自己创建的场景、模型和渲染纹理。外部模型资产仍由调用方管理。

## Prefab

`Prefab3D.capture` 保存以指定节点为根的子树和局部变换。预制体中的节点引用应位于导出范围内。实例的 `root` 可直接挂到普通节点，`scene` 为空。

```haxe
var template:Prefab3D = Prefab3D.capture(tree, ["crown" => crown]);
var left:SceneInstance3D = template.instantiate(scene.root);
var right:SceneInstance3D = template.instantiate(scene.root);
right.root.x += 3;
var leaves:Mesh3D = cast right.getNode("crown");
leaves.color = 0x8eb65a;
var saved:String = template.toJson();
var imported:Prefab3D = Prefab3D.parse(saved);
```

同一资产创建的实例共用静态几何和普通纹理。每个实例独立分配节点、材质、渲染目标和实例缓冲。同一实例内引用同一材质编号的网格仍共享材质。地形拥有自己的高度和可编辑区块。

## 地形与网格区块

`Terrain3D` 的列沿局部 +X，行沿局部 +Z，高度沿 +Y。前两个参数为格子数，采样点按行排列，数量为 `(columns + 1) * (rows + 1)`。最后一行和最后一列可形成不满指定尺寸的区块。

```haxe
var terrain:Terrain3D = new Terrain3D(64, 48, 0.25, 8);
scene.addChild(terrain);
terrain.setHeight(8, 8, 1.2);
terrain.setRegion(9, 8, 2, 2, [1.0, 0.8, 0.7, 0.6]);
var rebuilt:Int = terrain.flush();
var localHeight:Null<Float> = terrain.heightAt(2.1, 2.2);
scene.requestRender();
```

`setHeight` 和 `setRegion` 更新采样并标记受影响的区块。边界共享顶点和中心差分法线的相邻采样一并更新。连续编辑后调用一次 `flush()`，返回实际重建数量。高度查询直接使用最新采样，显示和射线拾取在提交区块后同步。`heightAt` 使用与渲染三角形一致的插值，范围外返回 null。场景使用手动重绘时由调用方请求刷新。

`chunkAt(column, row)` 返回稳定的区块节点。高度场持久化尺寸、采样、区块大小和共享材质，派生区块可由这些数据重建。自定义挂件放在地形节点下。独立网格可使用 `MeshChunk3D` 和 `replaceGeometry` 局部替换几何，保留节点、变换和材质，并通知空间索引更新包围盒。

## Blender 工具链

在仓库根目录执行。Blender 可以从命令行指定输入文件、输出路径和导出范围。

```sh
blender -b level.blend --python-exit-code 1 -P tools/blender/export_scene.py -- assets/level.json
blender -b pine.blend --python-exit-code 1 -P tools/blender/export_scene.py -- assets/pine.json --prefab --selected
```

默认导出当前场景。`--selected` 只处理选中对象，缺失父对象时保留世界变换。`--prefab` 输出以普通容器为根的预制体。脚本将 Blender 坐标转换为 `(x, z, -y)`，使用列主序矩阵，输出当前求值帧的静态三角形、分离法线、活动 UV、材质槽、直接连入基础色的图片和基础 PBR 数值。链接副本在没有修改器和形态键时共用几何。场景还可携带透视或正交相机、一盏太阳灯、至多三盏点光或聚光。灯光强度为近似映射。复杂节点网络需预先烘焙，骨骼动画采用 GLB 资产引用。

在示例页导入场景可替换当前内容。文件没有主相机时，预览相机按可见网格范围取景。导入预制体后，在示例高地上点击放置。场景缺少地形时，可以在可拾取模型表面点击放置，点击位置对应预制体原点。页面支持自包含的 JSON，外部 GLB 映射由宿主项目提供。

## 文件约定

版本 1 使用 `format = "hxmaker.scene"`，`kind` 为 `scene` 或 `prefab`。文件只包含通用数据。节点使用字符串 ID，资源表使用从零开始的整数下标。

| 字段 | 内容 |
| --- | --- |
| `nodes` | 单根层级，含节点类型、父节点 ID、名称、局部变换、可见性与资源引用 |
| `bindings` | 被引用的模型挂点、模型网格和地形区块使用所属节点 ID 与内部索引定位，加载时复用生成的节点 |
| `geometries` / `lods` | 顶点按 x、y、z、亮度四项排列，另存索引、法线、UV、UV1、切线、顶点色与细节层级 |
| `materials` / `textures` | 材质参数和贴图索引。普通纹理保存 Base64 RGBA8 与采样参数，渲染纹理保存尺寸 |
| `camera` / `views` | 主相机 ID，副视图的相机、子树、渲染目标、窗口和刷新设置 |
| `environment` / `wind` / `post` | 主光、局部光、天空、雾、风场和后处理参数 |

支持普通网格、实例组、静态合批部件、面片组、贴花、独立区块和地形。自定义着色器、水面和显式反射探针材质会提示由项目重建。运行时回调、粒子状态、IBL 烘焙缓存、设备画质、碰撞和导航控制器由宿主项目接入。
