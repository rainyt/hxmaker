# UI 系统与 XML 布局编写规范

适用于 AI 和开发者新建、修改、审查 hxmaker 界面 XML。项目构建文件 `project.xml`、图集和字体描述文件使用各自的格式。

## 生成前先确认

1. 找到加载该文件的 Haxe 代码，确认构建入口、宿主类型和可用宽高。修改已有布局时保留外部使用的 `id`、组件类型、资源路径及层级依赖。
2. 查看同项目相邻布局和资源配置。标签、属性区分大小写。普通标签由 `UIManager.getClassType` 查找，默认尝试 `hx.display.标签名`，对应类必须能在运行时解析。
3. 优先使用下表中的属性。新增写法先查 [UIManager.hx](../src/hx/ui/UIManager.hx) 中的通用解析器、对应类的 `addAttributesParse` 和项目扩展。Haxe 的公开字段不保证能写进 XML，未知属性可能被静默忽略。无法确认的交互、数据绑定和动态样式放在 Haxe 中处理。

## 可直接改写的模板

假设文件为 `assets/ui/MainMenu.xml`，宿主为已有的 `Box`，通过 `build(menu)` 构建。示例无需图片资源。

```xml
<Box width="360" height="160">
    <Quad left="0" right="0" top="0" bottom="0" color="0x202734"/>
    <Label id="menuTitle" left="20" right="20" top="16" height="32"
           text="主菜单" fontSize="22" color="0xFFFFFF"/>
    <HBox left="20" bottom="20" width="320" height="44" gap="16">
        <Button id="startBtn" width="152" height="44" text="开始" fontSize="18" color="0xFFFFFF"/>
        <Button id="helpBtn" width="152" height="44" text="帮助" fontSize="18" color="0xFFFFFF"/>
    </HBox>
</Box>
```

背景先添加。标题左右各留 20，按钮行由外层锚点定位，行内两个按钮的宽度加间距正好为 320。按钮皮肤按项目实际资源补充 `src`。文本写在属性中，特殊字符使用 XML 转义，例如 `text="音乐 &amp; 音效"`。

## 构建入口决定根节点行为

使用单个根元素。新文件优先用 `Box`，需要自动排列时先确认谁负责创建排列容器。

| 入口 | 根节点行为 | 编写要求 |
|---|---|---|
| `ui.build(host)` | 将根属性应用给已有宿主，只创建其子节点 | 根标签不会改变宿主类型。根写 `VBox` 不能让普通宿主自动纵排。避免给根写 `id`，它会改宿主的 `name`，不会作为新子项登记 |
| `ui.build(host, true)` | 创建根并加入宿主，再构建子树 | 根用能实例化的容器。需要独立面板时用此方式，保留返回的根引用 |
| `ui.buildItem(xml.firstElement(), host, ids)` | 直接构建传入元素及其子树，使用调用方提供的映射 | 可登记根 `id`。单独调用不执行资源扫描和 `build` 的下一帧动画初始化 |

根节点需要相对外部容器定位时，先保证它已有父级，且父级尺寸和布局明确。不要把面板的固定宽高直接应用到全局舞台。

实例可对照 [BreadcrumbDemo.xml](../samples/breadcrumb-bar/Assets/views/BreadcrumbDemo.xml) 和 [Main.hx](../samples/breadcrumb-bar/Source/Main.hx)，该示例采用第三种入口。

## 布局选择

| 目标 | 推荐写法 | 结果 |
|---|---|---|
| 固定位置 | `x="16" y="12" width="120" height="32"` | 适合无自动排列的父容器 |
| 撑满父容器 | `left="0" right="0" top="0" bottom="0"` | 跟随父级尺寸 |
| 底部居中 | `centerX="0" bottom="16" width="160" height="40"` | 水平居中，底部留 16 |
| 居中且宽度占一半 | `centerX="0" centerY="0" width="50%" height="32"` | 百分比相对父级 |
| 行列或换行 | `HBox`、`VBox`、`FlowBox` | 容器控制直接子项的排列，局部锚点可放进有明确尺寸的内层 `Box` |

- 锚点或百分比会生成 `AnchorLayoutData`。仅当父级已有实例且 `layout == null` 时，解析器才自动给它安装 `AnchorLayout`。已有排列布局时别依赖直接子项的锚点。
- [AnchorLayout](../src/hx/layout/AnchorLayout.hx) 先算百分比，再算锚点。左右同时指定会重算宽度，上下同理。单边加中心也会拉伸，例如 `left="0" centerX="0"` 占左半边。每个轴只写表达意图所需的约束。
- `fill="true"` 不能通用地铺满父级。锚点布局对 `Image` 按舞台尺寸计算缩放，`HBox`、`VBox` 还会读取自身的 `fill`。即使写 `fill="false"` 也会触发锚点数据创建。
- 分割布局的直接子项使用 `size` 或 `percentSize`。同一节点混用锚点或百分比宽高会覆盖 `SplitterLayoutData`。

## 常用属性速查

