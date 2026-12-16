package hx.events;

/**
 * 鼠标事件
 */
class MouseEvent extends Event {
	/** 本次输入已被菜单绑定接管，供渲染后端阻止原生菜单。取消打开也算接管。 */
	public var contextMenuHandled:Bool = false;
	@:noCompletion public var contextMenuOwner:hx.display.DisplayObject;
	/**
	 * 点击事件
	 */
	public inline static var CLICK:String = "click";

	/**
	 * 右键点击事件
	 */
	public inline static var RIGHT_CLICK:String = "rightClick";

	/**
	 * 右键按下事件
	 */
	public inline static var RIGHT_MOUSE_DOWN:String = "rightMouseDown";

	/**
	 * 右键抬起事件
	 */
	public inline static var RIGHT_MOUSE_UP:String = "rightMouseUp";

	/**
	 * 中键按下事件
	 */
	public inline static var MIDDLE_MOUSE_DOWN:String = "middleMouseDown";

	/**
	 * 中键抬起事件
	 */
	public inline static var MIDDLE_MOUSE_UP:String = "middleMouseUp";

	/**
	 * 鼠标双击事件
	 */
	public inline static var DOUBLE_CLICK:String = "doubleClick";

	/**
	 * 鼠标按下事件
	 */
	public inline static var MOUSE_DOWN:String = "mouseDown";

	/**
	 * 鼠标移动事件
	 */
	public inline static var MOUSE_MOVE:String = "mouseMove";

	/**
	 * 鼠标抬起事件
	 */
	public inline static var MOUSE_UP:String = "mouseUp";

	/**
	 * 鼠标滚轮事件
	 */
	public inline static var MOUSE_WHEEL:String = "mouseWheel";

	/**
	 * 鼠标进入事件
	 */
	public inline static var MOUSE_OVER:String = "mouseOver";

	/**
	 * 鼠标离开事件
	 */
	public inline static var MOUSE_OUT:String = "mouseOut";

	/**
	 * 鼠标长按事件，按下0.5秒会触发持续性的鼠标事件
	 */
	public inline static var MOUSE_LONG_CLICK:String = "mouseLongClick";

	/**
	 * 鼠标按下的位置X
	 */
	public var stageX:Float = 0;

	/**
	 * 鼠标按下的位置Y
	 */
	public var stageY:Float = 0;

	/**
	 * 指示用户旋转的每个单位应滚动多少行
	 * 鼠标滚轮。正的增量值表示向上滚动；一
	 * 负值表示向下滚动。典型值为1至3，但
	 * 更快的旋转可能会产生更大的值。此设置取决于
	 * 设备和操作系统，通常可由用户配置。这个
	 * 属性仅适用于`MouseEvent.mouseWheel`事件。
	 */
	public var delta:Float = 0;

	/**
	 * 转换为字符串表示
	 * @return 鼠标事件的字符串描述
	 */
	public override function toString():String {
		return "MouseEvent[type=" + type + ", stageX=" + stageX + ", stageY=" + stageY + ", delta=" + delta + "]";
	}
}
