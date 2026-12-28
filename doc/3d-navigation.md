# 三维导航与路径查询

[导航示例](../samples/3d/navigation/README.md)展示规则网格和路点，[高地示例](../samples/3d/scene/)展示分块地形。三种地图共用 `hx.navigation3d.NavMap3D` 的同步 A* 查询和 `NavAgent3D` 的运动控制。所有位置使用世界坐标，Y 代表角色脚底高度。

## 9.2 地形导航与动态障碍

[NavTerrain3D](../src/hx/navigation3d/NavTerrain3D.hx) 借用已注册的 [TerrainCollider3D 和角色控制器](3d-scene.md#91-地形碰撞与角色行走)。下例假设地形、角色和路障属于同一碰撞世界，`goalX`、`goalZ` 为点击地面的世界坐标。

```haxe
import hx.navigation3d.NavTerrain3D;
import hx.navigation3d.NavAgent3D;
import hx.navigation3d.NavNode3D;

var map:NavTerrain3D = new NavTerrain3D(ground, controller);
var agent:NavAgent3D = map.createAgent();
var goal:NavNode3D = map.cellAt(goalX, goalZ);
if (goal != null) agent.setDestination(goal);

scene.onUpdate = function(dt:Float):Void {
    // 在编辑或移动障碍后同步一次。无变化时也可以跳过调用。
    terrain.flush();
    map.sync();
    agent.update(dt);
    scene.requestRender();
};
```

**同步顺序**为地形提交、障碍更新、导航同步、路径查询或推进。若在点击事件中立即规划，应先同步尚未处理的编辑。自动行走时由 `agent.update` 推进控制器，手动接管时先调用 `agent.stop()`，同一帧只调用一次角色更新。退出时依次释放代理、导航图，再释放角色控制器及自建碰撞资源。

| 场景变化 | 同步行为 |
| --- | --- |
| 首次创建、地形平移或角色尺寸、坡度、跨步和贴地参数变化 | 重建整张图，保留原有节点编号与引用 |
| 一次或多次 `terrain.flush()` | 对照区块版本，重采样变更区块及胶囊半径覆盖的相邻区域。未提交的高度不参与寻路 |
| 注册、移动、缩放、禁用、改层或移除障碍 | 对照旧、新世界包围盒，合并覆盖区域。每格根据全部有效障碍判定，重叠障碍移除一个后仍可阻挡 |
| 无变化 | `sync()` 返回零，不重新采样或规划。每批只在节点位置、通行状态或有向连接发生变化时递增一次图版本 |

- 每个地形格对应一个稳定的格心路点。两片三角形均须满足最大坡度，实际脚底高度由竖直胶囊向下扫掠获得。每格用八位记录出边，斜向要求两侧正交格可通行，成本取三维距离。上行检查坡度与跨步，下行结合贴地范围。
- `cellAt` 返回所在格，越界时返回空值。封锁格仍可作为目标保存，开放后代理自动重算。通行状态由地图维护，请通过碰撞体或地形修改，避免直接改写节点。图更新仍使整图旧路径失效。
- 只处理角色碰撞掩码内的有效实体，忽略触发器。除指定地形外，其余代理按世界轴对齐包围盒保守估计占地和净空。水平预留半格、胶囊半径及安全间距。启用跨步时，落地的低箱体可视为单级台阶。窄缝可能被封锁，桥下与桥面等多层通路应另设路点图。
- `sync()` 返回检查格数，`sampledCells` 和 `rebuiltCells` 分别记录最近一次同步重采样和重建出边的格数。同步需检查世界中的碰撞代理。已知无编辑或障碍移动时可跳过。搜索默认上限仍为 4096 个展开节点。

### 高地示例验收（待执行）

按[高地启动说明](3d-scene.md#高地示例手动验收待执行)构建后点击「角色试走」。[示例实现](../samples/3d/scene/Source/HighlandRoute.hx)在第一次使用导航工具时创建地图。

| 操作 | 预期结果 |
| --- | --- |
| 点击山屋前或远处缓坡 | 青色路径点沿地形排列，金球标记目标，接近终点后清除标记 |
| 在路线前方布置红色路障，再用「移动路障」点选新位置 | 机器人绕行。最近放置的障碍移动后旧位置恢复通行，规划次数随有效变化增加 |
| 选择「布置路障」后点击已有路障 | 移除该障碍。角色与复位点周围禁止放置障碍 |
| 从起点先封路，再点击对岸，随后开放 | 保留目标，断路期间停止且不反复规划。开放后自动继续 |
| 在路线前方反复抬高地面形成陡坡，再降低 | 受影响区域更新，绕行或等待恢复。静止时规划次数不增长 |
| 方向键接管、跳跃、停止寻路、往返加载 | 取消原目标，不重复推进角色。导出文件不含机器人、路线或临时路障 |

## 网格

`NavGrid3D` 在 XZ 平面生成固定间距的格子。原点是第一个格子的中心，列沿正 X，行沿正 Z。`cell(column, row)` 和 `cellAt(x, z)` 在越界时返回 null。封锁格仍可通过这两个方法寻址。

```haxe
var grid:NavGrid3D = new NavGrid3D(17, 11, 1, new Vector3D(-8, 0, -5));
var start:NavNode3D = grid.cell(1, 5);
var goal:NavNode3D = grid.cell(15, 5);
var path:NavPath3D = grid.findPath(start, goal);
grid.setBlocked(8, 5, true);
if (!path.isCurrent) path = grid.findPath(start, goal);
```

默认允许八向移动。斜向通行要求目标和两侧正交格均开放，成本为格长乘以根号二。将 `diagonal` 设为 false 后只使用四个正交方向。网格在展开节点时计算邻居，查询最近接入点时只扫描距离范围内的候选区域。

## 路点图

`NavGraph3D` 支持任意高度的显式路点。`connect` 创建单向边，重复连接会返回已有边。`connectBoth` 返回两条独立的有向边。成本默认为三维距离，也可以设置非负有限值。自定义低成本边会缩小启发式下界，零成本通路可使搜索退化为 Dijkstra。

```haxe
var graph:NavGraph3D = new NavGraph3D();
var west:NavNode3D = graph.addNode(new Vector3D(-1, 0, 0), "西侧");
var east:NavNode3D = graph.addNode(new Vector3D(1, 0, 0), "东侧");
var gate:Array<NavEdge3D> = graph.connectBoth(west, east);
for (edge in gate) edge.enabled = false;
var path:NavPath3D = graph.findPath(west, east);
```

`nearest(position, maxDistance, filter)` 可以按距离和自定义条件选择启用的接入点。业务负责确定格子是否可通行，路点间的宽度、坡度、净空和高度差应满足角色控制器的运动能力。门或其他障碍变化时，将碰撞体开关与格子、节点或对应边的通行状态一起更新。

## 路径和重算

`findPath(start, goal, maxVisited)` 默认最多展开 4096 个节点。结果包含图版本、展开数量、成本、节点编号和位置快照。起点和终点均包含在成功路径中。

| 状态 | 含义 |
| --- | --- |
| `FOUND` | 找到最短路径 |
| `INVALID_START`、`INVALID_GOAL` | 节点缺失、禁用或归属其他地图 |
| `UNREACHABLE` | 搜索已穷尽，目标不可达 |
| `SEARCH_LIMIT` | 已用完展开预算，尚无法判定可达性 |

图的节点位置、连接、成本或通行规则变化时，版本递增，历史路径的 `isCurrent` 变为 false。快照仍可读取。地图以整张图为单位失效，重复写入相同开关值会保留当前版本。

```haxe
var agent:NavAgent3D = new NavAgent3D(grid, controller);
agent.speed = 2.2;
agent.setDestination(goal);
scene.onUpdate = function(dt:Float):Void {
    var movement:CharacterMoveResult3D = agent.update(dt);
};
```

- 代理借用 [CharacterController3D](3d-character.md)。默认用高度差和胶囊扫掠检查当前位置到首个路点的接入段，也可以提供 `canAttach`。指定起点时仍检查接入。跟随期间由代理每帧推进一次控制器。
- `pause()` 保留目标，`resume()` 继续移动，`stop()` 清空路径和目标。运动持续受阻超过 `blockedTimeout` 后进入 `BLOCKED`，可更新通路并调用 `repath()`。
- 默认自动重算。代理在下一次正时间步更新时合并处理图版本变化。重算保留暂停状态。断路时进入 `NO_PATH` 并保留目标，图再次变化后重试。关闭 `autoRepath` 时，过期路线进入 `STALE` 并停止水平移动，调用 `repath()` 恢复规划。
- `planCount` 统计规划请求，包括失败的请求。接入失败时 `path` 可为空，具体原因由 `failureReason` 提供。
- 释放时先调用 `agent.dispose()`，再由拥有者释放控制器、导航图和碰撞世界。导航图销毁后，历史路径同步过期。