数值不加 `px`，布尔值用小写 `true`、`false`，颜色统一写 `0xRRGGBB`。下表列出常用解析项，项目扩展另查。

| 标签 | 属性与用途 |
|---|---|
| 通用 | `id`、`x`、`y`、`width`、`height`、`left`、`right`、`top`、`bottom`、`centerX`、`centerY`、`alpha`、`visible`、`hide`、`scale`、`scaleX`、`scaleY`、`rotation`、`mouseEnabled`，容器另有 `mouseChildren` |
| `Label` | `text`、`fontSize`、`color`、`hAlign`、`vAlign`、`stroke`、`strokeColor` |
| `InputLabel` | `text`、`fontSize`、`color`、`placeholder`、`placeholderColor`。它与 Label 在 `autoClear="true"` 时都会跳过初始文本赋值 |
| `Button` | 直接写 `text`、`fontSize`、`color`。皮肤 `src` 设置普通态，支持 `scale9Grid="8 8 16 16"`、`labelOffsetPoint="0 2"` |
| `Image` | `src`、`repeat`、`smoothing`、`scale9Grid`。九宫格按 x、y、宽、高写四个数字，单空格分隔 |
| `Quad` | `color`，配合尺寸或四边锚点 |
| `HBox` / `VBox` | 均有 `gap`、`fill`。横排用 `vAlign`，纵排用 `hAlign` |
| `FlowBox` | `gap` 或分别写 `gapX`、`gapY` |
| `SplitterBox` / `Splitter` | `direction="vertical"` 或 `horizontal`，分隔条还支持 `color`、`autoResize` |
| `Scroll` / `ListView` | `scrollXEnable`、`scrollYEnable`。数据与渲染器见[滚动与列表](scroll-and-list.md) |

其他组件如 `Stack`、`Scene`、`BitmapLabel`、`ImageLoader`、`Tree`、`FinderView`、`BreadcrumbBar`、`Spine`、`Particle`、`MovieClip` 需分别查对应解析器和构造逻辑。默认 `applyAttributes` 不向上调用父类专属解析器。

## 资源、样式和复用

- [UIAssets.parseXml](../src/hx/ui/UIAssets.hx) 递归扫描依赖。`Image`、`Button`、`ImageLoader`、`Particle` 的 `src` 不含冒号时按位图路径加载，例如 `src="assets/ui/play.png"`。普通图片路径不会自动拼接 XML 所在目录。含冒号会跳过这一步，需确认已有资源来源。
- `Image`、`Button` 按去目录和扩展名的键查位图，先查 `UIManager`，再查当前资源包。避免不同目录使用同名图片。不要假定局部资源都已全局注册。
- 单独预载可在容器内写 `<sound load="true" path="assets/audio/click.mp3"/>`。小写资源节点还有 `bitmapData`、`atlas`、`font`、`spine`。`load="true"` 让 `buildItem` 跳过实例化，扫描仍会执行。
- `style="Theme:primary"` 触发同目录 `Theme.xml` 的样式加载，节点显式属性优先。扫描早于样式合并，仅在样式中出现的图片需另行保证可用。
- `<xml:PlayerPanel id="playerPanel"/>` 会扫描同目录 `PlayerPanel.xml`。构建时先查项目的 `moudle.xml` 类映射，否则查全局和当前包的 UI 资源。被引用文件用可创建的容器作根，避免循环引用。保留源码中的 `moudle` 拼写。

## Haxe 加载与绑定

[UIBuilder](../src/hx/macro/UIBuilder.hx) 在编译时读取 XML，为带 `id` 的节点生成访问属性。运行时访问仍依赖 `ids` 映射。使用唯一、合法的 Haxe 标识符，避免关键字、已有成员和宏生成的名称。普通嵌套容器共享映射，重复名称可能覆盖或造成编译冲突。宏无法解析类型时可能退回 `DisplayObject`。

```haxe
import hx.assets.AssetObject;
import hx.assets.Assets;
import hx.display.Box;
import hx.ui.UIAssets;

@:build(hx.macro.UIBuilder.build("assets/ui/MainMenu.xml"))
class MainMenuUI extends Box {
    public function new() {
        super();
    }

    // 实例挂到父级后调用一次
    public function loadMenu():Void {
        var ui:UIAssets = new UIAssets("assets/ui/MainMenu.xml");
        ui.onComplete(function(result:AssetObject<Assets>):Void {
            ui.build(this);
            this.menuTitle.data = "选择模式";
        });
        ui.start();
    }
}
```

确保宏能读取磁盘文件，运行时也能访问打包后的路径。先注册回调再启动，构建完成后再访问控件。已有资源队列用 `assets.loadUIAssets("assets/ui/MainMenu.xml")`，只传路径。已注册到全局的界面可用 `UIManager.getInstance().buildUi("MainMenu", host)` 构建。

## 动画

