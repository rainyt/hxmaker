# hxmaker
一个追求快速开发、渲染性能的游戏引擎。它可以自由实现游戏引擎渲染后端，从而实现渲染到其他引擎上。

核心引擎逻辑使用 Haxe 编写，通过 `IEngine` 接口与渲染后端解耦，OpenFL 后端由独立的 [hxmaker-openfl](https://github.com/rainyt/hxmaker-openfl) 库提供。

# 文档
- [文档索引](doc/index.md)
- [3D 功能支持](#3d-功能支持)
- [XML UI 布局编写规范](doc/ui-system.md)
- [TimelineAnimate 关键帧动画](doc/timeline-animate-design.md)
- [FinderView](doc/finder-view.md)
- [Tree](doc/tree.md)
- [Scroll 与 ListView](doc/scroll-and-list.md)
- [动画系统](doc/animation.md)
- [资源加载](doc/assets.md)
- [Spine 资源加载](docs/Spine资源加载.md) — Spine JSON、二进制与分页图集加载
- [ASTC 纹理](docs/ASTC.md) — 构建期 ASTC 压缩纹理
- [Tab 焦点切换](docs/Tab焦点切换.md)
- [通用右键菜单](docs/通用右键菜单.md)
- [面包屑导航栏](docs/面包屑导航栏.md)
- [输入框溢出处理](docs/input-label-overflow.md)

## 3D 功能支持

3D 由 `hxmaker-openfl` 后端提供。项目启用 `hxmaker_3d`，窗口启用 `depth-buffer="true"`，初始化后用 `Hxmaker.setScene3D(scene, camera)` 挂接主场景。默认先绘制 3D 主场景，再绘制 hxmaker 的 2D 界面。 [接入说明](doc/3d-direct.md#接入) · [直绘示例](samples/3d/direct/project.xml)

| 模块 | 已支持的功能 | 文档 |
| --- | --- | --- |
| 场景、相机与拾取 | `Scene3D` 和 `Node3D` 层级、变换、可见性与按需重绘。支持透视和正交相机、屏幕点拾取与世界射线查询，可返回网格、三角形、实例编号和静态合批部件编号。 | [场景直绘](doc/3d-direct.md) |
| 几何与批处理 | 基础几何体、自定义索引网格、顶点色和第二套 UV。支持 GPU 实例化及兼容回退、静态合批、蒙皮网格合批、视锥裁剪、可选空间索引和几何 LOD。 | [几何](doc/3d-geometry.md) · [空间索引与 LOD](doc/3d-spatial.md) |
| 模型与动画 | 自包含 GLB 2.0 加载、模型实例化、几何和纹理共享、节点挂点、GPU 蒙皮及 CPU 回退。支持动作过渡、状态机、时间点事件、动画降频和同步姿态复用。 | [GLB 与蒙皮](doc/3d-model.md) · [动画状态与时间点](doc/3d-character.md#动画时间点) |
| 材质、光照与阴影 | 金属度／粗糙度 PBR、基础色、法线、遮蔽与自发光贴图，支持透明裁剪和混合、Toon、边缘光、描边、Lightmap 和自定义片元着色。支持方向光、点光、聚光、主光阴影、环境 IBL 和局部反射探针。 | [光照与材质](doc/3d-lighting.md) |
| 天空、环境与特效 | 渐变、全景、六面和程序化天空，支持双天空混合、日月、星空、近似大气、动态云、体积云和云影。支持距离雾、泛光、粒子、拖尾、面向相机的实例面片、平面贴花、风场和带涟漪及可选镜像反射的水面。 | [天空与环境](doc/3d-lighting.md) · [风场与水面](doc/3d-effects.md) |
| 多相机与后处理 | 副相机可绘制整个场景或指定子树，输出到 `RenderTexture3D`，用于 3D 材质或屏幕小窗。支持独立分辨率、按需或隔帧刷新，以及主画面的分辨率缩放、FXAA、调色和景深。 | [副相机与后处理](doc/3d-views.md) |
| 碰撞、角色与输入 | 使用箱体、坡道和高度场碰撞代理，支持分层射线、球体和胶囊重叠与扫掠、地面查询和触发器筛选。运动学角色支持墙滑、坡面、台阶和跳跃。提供环绕相机、跟随相机、键盘绑定与触控或手柄动作输入转发。 | [角色控制](doc/3d-character.md) |
| 导航与寻路 | 规则网格、三维路点图、分块地形导航、A* 路径查询、通行开关和路径失效检测。导航代理可驱动角色跟随路径，支持暂停、恢复和障碍变化后重算。 | [三维导航](doc/3d-navigation.md) |
| 场景、预制体与地形 | 场景和 Prefab 可保存为 JSON、加载并多次实例化，支持稳定节点 ID、共享几何和纹理、外部 GLB 引用。提供分块高度场、局部编辑、地面高度查询及 Blender 导出工具。可以在场景和预制体上配置碰撞形状、触发区域和导航标记。 | [场景与工具链](doc/3d-scene.md) · [交互配置](doc/3d-interactions.md) |
| 画质与性能 | 设备能力探测、手动和自动画质档、效果降级、GPU 资源驻留与显存软预算。性能实验室可采集绘制次数、顶点、索引、实例、上传、显存估算与帧耗时。 | [画质](doc/3d-quality.md) · [显存驻留](doc/3d-residency.md) · [性能实验室](samples/3d/performance/README.md) |

- GLB 动画支持 `STEP` 和 `LINEAR` 插值。形变目标、稀疏访问器和压缩网格尚未纳入导入范围。 [GLB 导入范围](doc/3d-model.md#本阶段范围)
- 分块地形可通过 `TerrainCollider3D` 接入角色控制器。地形支持世界平移，提交编辑后同步碰撞。可选的 [NavTerrain3D](doc/3d-navigation.md#92-地形导航与动态障碍) 支持地形编辑与动态障碍的局部更新。 [地形行走](doc/3d-scene.md#91-地形碰撞与角色行走) · [碰撞](doc/3d-character.md) · [导航](doc/3d-navigation.md)
- 桌面 WebGL 已有分模块验收记录。移动端、小游戏、上下文恢复、跨区性能和 zygameui 混合渲染仍需在目标设备或宿主项目中验证。 [验收记录与后续任务](doc/3d-roadmap.md)

# 状态
目前游戏引擎仍处于开发阶段，无法完全投入使用。

# 什么内容可以进行批处理
使用 `BlendMode.NORMAL` 或 `BlendMode.ADD` 的常用显示对象（请参阅下面的列表）都可以进行自动合批处理。需要遮罩的组件（`Scroll`、`ListView`、`Tree`、`FinderView`、`BreadcrumbBar`）、内部使用滚动视口的 `ContextMenu`，以及 `CustomDisplayObject` 不能被自动合批，会各自产生独立 DrawCall。

# 支持
| 功能 | 描述 | 状态 | 自动合批 |
--- | --- | --- | ---
| hx.display.DisplayObject | 所有显示对象的基类 | ✅ | / |
| hx.display.DisplayObjectContainer | 可容纳多个显示对象的容器类 | ✅ | / |
| hx.display.Image | 图片，用于渲染游戏2D画面，自动批处理实现，支持九宫格渲染、repeat 平铺与翻转 | ✅ | ✅ |
| hx.display.Label | 文本，用于渲染文字，支持富文本范围、描边、对齐、wordWrap 与离屏测量 | ✅ | ✅ |
| hx.display.Button | 按钮，普通的按钮，支持自定义按钮音频 | ✅ | ✅ |
| hx.display.BreadcrumbBar | [面包屑导航栏](docs/面包屑导航栏.md)，单行路径导航，支持路径折叠、隐藏层级菜单与 XML，使用遮罩裁剪 | ✅ | ❌ |
| hx.display.ContextMenu | 通用右键菜单，条目为普通显示对象，由舞台滚动浮层承载；配合 ContextMenuItem 与 ContextMenuSeparator 使用 | ✅ | ❌ |
| hx.display.Sprite | 容器，用于组合其他对象 | ✅ | ✅ |
| hx.display.Quad | 矩形显示对象 | ✅ | ✅ |
| hx.display.Graphics | 矢量图形，支持线段、圆、填充/描边路径（GraphicsPath）与 XML 图形 | ✅ | ✅ |
| hx.display.Spine | Spine 动画，支持 JSON 与二进制骨骼数据、分页图集与插槽绑定 | ✅ | ✅ |
| hx.display.SpineSprite | Spine动画精灵，支持插槽绑定 | ✅ | ✅ |
| hx.display.Scene | 场景，用于管理对象 | ✅ | ✅ |
| hx.display.UILoadScene | 自动加载UI资源的场景，大多数用于界面打开使用 | ✅ | ✅ |
| hx.display.MovieClip | 动画剪辑，用于播放帧动画支持 | ✅ | ✅ |
| hx.display.FPS | 显示游戏的各种状态，如drawCall、顶点数量、CPU使用率等 | ✅ | ✅ |
| hx.display.Box | 虚拟盒子，该容器的width/height均不会影响到子容器 | ✅ | ✅ |
| hx.display.VBox | 竖向布局的虚拟盒子 | ✅ | ✅ |
| hx.display.HBox | 横向布局的虚拟盒子 | ✅ | ✅ |
| hx.display.FlowBox | 流布局容器，自动换行排列子对象 | ✅ | ✅ |
| hx.display.Stack | 切换显示对象的容器，同一时间只显示一个子对象（通过 `currentId` / `currentIndex`） | ✅ | ✅ |
| hx.display.Splitter | 分割条，可拖动调整面板尺寸 | ✅ | ✅ |
| hx.display.SplitterBox | 内部使用 `SplitterLayout` 排布的面板与分割条混排容器，拖动效果类似 VSCode 拖拽分栏 | ✅ | ✅ |
| hx.display.Scroll | 滚动容器，用于实现滚动，需要遮罩因此需要消耗drawcall | ✅ | ❌ |
| hx.display.BitmapLabel | 位图纹理支持 | ✅ | ✅ |
| hx.display.ListView | 列表视图，用于实现列表，支持固定尺寸虚拟布局，需要遮罩因此需要消耗drawcall | ✅ | ❌ |
| hx.display.Tree | 树形列表，类似VSCode资源管理器，支持虚拟列表，需要遮罩因此需要消耗drawcall | ✅ | ❌ |
| hx.display.FinderView | Finder 风格资源浏览器列表，支持文件夹导航（双击进入），与 Tree 共享 TreeItem 数据模型，需要遮罩因此需要消耗drawcall | ✅ | ❌ |
| hx.display.CustomDisplayObject | 自定义显示对象，使用它进行渲染必然会产生1次绘制 | ✅ | ❌ |
| hx.display.Stage | 游戏引擎舞台，支持 Tab 焦点回退开关 | ✅ | ✅ |
| hx.display.BoxContainer | 基于box布局的基础容器类 | ✅ | ✅ |
| hx.display.BaseScrollBar | 滚动条的基类 | ✅ | ✅ |
| hx.display.VScrollBar | 垂直滚动条 | ✅ | ✅ |
| hx.display.InputLabel | 输入文本框，支持 placeholder、密码模式、居中与溢出处理、Tab 焦点切换 | ✅ | ✅ |
| hx.display.VirtualTouchKey | 虚拟移动按键，用于在手机上模拟移动、方向等操作 | ✅ | ✅ |
| hx.display.ItemRenderer | 列表的基础项渲染器 | ✅ | ✅ |
| hx.display.TreeItem | Tree的树数据节点 | ✅ | ✅ |
| hx.display.TreeItemRenderer | Tree的默认行渲染器 | ✅ | ✅ |
| hx.display.FinderItemRenderer | FinderView 的默认行渲染器 | ✅ | ✅ |
| hx.display.DefaultItemRenderer | ListView的默认项渲染器 | ✅ | ✅ |
| hx.display.ImageLoader | 图片加载组件 | ✅ | ✅ |
| hx.display.Particle | 粒子系统，支持 XML/JSON 配置、颜色/缩放/旋转/速度/重力/加速力/切线力、动态发射点与圆形发射区域 | ✅ | ✅ |
| hx.display.ArrayCollection | 数组集合，元素变化时自动分发事件 | ✅ | / |
| hx.events.MouseEvent | 鼠标事件（单击、双击、长按、右键、移入移出、选中） | ✅ | / |
| hx.events.KeyboardEvent | 键盘事件，支持多按键与 Shift/Ctrl 组合键 | ✅ | / |
| hx.events.TouchEvent | 触摸事件与 VirtualTouchKey 虚拟按键 | ✅ | / |
| hx.assets.Assets | 资源加载器，支持图片、音频、精灵图、XML、JSON、fnt、zip、粒子配置与 ASTC 纹理等常见资源格式加载 | ✅ | / |
| hx.assets.AssetsBundle | 资源包加载器，支持嵌套加载、远程地址加载与引用计数 | ✅ | / |
| hx.timeline.TimelineAnimate | 关键帧动画时间轴，由引擎时钟驱动，支持 XML `<timeline>` 与 Haxe 数据构造 | ✅ | / |
| hx.filters.RenderFilter | 渲染滤镜基类（`display.filters`） | ✅ | / |

# 布局支持
| 布局 | 名称 | 描述 |
--- | --- | --- |
| hx.layout.FlowLayout | 流式布局 | 可通过`hx.display.Box`虚拟盒子配合布局实现流式布局 |
| hx.layout.HorizontalLayout | 水平布局 | 水平布局 |
| hx.layout.VerticalLayout | 垂直布局 | 垂直布局 |
| hx.layout.AnchorLayout | 锚点布局 | 可根据`left`、`right`、`top`、`bottom`、`horizontalCenter`、`verticalCenter`属性来设置对象的位置 |
| hx.layout.SplitterLayout | 分割布局 | 面板与 `Splitter` 分割条混排；面板支持固定尺寸、百分比或均分剩余空间；拖动行为与 VSCode 拖拽分栏一致 |
| hx.layout.VirtualVerticalLayout | 虚拟纵向布局 | 固定槽位的纵向虚拟列表布局，配合 `spacer` 支撑内容尺寸，适用于大数据量 `ListView` |
| hx.layout.VirtualHorizontalLayout | 虚拟横向布局 | 固定槽位的横向虚拟列表布局，适用于大数据量 `ListView` |
| hx.layout.VirtualFlowLayout | 虚拟流式布局 | 固定单元格的网格/流式虚拟布局，Item 位置只与数据索引有关 |

# 动画
| 功能 | 描述 |
--- | ---
| hx.timeline.TimelineAnimate | `hx.timeline` 中的关键帧动画时间轴，通过引擎秒级时钟 `hx.utils.Timer.run(dt)` 驱动。XML 格式：`<timeline>` 下使用 `<track target property>` 与 `<key frame value tween ease>`，支持 `fps`、`endFrame`、`auto`、`playTimes`、`direction`、`yoyo`；`tween="linear"` 开启补间，`hold` 或省略为保持；缓动白名单包含 Linear、Quad、Cubic、Quart、Quint、Expo、Back、Bounce、Elastic、Sine。接口：`play`、`pause`、`resume`、`stop`、`replay`、`gotoAndStop`、`gotoAndPlay`、`sample`、`dispose`。可动画属性：`x y width height scaleX scaleY rotation alpha left right top bottom centerX centerY` |
| hx.display.MovieClip | 帧动画，支持帧持续时间、帧音效与播放完成事件 |
| hx.display.Spine / SpineSprite | Spine 骨骼动画（JSON 或二进制 `haxe.io.Bytes`），支持通过 `SpineTextureAtlasFuture` 加载分页图集、插槽绑定（bindSlot/unbindSlot/clearAllBindSlots）与播放完成事件 |
| hx.display.Particle | 粒子系统，支持 XML 或 JSON 配置，支持 time/duration、start/stop、发射模式与动态发射点 |
| hx.ui.UIAnimate / UIAnimateGroup | XML 声明的界面过渡动画 |

# UI 系统
- XML 驱动 UI：`hx.macro.UIBuilder`、`hx.ui.UIManager`、`hx.ui.UIAssets` 与 `UIMoudle`，支持编译时类型安全绑定、样式与临时样式。详见 [XML UI 布局编写规范](doc/ui-system.md)。
- 组件：`Button`、`Scroll`（类 iOS 弹性滚动、`vScrollBar` / `hScrollBar`、`autoVisible`、滚轮）、`ListView`（虚拟列表、右键选择、`selectedIndex` / `selectedItem`）、`Tree`（VSCode 资源管理器风格、虚拟列表、Shift+Ctrl 多选）、`FinderView`、`BreadcrumbBar`、`ContextMenu`（配合 `ContextMenuContext`，事件 OPENING/OPENED/CLOSED）、`Splitter` / `SplitterBox`、`Stack`、`FlowBox`、`InputLabel`、`ImageLoader`、`TimelineAnimate`。
- 右键菜单：设置 `display.contextMenu = menu`，或调用 `menu.show(owner, stageX, stageY, target)`。详见 [通用右键菜单](docs/通用右键菜单.md)。
- 面包屑导航：设置 `items:Array<BreadcrumbItem>` 并监听 `BreadcrumbBar.NAVIGATE`。详见 [面包屑导航栏](docs/面包屑导航栏.md)。

# 输入与焦点
- `InputLabel`：placeholder、密码模式（`displayAsPassword`）、文本居中、单行/多行溢出及内部 `maskRect` 滚动（详见 [输入框溢出处理](docs/input-label-overflow.md)）。
- Tab 焦点切换：实现 `hx.display.ITabFocusable`（`tabEnabled`、`tabIndex`、`focus()`）的显示对象可参与舞台 Tab / Shift+Tab 切换。`InputLabel` 默认启用；`Stage.tabFocusFallback` 控制无有效起点时是否回退到首/尾候选。详见 [Tab 焦点切换](docs/Tab焦点切换.md)。

# 压缩纹理（ASTC）
- 构建期通过 `hx.marco.ASTCMarco.build("Assets", "assets", options)` 配合 `hx-astcenc` 与 `--define hx_astcenc` 将 PNG 编码为 ASTC。支持 `block`、`quality`、`alphaPremultiply`、可选 `zlib` 无损压缩、缓存与 `verifyHashes` 深度校验。
- 命令行支持：`haxelib run hxmaker build openfl <targets...>` 与 `haxelib run hxmaker prepare openfl <targets...>`。
- 运行时 `Assets` 自动识别并加载 `.astc` 资源，无需修改业务代码。详见 [ASTC 纹理](docs/ASTC.md)。

# 音频
- `hx.utils.SoundManager`：BGM / 音效管理（`isMusic`）、`SoundTransform`、异步地址播放、循环声道跟踪，并在起播前将本次音量与声像传给后端。

# 调试
- `hx.display.FPS`：绘制 drawCall、顶点数量、CPU 使用率与内存等运行状态。
- `hx.display.EchoDebug`（`-D echo`）与 `hx.display.DifferDebug`（`-D differ`）：碰撞体调试渲染。
- `hx.utils.ContextStats`：渲染统计（混合模式、图形渲染次数、定时任务数量）。

# 混合模式支持
| 混合模式 | 支持状态 | 描述 |
| --- | --- | --- |
| Normal（正常） | ✅ | 显示对象出现在背景前面。 |
| Add（叠加） | ✅ | 将显示对象的颜色值添加到其背景的颜色中。 |
| Multiply（乘法） | ✅ | 将显示对象颜色的值和背景颜色相乘。 |
| Screen（屏幕） | ✅ | 将显示对象颜色的补色与背景颜色的补色相乘，从而产生漂白效果。 |
| Difference（差异） | ✅ | 比较显示对象的颜色值与背景，从较浅的值中减去较深的值。 |
| Subtract（减法） | ✅ | 从背景色的值中减去显示对象中组成颜色的值，应用0的下限。 |
| Subtract Fast（快速减法） | ✅ | 减去滤镜，对应`BlendMode.SUBTRACT_FAST`，更快但效果略有不同，背景色会固定为`vec4(0.5)`。 |
| Invert（反转） | ✅ | 翻转颜色。 |
| Darken（变暗） | ✅ | 选择显示对象和背景之间较暗的颜色。 |
| Lighten（变亮） | ✅ | 选择显示对象和背景之间较亮的颜色。 |
| Layer（图层） | ✅ | 强制为显示对象创建透明度组。 |
| Alpha（透明度） | ✅ | 将显示对象的每个像素的alpha值应用于背景。需要父显示对象的blendMode设置为`Layer`。 |
| Erase（擦除） | ✅ | 从背景中擦除显示对象的每个像素的alpha值。需要父显示对象的blendMode设置为`Layer`。 |
| Hardlight（强光） | ✅ | 根据显示对象的暗度调整每个像素的颜色。如果显示对象比50%灰色浅，则变亮；如果较暗，则变暗。 |
| Overlay（叠加） | ✅ | 根据背景的暗度调整每个像素的颜色。如果背景比50%灰色浅，则变亮；如果较暗，则变暗。 |

# 底层引擎支持
| 引擎 | 支持情况 | 多纹理渲染 |
| --- | --- | ---
| [OpenFL](https://github.com/rainyt/hxmaker-openfl) | ✅ | ✅ |

# 多纹理渲染
该游戏引擎可以多纹理渲染，减少大量的drawcall调用。

# 平台支持
通过 `platforms.xml` 条件编译支持多个中国小游戏平台：微信、QQ、百度、B站、OPPO、华为、VIVO、小米、魅族等。

# CLI 工具
`run.n` 提供 `hxmaker` 命令行工具：

```bash
haxelib run hxmaker create openfl <projectName>
haxelib run hxmaker build openfl <targets...>
haxelib run hxmaker prepare openfl <targets...>
```

---

[English Version](README.md)
