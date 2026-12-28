# 7.1～7.4 三维查询、角色控制、输入与动画

手动验收场景位于 [三维角色控制示例](../samples/3d/character/README.md)。

分块高度场可使用[9.1 地形碰撞与角色行走](3d-scene.md#91-地形碰撞与角色行走)。控制器和输入接口与箱体、坡道示例一致。

| 范围 | 接口 | 行为 |
| --- | --- | --- |
| 7.1 | `CollisionWorld3D`、`BoxCollider3D`、`RampCollider3D` | 对注册形状进行射线、球体和胶囊重叠、连续扫掠及地面查询，支持碰撞层和触发器筛选 |
| 7.2 | `CharacterController3D`、`FollowCameraController3D` | 胶囊按墙面滑动，沿可行走坡面移动并向下贴地，可选跨台阶；相机跟随任意有效节点的世界位置 |
| 7.3 | `ActionInput3D` | 键盘和调用方转发的触屏、摇杆等来源共享动作名，支持轴、按下和松开边沿及指针增量 |
| 7.4 | `AnimationStateMachine3D`、`AnimationMarker3D` | 按条件切换目标片段并复用现有混合，推进跨越的动画时间点按播放顺序派发 |

## 代理和角色

碰撞形状以 Y 轴为竖直方向。形状查询使用世界单位，胶囊高度含两个半球，控制器的位置代表世界脚底。将显示模型和动画挂到控制器节点下，模型可自行偏移和缩放。控制器节点应使用普通 `Node3D` 作为运动根，绑定和动画加载出的局部变换留在其子节点。

```haxe
var world:CollisionWorld3D = new CollisionWorld3D();
var floor:BoxCollider3D = new BoxCollider3D(20, 1, 20);
floor.offset.y = -0.5;
world.add(floor);

var actor:Node3D = new Node3D();
scene.addChild(actor);
var controller:CharacterController3D = new CharacterController3D(world, actor);
controller.maxSlopeAngle = 43;
controller.stepOffset = 0.25;
```

- `update(dt, horizontalVelocity)` 接收世界水平速度并推进重力，`move(displacement)` 接收单次位移。只有接地时 `jump(speed)` 才会起跳，`teleport` 重置接地与竖直速度。
- `probeGround` 从胶囊中心沿世界负 Y 扫掠，按可行走法线 Y 下限选择可触及的支撑面。命中结果分别提供分离法线 `normal` 和表面法线 `surfaceNormal`。
- 碰撞层用位掩码筛选。普通查询默认忽略触发器，射线、重叠与扫掠可显式包含。碰撞世界借用已注册的代理，销毁世界会注销代理。代理借用节点，允许独立查询脱离显示树的节点。
- 箱体在任意节点变换下取保守世界轴对齐边界。封闭坡道沿局部正 Z 升高，窄相位根据变换后的世界几何求距。查询遍历已注册代理并以包围盒初筛，适用于显式选取的碰撞区域和数量可控的代理。

## 输入与相机

绑定舞台后可使用 `bindKey` 配置键盘动作。触控、手柄或其他输入驱动通过 `setAction` 写入各自的来源，动作值取所有来源的最大值。方向轴相减，`movement` 会约束组合向量长度以保持斜向速度一致。同一帧快速按下并抬起时可同时读取两个边沿。在所有消费者读取后调用 `endFrame()`。舞台失焦会清空动作，其他输入设备断开可释放对应来源。

`FollowCameraController3D` 读取 `targetNode` 的世界位置，将 `targetOffset` 按世界轴叠加。业务可在角色推进后调用 `follow.update(dt)`，通过 `rotate` 和 `zoomBy` 修改环绕参数，使用 `snap` 立即对齐。跟随目标可以是角色、模型挂点或可独立更新的节点。

## 动画时间点

构建 `AnimationClip3D` 时可以传入标记列表。对于 GLB 导入片段，可以用 `player.setMarkers(clipName, markers)` 给当前播放器实例添加标记，多个模型实例可共享片段而各自配置标记。时间以片段相对起点的秒数表示，允许标记起点和终点。

- `play` 或开始混合到新片段时依次派发 `START` 和起点标记。随后按左开右闭区间派发时间点。跨循环时先发送上一轮末尾，再发下一轮起点，同一秒数上的标记保留配置顺序。跨多轮会逐个派发标记，原有 `LOOP` 事件仍合并本次跨越的轮数。
- `seek` 直接定位且不补发标记。混合期间只派发目标片段的标记。动作暂停、速度为零时冻结时间，姿态降频仍逐帧推进时间点。
- `AnimationEvent3D.MARKER` 的 `marker` 提供标记实例，`time` 是该标记的秒数。播放器保留现有回调命令推迟机制，当前批次派发完才处理回调中请求的播放器命令。
- 状态机先按注册顺序选择第一条满足条件的过渡，然后更新播放器。由状态机驱动时，每帧调用一次 `machine.update(dt)`。
