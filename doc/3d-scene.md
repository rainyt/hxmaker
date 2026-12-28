# 场景、预制体与分块地形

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

## 9.1 地形碰撞与角色行走

把 [TerrainCollider3D](../src/hx/collision3d/TerrainCollider3D.hx) 注册到 [CollisionWorld3D](../src/hx/collision3d/CollisionWorld3D.hx) 即可让现有[角色控制器](3d-character.md)在分块高度场上行走。一片地形只需一个代理。以下示例假定已有 `scene:Scene3D` 和 `terrain:Terrain3D`，场景根使用默认变换。

```haxe
import hx.collision3d.CollisionHit3D;
import hx.collision3d.CollisionWorld3D;
import hx.collision3d.TerrainCollider3D;
import hx.controls3d.CharacterController3D;
import hx.display3d.Node3D;
import hx.geom.Bounds3D;
import hx.geom.Ray3D;
import hx.geom.Vector3D;

var world:CollisionWorld3D = new CollisionWorld3D();
var ground:TerrainCollider3D = world.add(new TerrainCollider3D(terrain));
var bounds:Bounds3D = ground.getWorldBounds();
var start:Vector3D = new Vector3D(bounds.x, bounds.y + bounds.halfY + 1, bounds.z);
var hit:CollisionHit3D = world.raycast(new Ray3D(start, new Vector3D(0, -1, 0)));
if (hit == null) throw "未找到出生点";

var actor:Node3D = scene.addChild(new Node3D());
var controller:CharacterController3D = new CharacterController3D(world, actor);
controller.maxSlopeAngle = 42;
controller.teleport(hit.point);
controller.move(new Vector3D());
var velocity:Vector3D = new Vector3D();
// 在场景更新中先写入水平速度，再调用一次 controller.update(dt, velocity)。
```

- 代理使用世界坐标，支持地形与父节点平移及代理自身的 `offset`。合成后的世界变换含旋转、缩放或剪切时会报错。不要单独移动、替换或移除地形生成的区块。
- 修改高度后，`heightAt` 立即读取新采样。碰撞、拾取和渲染使用最近一次成功 `flush()` 的区块。建议按批编辑，提交后再推进控制器。手动重绘场景还需调用 `scene.requestRender()`。
- 射线、球体与竖直胶囊重叠、扫掠、地面探测沿用原有层掩码和触发器规则。扫掠按路径经过的行筛选格子，对两片三角形分别求最早接触。坡度采用几何面法线，接缝处的分离法线可能与坡度法线不同。
- 高度场只有表面，边缘没有围墙或底板。中心线穿入地表时优先向上恢复。一次编辑若把整个角色埋到表面以下，应从上方重新投射并调用 `teleport`。脚底高度还受到胶囊半径、坡度和安全间距影响。
- 同一地形的代理共享区块高度范围，局部提交只更新涉及的区块及其上级范围。退出时先释放控制器，再调用 `ground.dispose()` 注销代理，最后释放自建的碰撞世界。单独释放碰撞世界只注销代理。移除最后一个代理的高度缓存需要调用该代理的 `dispose()`。

### 高地示例手动验收（待执行）

在 [scene 示例](../samples/3d/scene/)目录构建并启动 HTML5 页面。

```sh
haxelib run openfl build html5
python3 -m http.server 8769 --bind 127.0.0.1 --directory Export/html5/bin
```

打开[场景页面](http://127.0.0.1:8769/)，点击「角色试走」。默认工具为[点击寻路](3d-navigation.md#92-地形导航与动态障碍)，也可直接使用键盘或方向按钮手动移动。GLB 机器人与地形、临时路障及已启用的树干和山屋碰撞。交互开关、门前触发区和标记导航见 [9.3 场景交互配置](3d-interactions.md)。

| 操作 | 预期结果 |
| --- | --- |
| 用 WASD、方向键或页面方向按钮横穿高地，往返左后方山坡 | 跨区块和对角线时连续行走，缓坡可上下，停下后保持接地 |
| 在前方同一点连续抬高数次后向坡顶移动 | 超过 42° 的坡面限制上行。降低坡度后可继续通过 |
| 站立时在脚下抬高一次，随后降低一次 | 提交后角色脱离重叠，地面降低时贴地或下落，脚底高度随之更新 |
| 按空格或点跳跃，切换窗口再返回，走出地形边缘 | 起跳时不吸回地面，失焦后输入清空，越界下落后自动复位。R 或「复位」可主动返回起点 |
| 试走中导出场景、往返加载、反复开关试走 | JSON 不包含临时角色。往返加载保留地形并重新生成一个角色，结束试走后仍可正常编辑 |
| 在项目中对照同一世界射线的场景拾取与地形命中 | 仅比较地形表面且代理偏移为零时，提交前两者保持旧高度，提交后同步。再检查父节点平移、末行不足整块及层筛选 |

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
| `interactions` | [可选的场景交互配置](3d-interactions.md)，通过节点 ID 绑定碰撞、触发区域和导航标记 |
| `geometries` / `lods` | 顶点按 x、y、z、亮度四项排列，另存索引、法线、UV、UV1、切线、顶点色与细节层级 |
| `materials` / `textures` | 材质参数和贴图索引。普通纹理保存 Base64 RGBA8 与采样参数，渲染纹理保存尺寸 |
| `camera` / `views` | 主相机 ID，副视图的相机、子树、渲染目标、窗口和刷新设置 |
| `environment` / `wind` / `post` | 主光、局部光、天空、雾、风场和后处理参数 |

支持普通网格、实例组、静态合批部件、面片组、贴花、独立区块和地形。自定义着色器、水面和显式反射探针材质会提示由项目重建。运行时回调、粒子状态、IBL 烘焙缓存、设备画质、碰撞和导航控制器由宿主项目接入。
