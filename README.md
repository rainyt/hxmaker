# hxmaker
A game engine that pursues fast development and rendering performance. It can freely implement game engine rendering backend, thereby enabling rendering to other engines.

The core engine logic is written in Haxe and decoupled from the rendering backend through `IEngine`. The OpenFL backend is provided by the separate [hxmaker-openfl](https://github.com/rainyt/hxmaker-openfl) library.

# Documentation
- [Documentation Index](doc/index.md)
- [3D Support](#3d-support)
- [XML UI Layout Guide](doc/ui-system.md)
- [TimelineAnimate](doc/timeline-animate-design.md) — keyframe timeline animation
- [FinderView](doc/finder-view.md) — Finder-style resource browser
- [Tree](doc/tree.md) — VSCode explorer style tree view
- [Scroll and ListView](doc/scroll-and-list.md) — scrolling and list views
- [Animation](doc/animation.md) — MovieClip, Spine, Particle
- [Assets](doc/assets.md) — asynchronous resource loading
- [Spine Asset Loading](docs/Spine资源加载.md) — Spine JSON, binary and multi-page atlas loading
- [ASTC Textures](docs/ASTC.md) — build-time ASTC compressed textures
- [Tab Focus Navigation](docs/Tab焦点切换.md)
- [Context Menus](docs/通用右键菜单.md)
- [Breadcrumb Navigation](docs/面包屑导航栏.md)
- [InputLabel Overflow](docs/input-label-overflow.md)

## 3D Support

The `hxmaker-openfl` backend provides 3D rendering. Enable `hxmaker_3d` in the project, set `depth-buffer="true"` on the window, and call `Hxmaker.setScene3D(scene, camera)` after initialization. By default, hxmaker draws the main 3D scene before its 2D UI. [Setup guide](doc/3d-direct.md#接入) · [Direct rendering sample](samples/3d/direct/project.xml)

| Module | Supported features | Documentation |
| --- | --- | --- |
| Scenes, cameras, and picking | `Scene3D` and `Node3D` provide hierarchies, transforms, visibility, and on-demand rendering. Perspective and orthographic cameras support screen picking and world-space ray queries. Hits can identify the mesh, triangle, instance, or static batch part. | [Direct rendering](doc/3d-direct.md) |
| Geometry and batching | Primitives, custom indexed meshes, vertex colors, and a second UV set. Supports GPU instancing with a fallback, static and skinned mesh batching, frustum culling, optional spatial indexing, and geometry LOD. | [Geometry](doc/3d-geometry.md) · [Spatial indexing and LOD](doc/3d-spatial.md) |
| Models and animation | Self-contained GLB 2.0 loading, model instantiation, shared geometry and textures, node attachments, and GPU skinning with a CPU fallback. Supports crossfades, state machines, animation marker events, reduced pose sampling rates, and synchronized pose sharing. | [GLB and skinning](doc/3d-model.md) · [Animation states and markers](doc/3d-character.md#动画时间点) |
| Materials, lighting, and shadows | Metallic-roughness PBR with base color, normal, occlusion, and emissive maps. Supports alpha masking and blending, toon shading, rim lighting, outlines, lightmaps, and custom fragment shaders. Lighting includes directional, point, and spot lights, main light shadows, environment IBL, and local reflection probes. | [Lighting and materials](doc/3d-lighting.md) |
| Sky, environment, and effects | Gradient, panoramic, cubemap, and procedural skies with sky blending, sun and moon, stars, approximate atmospheric scattering, dynamic and volumetric clouds, and cloud shadows. Includes distance fog, bloom, particles, trails, instanced billboards, planar decals, wind fields, and water with ripples and optional mirrored reflections. | [Sky and environment](doc/3d-lighting.md) · [Wind and water](doc/3d-effects.md) |
| Multiple cameras and post-processing | Secondary cameras render the scene or a selected subtree to a `RenderTexture3D` for use in 3D materials or on-screen insets. Each view can set its own resolution and update interval or refresh on demand. The main view supports resolution scaling, FXAA, color grading, and depth of field. | [Secondary views and post-processing](doc/3d-views.md) |
| Collision, characters, and input | Box and ramp colliders support layer-filtered raycasts, sphere and capsule overlaps and sweeps, ground queries, and trigger filtering. Kinematic characters can slide along walls, traverse slopes and steps, and jump. Includes orbit and follow cameras, keyboard bindings, and an action API for forwarding touch or gamepad input. | [Character controls](doc/3d-character.md) |
| Navigation and pathfinding | Regular grids and 3D waypoint graphs support A* search, passability changes, and path invalidation. Navigation agents can drive characters along paths, pause and resume movement, and replan when obstacles change. | [3D navigation](doc/3d-navigation.md) |
| Scenes, prefabs, and terrain | Save, load, and instantiate scenes and prefabs from JSON with stable node IDs, shared geometry and textures, and external GLB references. Includes chunked heightfields, localized terrain edits, height queries, and Blender export tools for scenes and prefabs. | [Scenes and asset tools](doc/3d-scene.md) |
| Quality and performance | Device capability detection, manual and automatic quality tiers, effect fallbacks, GPU resource residency, and a soft GPU memory budget. The performance lab records draw calls, vertices, indices, instances, uploads, estimated GPU memory, and frame timings. | [Quality settings](doc/3d-quality.md) · [GPU residency](doc/3d-residency.md) · [Performance lab](samples/3d/performance/README.md) |

- GLB animation supports `STEP` and `LINEAR` interpolation. Morph targets, sparse accessors, and compressed meshes remain outside the supported import features. [GLB import scope](doc/3d-model.md#本阶段范围)
- Chunked terrain supports height queries and chunk rebuilding. Projects configure character colliders and navigation passability data. [Terrain](doc/3d-scene.md#地形与网格区块) · [Collision](doc/3d-character.md) · [Navigation](doc/3d-navigation.md)
- The roadmap records desktop WebGL verification by module. Mobile devices, mini-game runtimes, context recovery, performance when moving between regions, and rendering with zygameui still need verification on the target devices or in the host project. [Verification and roadmap](doc/3d-roadmap.md)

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
- XML-driven UI: `hx.macro.UIBuilder`, `hx.ui.UIManager`, `hx.ui.UIAssets` and `UIMoudle` build interfaces with compile-time type-safe bindings, styles, and temporary styles. See [XML UI Layout Guide](doc/ui-system.md).
- Components: `Button`, `Scroll` (iOS-like elastic scrolling, `vScrollBar` / `hScrollBar`, `autoVisible`, mouse wheel), `ListView` (virtual list, right-click selection, `selectedIndex` / `selectedItem`), `Tree` (VSCode explorer style, virtual list, Shift+Ctrl multi-select), `FinderView`, `BreadcrumbBar`, `ContextMenu` (with `ContextMenuContext`, events OPENING/OPENED/CLOSED), `Splitter` / `SplitterBox`, `Stack`, `FlowBox`, `InputLabel`, `ImageLoader`, `TimelineAnimate`.
- Context menu usage: set `display.contextMenu = menu`, or call `menu.show(owner, stageX, stageY, target)`. See [Context Menus](docs/通用右键菜单.md).
- Breadcrumb bar: set `items:Array<BreadcrumbItem>` and listen to `BreadcrumbBar.NAVIGATE`. See [Breadcrumb Navigation](docs/面包屑导航栏.md).

# Input and Focus
- `InputLabel`: placeholder, password mode (`displayAsPassword`), centered text, single-line/multi-line overflow with internal `maskRect` scrolling (see [InputLabel Overflow](docs/input-label-overflow.md)).
- Tab focus switching: display objects implementing `hx.display.ITabFocusable` (`tabEnabled`, `tabIndex`, `focus()`) participate in stage Tab / Shift+Tab navigation. `InputLabel` enables this by default. `Stage.tabFocusFallback` controls whether focus falls back to the first or last candidate. See [Tab Focus Navigation](docs/Tab焦点切换.md).

# Compressed Textures (ASTC)
- Build-time ASTC encoding via `hx.marco.ASTCMarco.build("Assets", "assets", options)` with `hx-astcenc` and `--define hx_astcenc`. Supports `block`, `quality`, `alphaPremultiply`, optional `zlib` lossless compression, caching and `verifyHashes`.
- CLI support: `haxelib run hxmaker build openfl <targets...>` and `haxelib run hxmaker prepare openfl <targets...>`.
- Runtime `Assets` loads `.astc` resources transparently without code changes. See [ASTC Textures](docs/ASTC.md).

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

[Chinese Version](README_CN.md)
