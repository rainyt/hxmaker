# TimelineAnimate 关键帧动画

[TimelineAnimate](../src/hx/timeline/TimelineAnimate.hx) 位于 `hx.timeline`。引擎通过 `hx.utils.Timer.run(dt)` 驱动播放，无需业务代码再次调用更新。它与旧的 `UIAnimate`、`UIAnimateGroup` 独立，复用 motion.easing 的数学函数。当前仅接入引擎，hxmaker-gui-editor 尚未接入新格式。

## XML 协议 v1

```xml
<Box width="360" height="160">
    <Label id="titleLabel" x="20" y="32" width="200" height="36"
           text="准备开始" fontSize="24" color="0xFFFFFF"/>
    <timeline id="intro" version="1" fps="30" endFrame="45"
              auto="true" playTimes="2" direction="forward" yoyo="false">
        <track target="titleLabel" property="x">
            <key frame="0" value="-80" tween="linear" ease="Quad.easeOut"/>
            <key frame="15" value="20" tween="hold"/>
            <key frame="30" value="20" tween="linear" ease="Quad.easeIn"/>
            <key frame="45" value="360"/>
        </track>
        <track target="titleLabel" property="alpha">
            <key frame="0" value="0" tween="linear"/>
            <key frame="10" value="1"/>
            <key frame="35" value="1" tween="linear"/>
            <key frame="45" value="0"/>
        </track>
    </timeline>
</Box>
```

示例每轮 1.5 秒，正向播放两轮共 3 秒。第 15 帧到第 30 帧标题停留，再向右淡出。编辑器拖到第 20 帧应得到 x 为 20、alpha 为 1，与播放历史无关。

| 字段 | 第一版约定 |
|---|---|
| `id`、`version` | 必填。名称在同一绑定范围内唯一且可用作 Haxe 字段。未知版本只读保留 |
| `fps`、`endFrame` | 帧率默认 30，整数 1～120。结束帧必填，正整数。首帧为 0，末帧可采样，单程秒数为 endFrame / fps。允许末尾留白 |
| `auto`、`playTimes` | 默认 false 和 1。0 表示无限循环，正整数为总轮数，拒绝负数和小数 |
| `direction`、`yoyo` | 默认 forward 和 false。reverse 从末帧开始。往返开启时去程和返程合计一轮，转折点不额外停一帧 |
| `target`、`property` | 目标为同一绑定范围内的显示对象 id 或时间轴所在容器 this。每个目标的每个属性只允许一条轨道 |
| `frame`、`value` | 帧号为 0 到 endFrame 的整数，值为有限数。空轨道跳过绑定，非空轨道的帧号严格递增。首键之前保持首值，末键之后保持末值 |
| `tween`、`ease` | 写在区间起始键上。省略 tween 或填写 `hold` 时保持当前值，到下一键时直接切换。仅 `tween="linear"` 开启补间，可叠加 ease，默认 Linear.easeNone。单写 ease 不开启补间。缓动名称由引擎与编辑器共用白名单 |

首批支持编辑器现有的 `x y width height scaleX scaleY rotation alpha left right top bottom centerX centerY`。沿用引擎属性单位。锚点需匹配父布局且已有对应约束。避免对受布局控制的坐标或尺寸做动画，例如左右拉伸时改 left/right 或给内部对象做动画。不同动画不会互相停止，避免同时写入同一属性。

[缓动白名单](../src/hx/timeline/TimelineEasing.hx) 支持 `Linear.easeNone`，以及 Quad、Cubic、Quart、Quint、Expo、Back、Bounce、Elastic、Sine 的 easeIn、easeOut、easeInOut。

## 空时间轴和旧数据

允许没有 track 的时间轴和没有 key 的轨道。仍需提供有效的 id、版本和正整数 endFrame。播放头、循环次数和完成回调照常运行，空轨道不查找目标、不写属性。无限循环的空时间轴也会持续计时，直到停止或释放。

