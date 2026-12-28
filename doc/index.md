# Hxmaker 游戏引擎文档

Hxmaker 是一个使用 **Haxe** 语言编写的统一 2D 游戏引擎。它将核心引擎逻辑与渲染后端分离，通过 `IEngine` 接口适配到不同的渲染后端，让你可以用同一套代码发布到多个平台。

## 核心特性

- **引擎与渲染分离** — 核心逻辑不依赖任何特定渲染引擎，可自由适配不同后端
- **完整的显示对象树** — 提供 Image、Label、Button、Graphics 等丰富的显示对象
- **异步资源加载** — 基于 Future 模式的资源管理系统，支持图片、音频、图集、字体等
- **灵活的布局系统** — 内置锚点布局、水平布局、垂直布局、流式布局
- **XML 驱动的 UI 系统** — 通过 XML 声明式构建界面，支持编译时类型安全绑定
- **流程管理系统** — 与渲染解耦的游戏流程管理，灵感来源于 Unity GameFramework
- **粒子系统** — 支持 Cocos2d/Particle Designer JSON 格式的粒子特效
- **骨骼动画** — 集成 Spine 骨骼动画运行时
- **自动批处理** — 引擎自动合批减少 DrawCall，提升渲染性能
- **ASTC 压缩纹理** — 构建期把 PNG 编码为 ASTC，运行时自动替换，降低显存与下载体积
- **多平台支持** — 通过条件编译支持微信、QQ、百度、OPPO、华为等多个小游戏平台

## 支持的渲染后端

| 后端 | 说明 |
|------|------|
| [hxmaker-openfl](https://github.com/rainyt/hxmaker-openfl) | OpenFL 渲染后端（主要支持），可编译为 HTML5、Windows、macOS、Linux、Android、iOS 等平台 |

## 文档目录

### 入门
- [快速开始](getting-started.md) — 安装引擎、创建项目、编写 Hello World

### 开发计划
- [待开发清单](backlog.md) — 2D GPU 实例化、对照场景和兼容要求
- [3D 能力评估与开发路线图](3d-roadmap.md) — 适合的项目、现有限制、9.x 开发建议与验收记录
- [高地巡游与平台验收](3d-platform-acceptance.md)

### 核心概念
- [引擎架构](architecture.md) — 引擎生命周期、显示对象树、事件系统

### 显示对象
- [基础显示对象](display-objects.md) — Image（图片）、Quad（矩形）、Graphics（矢量绘图）、Sprite（精灵）
- [文本系统](text.md) — Label（文本标签）、BitmapLabel（位图字体）、InputLabel（输入框）
- [按钮组件](button.md) — Button 按钮的创建与使用
- [容器与布局](containers-and-layout.md) — Box、HBox、VBox、FlowBox、Stack 及布局系统
- [滚动与列表](scroll-and-list.md) — Scroll 滚动容器、ListView 列表视图
- [树形列表](tree.md) — Tree 树形列表（VSCode 资源管理器风格、虚拟列表）
- [动画系统](animation.md) — MovieClip 帧动画、Spine 骨骼动画、Particle 粒子系统

### 系统功能
- [资源加载](assets.md) — 异步资源加载、Future 模式、资源类型
- [ASTC 纹理](astc.md) — 构建期编码、清单替换与运行时加载
- [场景管理](scene-management.md) — 场景的创建、切换与生命周期
- [UI 系统与 XML 布局编写规范](ui-system.md) — AI 生成模板、属性速查、资源与绑定、自查清单
- [TimelineAnimate 关键帧动画](timeline-animate-design.md) — XML 轨道、关键帧、播放控制与 Haxe 绑定
- [流程系统](procedure.md) — 与渲染解耦的游戏流程管理

### 三维渲染
- [主场景直绘](3d-direct.md) · [模型与动画](3d-model.md) · [光照与天空盒](3d-lighting.md) · [渲染纹理、副相机和后处理](3d-views.md)
- [索引、实例化与静态合批](3d-geometry.md) · [显存预算与跨区对照](3d-residency.md)
- [空间索引、几何 LOD 与动画采样](3d-spatial.md) · [性能实验室](../samples/3d/performance/README.md)
- [相机面片、贴花、风场和水面](3d-effects.md) · [碰撞、角色控制、输入与动画状态](3d-character.md)
- [导航与路径查询](3d-navigation.md) · [三维导航示例](../samples/3d/navigation/README.md)
- [场景序列化、预制体、分块地形与 Blender 工具链](3d-scene.md)
- [场景交互配置、触发区域与导航标记](3d-interactions.md)
- [地形碰撞与角色行走](3d-scene.md#91-地形碰撞与角色行走) · [地形导航与动态障碍](3d-navigation.md#92-地形导航与动态障碍)

### 进阶
- [高级功能](advanced.md) — 滤镜与混合模式、编译时宏、自定义渲染后端
- [CLI 工具](cli-tools.md) — 命令行项目脚手架工具

## 快速上手

```haxe
// 1. 创建一个继承 Stage 的游戏主类
class GameMain extends Stage {
    override function onStageInit():Void {
        // 2. 创建一张图片
        var image = new Image("myImage");
        image.x = 100;
        image.y = 200;
        this.addChild(image);
    }
}

// 3. 在 Main.hx 中启动引擎
class Main extends HxmakerApplication {
    public function new() {
        super();
        this.init(GameMain, 1920, 1080);
    }
}
```

详细的安装和配置步骤请查看 [快速开始](getting-started.md)。
