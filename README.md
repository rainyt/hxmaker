# hxmaker
A game engine that pursues fast development and rendering performance. It can freely implement game engine rendering backend, thereby enabling rendering to other engines.

The core engine logic is written in Haxe and decoupled from the rendering backend through `IEngine`. The OpenFL backend is provided by the separate [hxmaker-openfl](https://github.com/rainyt/hxmaker-openfl) library.

# Documentation
- [Documentation Index](doc/index.md)
- [3D 功能支持](#3d-功能支持)
- [XML UI 布局编写规范](doc/ui-system.md) — XML UI layout specification
- [TimelineAnimate 关键帧动画](doc/timeline-animate-design.md) — keyframe timeline animation
- [FinderView](doc/finder-view.md) — Finder-style resource browser
- [Tree](doc/tree.md) — VSCode explorer style tree view
- [Scroll and ListView](doc/scroll-and-list.md) — scrolling and list views
- [Animation](doc/animation.md) — MovieClip, Spine, Particle
- [Assets](doc/assets.md) — asynchronous resource loading
- [Spine 资源加载](docs/Spine资源加载.md) — Spine JSON, binary and multi-page atlas loading
- [ASTC 纹理](docs/ASTC.md) — build-time ASTC compressed textures
- [Tab 焦点切换](docs/Tab焦点切换.md) — Tab focus navigation
- [通用右键菜单](docs/通用右键菜单.md) — generic context menu
- [面包屑导航栏](docs/面包屑导航栏.md) — breadcrumb navigation bar
- [输入框溢出处理](docs/input-label-overflow.md) — InputLabel overflow handling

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
| 碰撞、角色与输入 | 使用箱体和坡道碰撞代理，支持分层射线、球体和胶囊重叠与扫掠、地面查询和触发器筛选。运动学角色支持墙滑、坡面、台阶和跳跃。提供环绕相机、跟随相机、键盘绑定与触控或手柄动作输入转发。 | [角色控制](doc/3d-character.md) |
| 导航与寻路 | 规则网格和三维路点图、A* 路径查询、通行开关和路径失效检测。导航代理可驱动角色跟随路径，支持暂停、恢复和障碍变化后重算。 | [三维导航](doc/3d-navigation.md) |
| 场景、预制体与地形 | 场景和 Prefab 可保存为 JSON、加载并多次实例化，支持稳定节点 ID、共享几何和纹理、外部 GLB 引用。提供分块高度场、局部编辑、地面高度查询及 Blender 场景和 Prefab 导出工具。 | [场景与工具链](doc/3d-scene.md) |
| 画质与性能 | 设备能力探测、手动和自动画质档、效果降级、GPU 资源驻留与显存软预算。性能实验室可采集绘制次数、顶点、索引、实例、上传、显存估算与帧耗时。 | [画质](doc/3d-quality.md) · [显存驻留](doc/3d-residency.md) · [性能实验室](samples/3d/performance/README.md) |

- GLB 动画支持 `STEP` 和 `LINEAR` 插值。形变目标、稀疏访问器和压缩网格尚未纳入导入范围。 [GLB 导入范围](doc/3d-model.md#本阶段范围)
- 分块地形支持高度查询和区块重建。角色碰撞代理与导航通行数据由项目配置。 [地形](doc/3d-scene.md#地形与网格区块) · [碰撞](doc/3d-character.md) · [导航](doc/3d-navigation.md)
- 桌面 WebGL 已有分模块验收记录。移动端、小游戏、上下文恢复、跨区性能和 zygameui 混合渲染仍需在目标设备或宿主项目中验证。 [验收记录与后续任务](doc/3d-roadmap.md)

# Stats
At present, the game engine is still under development and cannot be fully put into use.

# What can be batched
All common display objects (see the list below) using `BlendMode.NORMAL` or `BlendMode.ADD` can be automatically batched. Components that require masking (`Scroll`, `ListView`, `Tree`, `FinderView`, `BreadcrumbBar`) and `ContextMenu` (which hosts a scroll viewport), as well as `CustomDisplayObject`, cannot be auto-batched and each consume their own DrawCall.

# Support
| Feature | Description | Status | Auto-batch |
--- | --- | --- | ---
| hx.display.DisplayObject | Base class for all display objects | ✅ | / |
| hx.display.DisplayObjectContainer | Container class that can hold multiple display objects | ✅ | / |
| hx.display.Image | Image for rendering 2D game graphics, auto-batched, supports nine-slice rendering, repeat tiling and flipping | ✅ | ✅ |
| hx.display.Label | Text for rendering text, supports rich text ranges, stroke, alignment, wordWrap and offscreen text measurement | ✅ | ✅ |
| hx.display.Button | Button, a regular button, supports custom button audio | ✅ | ✅ |
| hx.display.BreadcrumbBar | Single-line breadcrumb navigation with path folding, hidden-level menu and XML support, clipped by a mask | ✅ | ❌ |
| hx.display.ContextMenu | Generic context menu; entries are ordinary display objects, hosted by the stage's scroll overlay. Works with ContextMenuItem and ContextMenuSeparator | ✅ | ❌ |
| hx.display.Sprite | Container for combining other objects | ✅ | ✅ |
| hx.display.Quad | Rectangle display object | ✅ | ✅ |
| hx.display.Graphics | Vector graphics, supports line segments, circles, filled/stroked paths (GraphicsPath) and XML graphics | ✅ | ✅ |
| hx.display.Spine | Spine animation, supports JSON and binary skeleton data, multi-page atlas and slot binding | ✅ | ✅ |
| hx.display.SpineSprite | Spine animation sprite, support slot binds | ✅ | ✅ |
| hx.display.Scene | Scene for managing objects | ✅ | ✅ |
| hx.display.UILoadScene | Scene that automatically loads UI resources, mostly used for opening interfaces | ✅ | ✅ |
| hx.display.MovieClip | Animation clip for playing frame animations | ✅ | ✅ |
| hx.display.FPS | Displays various game states, such as drawCall, vertex count, CPU usage, etc. | ✅ | ✅ |
| hx.display.Box | Virtual box, the width/height of this container does not affect child containers | ✅ | ✅ |
| hx.display.VBox | Vertically laid out virtual box | ✅ | ✅ |
| hx.display.HBox | Horizontally laid out virtual box | ✅ | ✅ |
| hx.display.FlowBox | Flow layout container that wraps items automatically | ✅ | ✅ |
| hx.display.Stack | Stack container, shows only one child at a time (by `currentId` / `currentIndex`) | ✅ | ✅ |
| hx.display.Splitter | Draggable splitter bar for resizing panels | ✅ | ✅ |
| hx.display.SplitterBox | Split container using `SplitterLayout`, mixes panels and `Splitter` bars (VSCode-style drag splitting) | ✅ | ✅ |
| hx.display.Scroll | Scroll container for implementing scrolling, requires masking so drawcall is consumed | ✅ | ❌ |
| hx.display.BitmapLabel | Bitmap texture support | ✅ | ✅ |
| hx.display.ListView | List view for implementing lists, supports fixed-size virtual layouts, requires masking so drawcall is consumed | ✅ | ❌ |
| hx.display.Tree | Tree list view (VSCode explorer style) with virtual list support, requires masking so drawcall is consumed | ✅ | ❌ |
| hx.display.FinderView | Finder-style resource browser list with folder navigation (double-click to enter), shares the TreeItem data model with Tree, requires masking so drawcall is consumed | ✅ | ❌ |
| hx.display.CustomDisplayObject | Custom display object, using it for rendering will definitely produce 1 draw | ✅ | ❌ |
| hx.display.Stage | Game engine stage, supports Tab focus fallback | ✅ | ✅ |
| hx.display.BoxContainer | Base container class for box-based layouts | ✅ | ✅ |
| hx.display.BaseScrollBar | Base class for scroll bars | ✅ | ✅ |
| hx.display.VScrollBar | Vertical scroll bar | ✅ | ✅ |
| hx.display.InputLabel | Input text field, supports placeholder, password mode, centered/overflow handling and Tab focus switching | ✅ | ✅ |
| hx.display.VirtualTouchKey | Virtual touch key for simulating movement / direction input on mobile | ✅ | ✅ |
| hx.display.ItemRenderer | Base item renderer for lists | ✅ | ✅ |
| hx.display.TreeItem | Tree data node for Tree | ✅ | ✅ |
| hx.display.TreeItemRenderer | Default item renderer for Tree | ✅ | ✅ |
| hx.display.FinderItemRenderer | Default item renderer for FinderView | ✅ | ✅ |
| hx.display.DefaultItemRenderer | Default item renderer for ListView | ✅ | ✅ |
| hx.display.ImageLoader | Image loader component | ✅ | ✅ |
| hx.display.Particle | Particle system, supports XML/JSON configs, color/scale/rotation/velocity/gravity/acceleration/tangential forces, dynamic emit points and circular emit areas | ✅ | ✅ |
| hx.display.ArrayCollection | Observable array collection with change events | ✅ | / |
| hx.events.MouseEvent | Mouse events (click, double click, long click, right click, over/out, select) | ✅ | / |
| hx.events.KeyboardEvent | Keyboard events, multi-key and Shift/Ctrl combinations | ✅ | / |
| hx.events.TouchEvent | Touch events and VirtualTouchKey virtual keys | ✅ | / |
| hx.assets.Assets | Resource loader, supports loading of common resource formats such as images, audio, sprite sheets, XML, JSON, fnt, zip, particle configs and ASTC textures | ✅ | / |
| hx.assets.AssetsBundle | Asset bundle loader with nested loading, remote loading and reference counting | ✅ | / |
| hx.timeline.TimelineAnimate | Keyframe animation timeline driven by engine clock, supports XML `<timeline>` or Haxe data | ✅ | / |
| hx.filters.RenderFilter | Base class for render filters (`display.filters`) | ✅ | / |

# Layout Support
| Layout | Name | Description |
--- | --- | ---
| hx.layout.FlowLayout | Flow Layout | Flow layout can be implemented through `hx.display.Box` virtual box with layout |
| hx.layout.HorizontalLayout | Horizontal Layout | Horizontal layout |
| hx.layout.VerticalLayout | Vertical Layout | Vertical layout |
| hx.layout.AnchorLayout | Anchor Layout | Objects can be positioned according to the properties of `left`, `right`, `top`, `bottom`, `horizontalCenter`, `verticalCenter` |
| hx.layout.SplitterLayout | Splitter Layout | Mixed panels and `Splitter` bars; panels use fixed size, percentage or share remaining space; drag behavior matches VSCode split panes |
| hx.layout.VirtualVerticalLayout | Virtual Vertical Layout | Fixed-slot vertical virtual list layout for large `ListView` data, uses a spacer to support content size |
| hx.layout.VirtualHorizontalLayout | Virtual Horizontal Layout | Fixed-slot horizontal virtual list layout for large `ListView` data |
| hx.layout.VirtualFlowLayout | Virtual Flow Layout | Fixed-cell grid/flow layout driven by data index, for large grid lists |

# Animation
| Feature | Description |
--- | ---
| hx.timeline.TimelineAnimate | Keyframe timeline animation in `hx.timeline`. Driven by the engine timer (`hx.utils.Timer.run(dt)`). XML format: `<timeline>` with `<track target property>` and `<key frame value tween ease>`, supports `fps`, `endFrame`, `auto`, `playTimes`, `direction`, `yoyo`; `tween="linear"` interpolates, `hold` steps; easing whitelist includes Linear, Quad, Cubic, Quart, Quint, Expo, Back, Bounce, Elastic and Sine. API: `play`, `pause`, `resume`, `stop`, `replay`, `gotoAndStop`, `gotoAndPlay`, `sample`, `dispose`. Properties: `x y width height scaleX scaleY rotation alpha left right top bottom centerX centerY` |
| hx.display.MovieClip | Frame animation with frame duration, per-frame sound and complete events |
| hx.display.Spine / SpineSprite | Spine skeleton animation (JSON or binary `haxe.io.Bytes`), multi-page atlas via `SpineTextureAtlasFuture`, slot binding (bindSlot/unbindSlot/clearAllBindSlots) and complete events |
| hx.display.Particle | Particle system configurable via XML or JSON, supports time/duration, start/stop, emit modes and dynamic emit points |
| hx.ui.UIAnimate / UIAnimateGroup | UI transition animations from XML |

# UI System
- XML-driven UI: `hx.macro.UIBuilder`, `hx.ui.UIManager`, `hx.ui.UIAssets` and `UIMoudle` build interfaces with compile-time type-safe bindings, styles, and temporary styles. See [XML UI 布局编写规范](doc/ui-system.md).
- Components: `Button`, `Scroll` (iOS-like elastic scrolling, `vScrollBar` / `hScrollBar`, `autoVisible`, mouse wheel), `ListView` (virtual list, right-click selection, `selectedIndex` / `selectedItem`), `Tree` (VSCode explorer style, virtual list, Shift+Ctrl multi-select), `FinderView`, `BreadcrumbBar`, `ContextMenu` (with `ContextMenuContext`, events OPENING/OPENED/CLOSED), `Splitter` / `SplitterBox`, `Stack`, `FlowBox`, `InputLabel`, `ImageLoader`, `TimelineAnimate`.
- Context menu usage: set `display.contextMenu = menu`, or call `menu.show(owner, stageX, stageY, target)`. See [通用右键菜单](docs/通用右键菜单.md).
- Breadcrumb bar: set `items:Array<BreadcrumbItem>` and listen to `BreadcrumbBar.NAVIGATE`. See [面包屑导航栏](docs/面包屑导航栏.md).

# Input and Focus
- `InputLabel`: placeholder, password mode (`displayAsPassword`), centered text, single-line/multi-line overflow with internal `maskRect` scrolling (see [输入框溢出处理](docs/input-label-overflow.md)).
- Tab focus switching: display objects implementing `hx.display.ITabFocusable` (`tabEnabled`, `tabIndex`, `focus()`) participate in stage Tab / Shift+Tab navigation. `InputLabel` enables it by default; `Stage.tabFocusFallback` toggles fallback to first/last candidate. See [Tab 焦点切换](docs/Tab焦点切换.md).

# Compressed Textures (ASTC)
- Build-time ASTC encoding via `hx.marco.ASTCMarco.build("Assets", "assets", options)` with `hx-astcenc` and `--define hx_astcenc`. Supports `block`, `quality`, `alphaPremultiply`, optional `zlib` lossless compression, caching and `verifyHashes`.
- CLI support: `haxelib run hxmaker build openfl <targets...>` and `haxelib run hxmaker prepare openfl <targets...>`.
- Runtime `Assets` loads `.astc` resources transparently without code changes. See [ASTC 纹理](docs/ASTC.md).

# Audio
- `hx.utils.SoundManager`: BGM / sound effect management (`isMusic`), `SoundTransform`, async URL playback, loop channel tracking, and start volume/pan passed to the backend before playback starts.

# Debugging
- `hx.display.FPS`: draws drawCall, vertex count, CPU usage and memory stats.
- `hx.display.EchoDebug` (with `-D echo`) and `hx.display.DifferDebug` (with `-D differ`): collision shape debugging.
- `hx.utils.ContextStats`: render statistics (blend mode, graphic render count, time task count).

# BlendMode Support
| BlendMode | Support Status | Description |
| --- | --- | --- |
| Normal | ✅ | The display object appears in front of the background. |
| Add | ✅ | Add the color value of the displayed object to its background color. |
| Multiply | ✅ | Multiply the value of the displayed object color by the background color. |
| Screen | ✅ | The color value of the displayed object is added to the inverse of the background color. |
| Difference | ✅ | Compares the display object's color values with its background and subtracts the darker value from the lighter one. |
| Subtract | ✅ | Subtracts the display object's color values from the background color values, with a lower limit of 0. |
| Subtract Fast | ✅ | Subtract blend mode, corresponding to `BlendMode.SUBTRACT_FAST`, faster but with slightly different results, background color is fixed to `vec4(0.5)`. |
| Invert | ✅ | Inverts colors. |
| Darken | ✅ | Selects the darker color between the display object and background. |
| Lighten | ✅ | Selects the lighter color between the display object and background. |
| Layer | ✅ | Forces the creation of a transparency group for the display object. |
| Alpha | ✅ | Applies the alpha value of each pixel of the display object to the background. Requires parent's blendMode to be `Layer`. |
| Erase | ✅ | Erases the alpha value of each pixel of the display object from the background. Requires parent's blendMode to be `Layer`. |
| Hardlight | ✅ | Adjusts each pixel's color based on the darkness of the display object. If the display object is lighter than 50% gray, it lightens; if darker, it darkens. |
| Overlay | ✅ | Adjusts each pixel's color based on the darkness of the background. If the background is lighter than 50% gray, it lightens; if darker, it darkens. |

# Underlying Engine Support
| Engine | Support Status | Multi-texture Rendering |
| --- | --- | ---
| [OpenFL](https://github.com/rainyt/hxmaker-openfl) | ✅ | ✅ |

# Multi-texture Rendering
This game engine can render with multiple textures, reducing a large number of drawcall invocations.

# Platform Support
Conditional compilation in `platforms.xml` supports multiple Chinese mini-game platforms: WeChat, QQ, Baidu, Bilibili, OPPO, Huawei, VIVO, Xiaomi, Meizu, etc.

# CLI
`run.n` provides the `hxmaker` command-line tool:

```bash
haxelib run hxmaker create openfl <projectName>
haxelib run hxmaker build openfl <targets...>
haxelib run hxmaker prepare openfl <targets...>
```

---

[中文版本](README_CN.md)
