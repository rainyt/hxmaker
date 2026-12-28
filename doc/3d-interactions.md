# 9.3 场景交互配置

[场景和预制体](3d-scene.md)可以携带箱体、坡道、高度场、触发区域及导航标记。每条配置由文件内的节点 ID 和节点上的交互键共同定位。同一节点可以同时拥有实体、触发器和多个导航标记。节点名称可以重复。

## 在 Haxe 中配置

先为节点声明交互，再捕获场景或预制体。下面的门柱和门前触发区共用一个节点。实体位于原点，入口标记和触发器位于局部正 Z 方向。

```haxe
import hx.collision3d.CollisionWorld3D;
import hx.display3d.Node3D;
import hx.geom.Vector3D;
import hx.scene3d.Prefab3D;
import hx.scene3d.SceneInstance3D;
import hx.scene3d.SceneInteraction3D;

var door:Node3D = new Node3D();
SceneInteraction3D.box(door, "wall", new Vector3D(2, 2, 0.4), new Vector3D(0, 1, 0));
SceneInteraction3D.box(door, "near", new Vector3D(2, 2, 1.2), new Vector3D(0, 1, 1.3), true);
SceneInteraction3D.marker(door, "entry", new Vector3D(0, 0, 1.3));

var prefab:Prefab3D = Prefab3D.capture(door, ["door" => door]);
var world:CollisionWorld3D = new CollisionWorld3D();
var parent:Node3D = new Node3D();
var left:SceneInstance3D = prefab.instantiate(parent, world);
var right:SceneInstance3D = prefab.instantiate(parent, world);
right.root.x = 5;
var target:Vector3D = right.getInteraction("door", "entry").worldPoint();
left.getInteraction("door", "wall").enabled = false;
var json:String = left.capture().toJson();
left.dispose();
// 右侧实例仍保留自己的实体和触发器。
right.dispose();
world.dispose();
```