新建多轨关键帧、跳帧、循环或往返动画时，使用 [TimelineAnimate 关键帧动画](timeline-animate-design.md) 的 `<timeline version="1">` 协议。它允许前向引用，默认关闭自动播放。编辑器尚未接入。修改旧布局时保留已有动画类型。

### 旧版 UIAnimate

把以下片段放在模板的 `menuTitle` 之后、根结束标签之前。目标在构建时立即查找，`target="this"` 指当前父容器。

```xml
<animate id="fadeIn" target="menuTitle" duration="0.3" delay="0.1">
    <alpha start="0" end="1"/>
</animate>
```

使用小写 `animate` 或 `animate-group`，组内放 `animate`。属性名作为子标签，起止值为数字。时长和延迟以秒计，可选 `ease="Quad.easeOut"`。`build` 在下一帧初始化动画，默认自动播放。设置 `auto="false"` 后可在初始化完成后通过绑定属性调用 `fadeIn.play(true)`。详见 [UIAnimate.hx](../src/hx/ui/UIAnimate.hx)。

## XML 矢量绘图

在容器内使用 `Graphics`。子指令按顺序绘制到同一个显示对象，只有外层可绑定 id、布局和事件。单条路径可以直接写在外层的 `d` 属性上。

```xml
<Box width="320" height="80">
    <Graphics id="plate" width="100%" height="100%" viewBox="0 0 320 80">
        <Polygon points="12,1 319,1 307,79 1,79" fill="#18212C" stroke="#D9B875" strokeWidth="2"/>
        <Line x1="18" y1="8" x2="300" y2="8" color="#D9B875" thickness="1"/>
    </Graphics>
    <Graphics id="closeIcon" right="16" centerY="0" width="32" height="32"
              viewBox="0 0 24 24" color="0xFFFFFF" strokeWidth="2.4" d="M6 6 L18 18 M18 6 L6 18"/>
</Box>
```

- `viewBox` 写最小 x、最小 y、设计宽、设计高。使用绝对坐标并希望图形随容器缩放时，建议指定 `viewBox`。宽高分别缩放，保持比例时请让目标尺寸和设计比例一致。固定数值宽高可省略 `viewBox`，此时设计原点为零。
- `Path d` 支持 M、L、H、V、Q、C、Z 及对应小写相对命令，支持重复参数。不是完整 SVG 解析器。
- `Line` 用 x1、y1、x2、y2，`Polyline` 和 `Polygon` 用 points。`Rect` 和 `RoundRect` 用 x、y、width、height 和可选 radius。
- `Polygon` 和 `Polyline` 的 points 可用 `w`、`h` 表示当前右边界和下边界，支持紧邻的正负数偏移。坐标之间用逗号或空白分隔。只要一层使用相对坐标，整个 Graphics 就按布局尺寸重算相对顶点，常量坐标和描边保持原尺寸。请给容器预留足够的最小宽高，避免顶点交叉。显式 scale 仍会缩放整个图形。
- 使用相对坐标时可省略 `viewBox`，宽高可分别由固定值、百分比、锚点拉伸或代码赋值提供。宽高都大于零后才绘制。使用百分比时，父容器应能独立确定对应尺寸。
- `Circle` 用 cx、cy、r，`Ellipse` 用 cx、cy、rx、ry，`Arc` 用 cx、cy、r、start、end，角度单位为度。
- 颜色用 #RRGGBB 或 0xRRGGBB。子指令可设 fill、stroke、strokeWidth、alpha。外层用 fillColor 指定填色，fill 仍用于布局。无填色时默认以 currentColor 描边，默认线宽为 1。有填色时需显式声明描边。none 关闭填色或描边。
- 复用时把带 viewBox 的 Graphics 单独保存为同目录 Close.xml，并用 `<xml:Close width="32" height="32" color="0xFF5555"/>` 引用。颜色覆盖仅影响 currentColor。独立构建矢量根节点时使用 `ui.build(host, true)`。运行时可将该对象转为 `hx.display.graphics.XmlGraphics` 设置 color，换色复用已有路径。

下面的背景随父容器拉伸，右上角切口保持 11 像素。

```xml
<Box width="500" height="72">
    <Graphics width="100%" height="100%" mouseEnabled="false">
        <Polygon points="1,1 w-12,1 w-1,12 w-1,h-1 1,h-1"
                 fill="0x171a20" stroke="0x303640" strokeWidth="1.5"/>
    </Graphics>
</Box>
```

## AI 交付前自查

- [ ] XML 只有一个根，标签闭合，属性已转义。根与真实构建入口匹配，没有依赖未确认的 `View` 类型。
- [ ] 文本使用 `text` 和 `fontSize`，没有拿 `value`、`size` 或按钮内的 `<Text>` 设置文字。
- [ ] 每层能解释宽高来源和定位方式，未混用冲突的布局数据。
- [ ] 资源路径、大小写、样式和子布局可追溯到项目文件，未虚构资源。
- [ ] 原有绑定仍可访问，动画目标已先创建。新属性有解析依据，未把 `onClick` 等未经确认的事件属性写入 XML。
