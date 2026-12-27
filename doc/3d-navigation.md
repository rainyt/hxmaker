# 7.5 三维导航与路径查询

[手动示例](../samples/3d/navigation/README.md)把网格和路点放在同一块场地。两种地图共用 `hx.navigation3d.NavMap3D` 的同步 A* 查询和 `NavAgent3D` 的运动控制。所有位置使用世界坐标，Y 代表角色脚底高度。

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