此前依赖默认插值的时间轴，需要给每个待过渡区间的起始键补上 `tween="linear"`。旧版 UIAnimate 不受影响。

## 构建和绑定

将 `timeline` 放在布局容器内。`UIAssets` 等当前显示树构建完成后再解析目标，允许目标写在时间轴后面。绑定成功且 `auto="true"` 时立即应用起始帧，默认关闭时保留静态布局。无效时间轴会输出诊断并跳过。使用 `UIBuilder` 的类在构建后可直接访问 `intro`，普通容器可调用 `host.getTimeline("intro")` 查找直接挂载的动画，未找到返回 null。

也可以在已有容器 host 上用 Haxe 创建动画。下面的例子只操作宿主本身。

```haxe
import hx.timeline.TimelineAnimate;
import hx.timeline.TimelineData;

var data:TimelineData = {
    id: "pulse", fps: 30, endFrame: 15, yoyo: true, playTimes: 2,
    tracks: [{
        target: "this", property: "alpha",
        keys: [{frame: 0, value: 1.0, tween: "linear"}, {frame: 15, value: 0.3}]
    }]
};
var pulse:TimelineAnimate = new TimelineAnimate(data, host);
pulse.onComplete = function():Void {
    trace("播放结束");
};
pulse.play();
```

直接读取单个 XML 元素可用 `TimelineAnimate.fromXml(element, host, ids)`。构造函数和 fromXml 的第三个参数是目标映射 `Map<String, Dynamic>`，仅使用 this 时可省略。直接构造遇到非法数据会抛出异常。需要单独读取数据时使用 `TimelineParser.parse(element)`。绑定时复制关键帧，修改原始数据后需重新绑定。

## 播放与预览

| 接口 | 行为 |
|---|---|
| `play()`、`replay()` | play 从配置起点启动，播放中重复调用不重置，暂停时继续。replay 清零轮数并立即从配置起点重播 |
| `pause()`、`resume()`、`stop()` | 暂停保留进度和轮数，继续沿原方向前进。停止保留画面并解除调度，下次 play 从头开始 |
| `gotoAndStop(frame)`、`gotoAndPlay(frame)` | 精确定位并停止或按配置方向继续。清零轮数，剩余的第一轮计一次。越界帧限制到有效范围 |
| `sample(frame:Float)` | 直接求值并应用，不启动调度、不改轮数、不发事件。编辑器拖动和运行时播放共用 |
| `dispose()` | 注销更新、清除回调并释放目标引用，允许重复释放 |

- 暴露只读播放帧、状态和已完成轮数。用累计时间计算小数帧，支持掉帧跨多轮。有限播放先判断终点再取模，正放停在末帧，逆放停在首帧，往返停在起点。自然结束只发一次完成通知，手动停止和拖动不触发。
- 只读状态包括 `currentFrame`、`completedLoops`、`isPlaying`、`isPaused`、`isDisposed`。宿主调用 `dispose()` 会释放其时间轴。仅从父级移除并不会停止播放，缓存界面时请按业务需要暂停。
- 预览可调用 `sample(12.5)` 直接应用小数帧。它不会保存或恢复静态布局，退出预览时需由调用者恢复。

## 后续编辑器接入（未实现）

编辑器可复用现有时间轴面板，读写改用 track 和 key，预览复用 sample。旧 animate、animate-group 仅保留在原 XML 中，不再提供编辑入口。涉及旧目标改名或删除时需提示引用风险。

## 待验证场景

- 纯旧布局、纯新布局、混合布局和同一布局多实例。旧动画自动播放、宏访问、停止行为保持原样，保存后旧子树语义不变。
- 首末帧、单键、保持帧、区间缓动、反向拖动、帧率变化、跨轮大步长、无限循环、暂停重播和释放后无更新。
- 两条轨道同时修改不同对象、锚点重排、找不到目标、重复键和未知协议版本。编辑器与运行时对同帧采样结果一致。
- 编辑器新增、移动、删除关键帧，撤销重做，保存重开，退出预览恢复布局。确认时间轴面板不再列出旧动画。