- 配置工厂见 [SceneInteraction3D](../src/hx/scene3d/SceneInteraction3D.hx)。尺寸和偏移使用节点局部坐标。箱体以中心定位，旋转后使用保守的世界轴对齐包围盒。坡道以底面中心定位，沿局部正 Z 升高。高度场使用 `SceneInteraction3D.terrain(terrain, "ground")`，遵循[地形平移限制](3d-scene.md#91-地形碰撞与角色行走)。
- 标记的 `worldPoint()` 按当前父子变换计算位置。地形寻路使用其世界 X、Z 查询 `NavTerrain3D.cellAt`，高度由地形确定。导航标记本身不阻挡运动，也不创建路径或控制器。
- 触发器注册时使用 `isTrigger = true`。普通运动和导航会忽略触发器。可在 `world.overlapCapsule(center, radius, height, mask, true)` 的结果中按代理引用匹配 `item.collider`，由项目比较相邻帧的重叠状态。不同实例可以有同名触发器。
- 在实例上通过 `item.enabled` 调整开关，已绑定的代理会同步变化。对 [9.2 导航图](3d-navigation.md#92-地形导航与动态障碍)调用一次 `map.sync()` 后再推进代理。仅切换节点可见性不改变碰撞。
- `instance.capture()` 保存当前节点上的描述和开关。新增形状或修改布局时，重新捕获后再实例化。直接修改运行时碰撞对象的参数不会重写配置。

## 实例与释放

`asset.instantiate()` 和 `prefab.instantiate(parent)` 只恢复配置。需要碰撞时可传入 `asset.instantiate(world)`、`prefab.instantiate(parent, world)`，也可以在挂好父节点后显式调用 `instance.bindInteractions(world)`。绑定前先设置最终变换，特别要留意地形父级的缩放。绑定中途出错会注销本次已创建的代理。

[SceneInstance3D](../src/hx/scene3d/SceneInstance3D.hx) 的 `interactions` 枚举从当前资产加载的配置，`getInteraction(nodeId, key)` 查找一项，缺失时返回空值。重复绑定同一世界不会重复注册。更换或清空世界前先调用 `unbindInteractions()`，此操作保留节点与配置。

独立放置的预制体由各自实例管理。卸载前先释放使用这些代理的导航和控制器，依次对独立预制体和场景调用 `dispose()`，最后释放自建世界。仅从显示树摘下节点不会自动注销碰撞。捕获整个场景时，写入器会为多个预制体副本分配场景内唯一的节点 ID。再加载时这些配置属于整张场景。永久删除合并后的某棵子树时，先调用 `sceneInstance.removeInteractions(subtree)` 再移除节点。

## JSON 格式

沿用 `hxmaker.scene` 版本 1。顶层可选数组 `interactions` 中的 `node` 引用 `nodes` 或 `bindings` 中的 ID。无配置的文件省略此数组。下面是一个节点上两条配置的示例。

```json
{
  "interactions": [
    {"node":"door","key":"near","kind":"box","size":[2,2,1.2],"offset":[0,1,1.3],"trigger":true},
    {"node":"door","key":"entry","kind":"marker","offset":[0,0,1.3]}
  ]
}
```

| 字段 | 约定 |
| --- | --- |
| `node`、`key` | 非空字符串。重复的节点与键组合、悬空节点引用会在实例化时报告错误 |
| `kind` | `box`、`ramp`、`terrain`、`marker`。每个地形只允许一条高度场配置 |
| `size` | 箱体和坡道必填，按 X、Y、Z 排列的三个正有限数值 |
| `offset` | 默认零向量，按 X、Y、Z 排列 |
| `layer`、`trigger` | 碰撞层为非零整数位掩码，默认 1。箱体和坡道可用布尔开关设为触发器，默认关闭 |
| `enabled` | 布尔值，默认开启。关闭后仍保留配置 |

## Blender 自定义属性

在网格或空物体的「物体属性 → 自定义属性」中设置下表字段，然后使用[现有导出命令](3d-scene.md#blender-工具链)。一个物体可同时声明一个形状和一个标记。其他形状可用子级空物体表达。普通场景导出和 `--prefab`、`--selected` 共用这套处理。

| 属性 | 用法 |
| --- | --- |
| `hx_id` | 可选稳定节点 ID，未指定时沿用基于物体名的 ID。不同物体不得重名，保留 `root` 和 `mesh/` 前缀 |
| `hx_collider`、`hx_key` | 形状填 `box` 或 `ramp`。键默认使用形状名 |
| `hx_size`、`hx_offset` | Blender 局部 XYZ 数值数组。默认采用求值后的局部包围盒，空物体按显示尺寸的两倍取边长。平面应提供明确厚度 |
| `hx_trigger`、`hx_enabled`、`hx_layer` | 触发器、启用开关、碰撞层。默认关闭触发器、启用碰撞、层为 1 |
| `hx_marker`、`hx_marker_offset`、`hx_marker_enabled` | 标记键、局部偏移和启用开关。默认位于物体原点并启用 |

[导出器](../tools/blender/export_scene.py) 将位置转换为 `(x, z, -y)`，尺寸转换为 `(x, z, y)`。物体缩放由节点矩阵承担。坡道高端对应 Blender 负 Y 方向。网格不会自动转换成可编辑高度场。

## 高地示例手动验收（待执行）

按[启动步骤](3d-scene.md#高地示例手动验收待执行)构建新版页面。高地使用树干、山屋、地形、门前触发器和入口标记演示配置。临时红色路障仍只在试走期间存在。

1. 进入「角色试走」，选择「山屋入口」并点击「前往标记」。检查角色绕开树干和山屋，进入门前时显示区域名称，手动走出后显示离开提示。
2. 放置两个松树副本，用右侧配置列表分别切换树干碰撞。检查画面中的树仍然存在，角色只绕开启用的树干。
3. 选择「移除预制体」点击一棵树底部。确认另一棵树仍阻挡。执行「往返加载」，确认配置数和开关状态一致，再删除已合并的实例。
4. 重复开启与结束试走，并导入没有 `interactions` 的旧场景。检查角色、临时路障和触发提示没有重复，旧地形仍能试走。
5. 在 Blender 中用一个缩放的网格和带标记的子级空物体导出预制体，放置两份。检查局部尺寸、偏移、障碍和标记指向各自实例。
