package hx.ui;

import haxe.io.Bytes;
import hx.assets.Future;
import hx.assets.AssetsBundle;
import hx.utils.Timer;
import hx.core.Hxmaker;
import hx.display.Stage;
import hx.display.Particle;
import hx.display.ImageLoader;
import hx.display.InputLabel;
import hx.display.Quad;
import hx.display.Graphics;
import hx.display.graphics.XmlGraphics;
import hx.display.MovieClip;
import hx.display.Spine;
import hx.display.ListView;
import hx.display.FinderView;
import hx.display.BreadcrumbBar;
import hx.display.Tree;
import hx.display.Scroll;
import hx.display.BitmapLabel;
import hx.display.FlowBox;
import hx.display.Stack;
import hx.display.Scene;
import hx.geom.Point;
import hx.geom.Rectangle;
import hx.utils.ScaleUtils;
import hx.assets.Sound;
import hx.assets.Atlas;
import hx.display.DisplayObjectContainer;
import hx.display.BitmapData;
import hx.display.HBox;
import hx.display.VBox;
import hx.display.Splitter;
import hx.display.SplitterBox;
import hx.display.Direction;
import hx.display.Button;
import hx.display.TextFormat;
import hx.display.Label;
import hx.layout.AnchorLayout;
import hx.layout.AnchorLayoutData;
import hx.layout.SplitterLayoutData;
import haxe.io.Path;
import hx.assets.Assets;
import hx.display.Image;
import hx.display.DisplayObject;
#if (spine_haxe || spine_hx)
import spine.SkeletonData;
#end

using hx.utils.XmlTools;
using StringTools;

class UIManager {
	/**
	 * 资源列表
	 */
	public static var assetsList:Array<Assets> = [];

	public static function clean():Void {
		for (assets in assetsList) {
			assets.clean();
		}
		unbindAll();
	}

	public static function unbindAll():Void {
		assetsList = [];
	}

	/**
	 * 绑定资源
	 * @param assets 
	 */
	public static function bindAssets(assets:Assets) {
		if (assets != null) {
			if (assetsList.indexOf(assets) == -1)
				assetsList.push(assets);
			@:privateAccess assets.__isBindAssets = true;
		}
	}

	/**
	 * 解除绑定资源
	 * @param assets 
	 */
	public static function unbindAssets(assets:Assets) {
		if (assets != null) {
			assetsList.remove(assets);
			@:privateAccess assets.__isBindAssets = false;
		}
	}

	/**
	 * 获得位图资源
	 * @param id 
	 * @return BitmapData
	 */
	public static function getBitmapData(id:String):BitmapData {
		for (assets in assetsList) {
			var bitmapData = assets.getBitmapData(id);
			if (bitmapData != null) {
				return bitmapData;
			}
		}
		return null;
	}

	/**
	 * 获得对象资源
	 * @param id 
	 * @return Dynamic
	 */
	public static function getObject(id:String):Dynamic {
		for (assets in assetsList) {
			var object = assets.getObject(id);
			if (object != null) {
				return object;
			}
		}
		return null;
	}

	/**
	 * 读取当前布局文件
	 * @param id 
	 * @return String
	 */
	public static function getString(id:String):String {
		for (assets in assetsList) {
			var str = assets.getString(id);
			if (str != null) {
				return str;
			}
		}
		return null;
	}

	/**
	 * 获取所有资源包
	 */
	public static function getAssetsBundleList():Map<String, AssetsBundle> {
		var list = new Map<String, AssetsBundle>();
		for (assets in assetsList) {
			for (key => value in assets.bundles) {
				list.set(key, value);
			}
			for (assets in assets.uiAssetses) {
				for (key => value in assets.bundles) {
					list.set(key, value);
				}
			}
		}
		return list;
	}

	/**
	 * 从资源包加载字节数据
	 * @param file 
	 * @return Bytes
	 */
	public static function getBytesByBundle(file:String):Bytes {
		var list = getAssetsBundleList();
		for (key => value in list) {
			if (value.has(file)) {
				return value.get(file);
			}
		}
		return null;
	}

	/**
	 * 资源包中是否存在该文件，不触发解压或解码。
	 * @param file
	 * @return 是否存在
	 */
	public static function hasBytesByBundle(file:String):Bool {
		for (key => value in getAssetsBundleList()) {
			if (value.has(file))
				return true;
		}
		return false;
	}

	/**
	 * 从资源包加载位图资源
	 * @param file 
	 * @return Future<BitmapData>
	 */
	public static function loadBitmapDataFromAssetsBundle(file:String):Future<BitmapData> {
		var list = getAssetsBundleList();
		for (key => value in list) {
			if (value.has(file)) {
				return value.loadBitmapData(file);
			}
		}
		return null;
	}

	/**
	 * 获得资源包
	 * @param id 
	 * @return AssetsBundle
	 */
	public static function getAssetsBundle(id:String):AssetsBundle {
		for (assets in assetsList) {
			var bundle = assets.getAssetsBundle(id);
			if (bundle != null) {
				return bundle;
			}
		}
		return null;
	}

	/**
	 * 获得SkeletonData数据
	 * @param name spine名称
	 * @param json 如果不提供，则自动以name为命名获得
	 * @return SkeletonData
	 */
	public static function getSkeletonData(name:String, json:String = null):SkeletonData {
		for (assets in assetsList) {
			var data = assets.getSkeletonData(name, json);
			if (data != null) {
				return data;
			}
		}
		return null;
	}

	public static function getUIAssets(id:String):UIAssets {
		for (assets in assetsList) {
			var uiAssets = assets.getUIAssets(id);
			if (uiAssets != null) {
				return uiAssets;
			}
		}
		return null;
	}

	/**
	 * 获得样式xml
	 * @param id 
	 * @return Xml
	 */
	public static function getStyle(id:String):Xml {
		for (assets in assetsList) {
			var style = assets.styles.get(id);
			if (style != null) {
				return style;
			}
		}
		return null;
	}

	/**
	 * 读取纹理图集
	 * @param id 
	 * @return Atlas
	 */
	public static function getAtlas(id:String):Atlas {
		for (assets in assetsList) {
			var atlas = assets.getAtlas(id);
			if (atlas != null) {
				return atlas;
			}
		}
		return null;
	}

	/**
	 * 读取声音
	 * @param id 
	 * @return Sound
	 */
	public static function getSound(id:String):Sound {
		for (assets in assetsList) {
			var sound = assets.getSound(id);
			if (sound != null) {
				return sound;
			}
		}
		return null;
	}

	@:noCompletion private static var __instance:UIManager;

	public static function getInstance() {
		if (__instance == null) {
			__instance = new UIManager();
		}
		return __instance;
	}

	private var __types:Map<String, Class<Dynamic>> = ["atlas" => null];
	private var __applyAttributes:Map<String, Dynamic->Xml->Assets->Void> = [];
	private var __createInstance:Map<String, Xml->DisplayObject> = [];

	private function new() {
		__applyAttributes.set("default", (display:DisplayObject, xml:Xml, assets:Assets) -> {
			// 默认行为
			var parent = display.parent;
			var useAnchor:Bool = false;
			var percentWidth:Null<Float> = null;
			var percentHeight:Null<Float> = null;
			for (key in xml.attributes()) {
				switch key {
					case "mouseEnabled":
						display.mouseEnabled = xml.get("mouseEnabled") == "true";
					case "mouseChildren":
						if (display is DisplayObjectContainer) cast(display, DisplayObjectContainer).mouseChildren = xml.get("mouseChildren") == "true";
					case "visible":
						display.visible = xml.get("visible") == "true";
					case "hide":
						display.hide = xml.get("hide") == "true";
					case "id":
						display.name = xml.get("id");
					case "x":
						display.x = xml.getFloatValue("x");
					case "y":
						display.y = xml.getFloatValue("y");
					case "width":
						var value = xml.get("width");
						if (value.indexOf("%") != -1) {
							percentWidth = Std.parseFloat(value.replace("%", ""));
						} else {
							display.width = xml.getFloatValue("width");
						}
					case "height":
						var value = xml.get("height");
						if (value.indexOf("%") != -1) {
							percentHeight = Std.parseFloat(value.replace("%", ""));
						} else {
							display.height = xml.getFloatValue("height");
						}
					case "alpha":
						display.alpha = Std.parseFloat(xml.get("alpha"));
					case "scale":
						display.scaleX = Std.parseFloat(xml.get("scale"));
						display.scaleY = Std.parseFloat(xml.get("scale"));
					case "scaleX":
						display.scaleX = Std.parseFloat(xml.get("scaleX"));
					case "scaleY":
						display.scaleY = Std.parseFloat(xml.get("scaleY"));
					case "rotation":
						display.rotation = Std.parseFloat(xml.get("rotation"));
					case "left", "right", "top", "bottom", "centerX", "centerY", "fill":
						// 意味着需要使用AnchorLayoutData数据
						useAnchor = true;
					case "size", "percentSize":
						// 分割布局的尺寸声明，配合SplitterLayout使用
						if (!(display.layoutData is SplitterLayoutData)) {
							display.layoutData = new SplitterLayoutData();
						}
						var splitData:SplitterLayoutData = cast display.layoutData;
						if (key == "size") {
							splitData.size = xml.getFloatValue("size");
						} else {
							splitData.percentSize = xml.getFloatValue("percentSize");
						}
					case "blendMode":
						display.blendMode = xml.get("blendMode");
					case "colorTransform":
						var colorTransform = xml.get("colorTransform");
						var colors = colorTransform.split(" ");
						if (colors.length == 2) {
							// 0xffffff 0.5格式
							display.setColorTransform(Std.parseInt(colors[0]), Std.parseFloat(colors[1]));
						}
					default:
						var classType = UIAssets.moudle.getClassType(display);
						if (classType != null) {
							if (classType.attributes.exists(key))
								classType.attributes.get(key).setValue(display, xml.get(key));
						}
				}
			}
			if (useAnchor || percentHeight != null || percentWidth != null) {
				if (display.parent != null && display.parent.layout == null) {
					display.parent.layout = new AnchorLayout();
				}
				var layoutData = new AnchorLayoutData(xml.getFloatValue("top"), xml.getFloatValue("right"), xml.getFloatValue("bottom"),
					xml.getFloatValue("left"), xml.getFloatValue("centerX"), xml.getFloatValue("centerY"),
					xml.exists("fill") ? xml.get("fill") == "true" : false);
				display.layoutData = layoutData;
				layoutData.percentWidth = percentWidth;
				layoutData.percentHeight = percentHeight;
			}
		});
		addAttributesParse(BreadcrumbBar, function(obj:BreadcrumbBar, xml:Xml, assets:Assets) {
			if (xml.exists("emptyText"))
				obj.emptyText = xml.get("emptyText");
			if (xml.exists("disabled"))
				obj.disabled = xml.get("disabled") == "true";
			var format = obj.textFormat;
			if (xml.exists("font"))
				format.font = xml.get("font");
			if (xml.exists("fontSize")) {
				var size = Std.parseInt(xml.get("fontSize"));
				if (size != null)
					format.size = size;
			}
			if (xml.exists("color")) {
				var color = Std.parseInt(xml.get("color"));
				if (color != null)
					format.color = color;
			}
			obj.textFormat = format;
			var appearance = obj.appearance;
			for (key in ["currentColor", "disabledColor", "separatorColor", "hoverColor"]) {
				if (xml.exists(key)) {
					var value = Std.parseInt(xml.get(key));
					if (value != null)
						Reflect.setField(appearance, key, value);
				}
			}
			for (key in [
				"padding",
				"itemPadding",
				"separatorWidth",
				"ellipsisWidth",
				"minimumCurrentWidth",
				"hoverAlpha"
			]) {
				if (xml.exists(key))
					Reflect.setField(appearance, key, Std.parseFloat(xml.get(key)));
			}
			obj.appearance = appearance;
		});
		addAttributesParse(Button, function(obj:Button, xml:Xml, assets:Assets) {
			var color = xml.get("color");
			var fontSize = xml.get("fontSize");
			var textformat = createTextformat(color, fontSize);
			if (textformat != null) {
				obj.textFormat = textformat;
			}
			for (key in xml.attributes()) {
				switch key {
					case "src":
						var id = xml.getStringId("src");
						obj.skin = {
							up: getBitmapData(id) ?? assets.getBitmapData(id)
						};
					case "text":
						obj.text = xml.get("text");
					case "scale9Grid":
						var rect = xml.get("scale9Grid");
						var rects = rect.split(" ");
						var grid = new Rectangle(Std.parseFloat(rects[0]), Std.parseFloat(rects[1]), Std.parseFloat(rects[2]), Std.parseFloat(rects[3]));
						obj.scale9Grid = grid;
					case "labelOffsetPoint":
						var point = xml.get("labelOffsetPoint");
						var points = point.split(" ");
						obj.labelOffsetPoint = new Point(Std.parseFloat(points[0]), Std.parseFloat(points[1]));
				}
			}
		});
		addAttributesParse(ImageLoader, function(obj:ImageLoader, xml:Xml, assets:Assets) {
			if (xml.exists("src")) {
				var data = xml.get("src");
				data = Path.withoutDirectory(Path.withoutExtension(data));
				var bitmapData:BitmapData = getBitmapData(data) ?? assets.getBitmapData(data);
				if (bitmapData != null)
					obj.data = bitmapData;
				else
					obj.data = xml.get("src");
			}
			if (xml.exists("scale9Grid")) {
				var rect = xml.get("scale9Grid");
				var rects = rect.split(" ");
				var grid = new Rectangle(Std.parseFloat(rects[0]), Std.parseFloat(rects[1]), Std.parseFloat(rects[2]), Std.parseFloat(rects[3]));
				obj.scale9Grid = grid;
			}
			if (xml.exists("scaleWidth"))
				obj.scaleWidth = Std.parseFloat(xml.get("scaleWidth"));
			if (xml.exists("scaleHeight"))
				obj.scaleHeight = Std.parseFloat(xml.get("scaleHeight"));
		});
		addAttributesParse(Stack, function(obj:Stack, xml:Xml, assets:Assets) {
			if (xml.exists("currentId")) {
				obj.currentId = xml.get("currentId");
			}
		});
		addAttributesParse(Image, function(obj:Image, xml:Xml, assets:Assets) {
			if (xml.exists("src")) {
				var data = xml.get("src");
				data = Path.withoutDirectory(Path.withoutExtension(data));
				obj.data = getBitmapData(data) ?? assets.getBitmapData(data);
			}
			if (xml.get("repeat") == "true") {
				obj.repeat = true;
			}
			if (xml.exists("smoothing")) {
				obj.smoothing = xml.get("smoothing") == "true";
			}
			if (xml.exists("scale9Grid")) {
				var rect = xml.get("scale9Grid");
				var rects = rect.split(" ");
				var grid = new Rectangle(Std.parseFloat(rects[0]), Std.parseFloat(rects[1]), Std.parseFloat(rects[2]), Std.parseFloat(rects[3]));
				obj.scale9Grid = grid;
			}
		});
		addAttributesParse(BitmapLabel, function(obj:BitmapLabel, xml:Xml, assets:Assets) {
			if (xml.exists("src")) {
				var data = xml.get("src");
				data = Path.withoutDirectory(Path.withoutExtension(data));
				obj.atlas = getAtlas(data) ?? assets.atlases.get(data);
			}
			if (xml.exists("text") && xml.get("autoClear") != "true") {
				obj.data = xml.get("text");
			}
			if (xml.exists("fontName")) {
				obj.fontName = xml.get("fontName");
			}
			if (xml.exists("space")) {
				obj.space = Std.parseFloat(xml.get("space"));
			}
			if (xml.exists("hAlign")) {
				obj.horizontalAlign = xml.get("hAlign");
			}
			if (xml.exists("vAlign")) {
				obj.verticalAlign = xml.get("vAlign");
			}
		});
		addAttributesParse(Label, function(obj:Label, xml:Xml, assets:Assets) {
			if (xml.exists("text") && xml.get("autoClear") != "true") {
				obj.data = xml.get("text");
			}
			var color = xml.get("color");
			var fontSize = xml.get("fontSize");
			var textformat = createTextformat(color, fontSize);
			if (textformat != null) {
				obj.textFormat = textformat;
			}
			if (xml.exists("hAlign")) {
				obj.horizontalAlign = xml.get("hAlign");
			}
			if (xml.exists("vAlign")) {
				obj.verticalAlign = xml.get("vAlign");
			}
			if (xml.exists("stroke")) {
				var strokeColor = xml.get("strokeColor")?.trim();
				if (strokeColor != null && strokeColor.startsWith("#"))
					strokeColor = "0x" + strokeColor.substr(1);
				// 校验完整的 RGB 值，避免 parseInt 把带有非法后缀的值截断成颜色。
				var rgb = strokeColor != null && ~/^(0[xX][0-9a-fA-F]{1,6}|[0-9]{1,8})$/.match(strokeColor) ? Std.parseInt(strokeColor) : null;
				obj.stroke(rgb != null && rgb <= 0xffffff ? rgb : 0x0, Std.parseInt(xml.get("stroke")));
			}
		});
		addAttributesParse(InputLabel, function(obj:InputLabel, xml:Xml, assets:Assets) {
			if (xml.exists("text") && xml.get("autoClear") != "true") {
				obj.data = xml.get("text");
			}
			var color = xml.get("color");
			var fontSize = xml.get("fontSize");
			var textformat = createTextformat(color, fontSize);
			if (textformat != null) {
				obj.textFormat = textformat;
			}
			if (xml.exists("placeholder")) {
				obj.placeholder = xml.get("placeholder");
			}
			var color = xml.get("placeholderColor");
			var textformat = createTextformat(color, fontSize);
			if (textformat != null) {
				obj.placeholderTextFormat = textformat;
			}
		});
		addAttributesParse(FlowBox, function(obj:FlowBox, xml:Xml, assets:Assets) {
			if (xml.exists("gap")) {
				obj.gap = xml.getFloatValue("gap");
			}
			if (xml.exists("gapX")) {
				obj.gapX = xml.getFloatValue("gapX");
			}
			if (xml.exists("gapY")) {
				obj.gapY = xml.getFloatValue("gapY");
			}
		});
		addAttributesParse(VBox, function(obj:VBox, xml:Xml, assets:Assets) {
			if (xml.exists("gap")) {
				obj.gap = xml.getFloatValue("gap");
			}
			if (xml.exists("fill")) {
				obj.fill = xml.get("fill") == "true";
			}
			if (xml.exists("hAlign")) {
				obj.horizontalAlign = xml.get("hAlign");
			}
		});
		addAttributesParse(HBox, function(obj:HBox, xml:Xml, assets:Assets) {
			if (xml.exists("gap")) {
				obj.gap = xml.getFloatValue("gap");
			}
			if (xml.exists("fill")) {
				obj.fill = xml.get("fill") == "true";
			}
			if (xml.exists("vAlign")) {
				obj.verticalAlign = xml.get("vAlign");
			}
		});
		addAttributesParse(SplitterBox, function(obj:SplitterBox, xml:Xml, assets:Assets) {
			if (xml.exists("direction")) {
				obj.direction = xml.get("direction") == "vertical" ? Direction.VERTICAL : Direction.HORIZONTAL;
			}
		});
		addAttributesParse(Splitter, function(obj:Splitter, xml:Xml, assets:Assets) {
			if (xml.exists("direction")) {
				obj.direction = xml.get("direction") == "vertical" ? Direction.VERTICAL : Direction.HORIZONTAL;
			}
			if (xml.exists("color")) {
				if (obj.thumb is Quad) {
					cast(obj.thumb, Quad).data = Std.parseInt(xml.get("color"));
				}
			}
			if (xml.exists("autoResize")) {
				obj.autoResizeNeighbors = xml.get("autoResize") == "true";
			}
		});
		addAttributesParse(Scene, function(obj:Scene, xml:Xml, assets:Assets) {});
		addAttributesParse(Scroll, function(obj:Scroll, xml:Xml, assets:Assets) {
			if (xml.exists("scrollXEnable")) {
				obj.scrollXEnable = xml.get("scrollXEnable") == "true";
			}
			if (xml.exists("scrollYEnable")) {
				obj.scrollYEnable = xml.get("scrollYEnable") == "true";
			}
		});
		addAttributesParse(ListView, function(obj:ListView, xml:Xml, assets:Assets) {
			if (xml.exists("scrollXEnable")) {
				obj.scrollXEnable = xml.get("scrollXEnable") == "true";
			}
			if (xml.exists("scrollYEnable")) {
				obj.scrollYEnable = xml.get("scrollYEnable") == "true";
			}
		});
		addAttributesParse(Tree, function(obj:Tree, xml:Xml, assets:Assets) {
			if (xml.exists("rowHeight")) {
				obj.rowHeight = xml.getFloatValue("rowHeight");
			}
			if (xml.exists("indent")) {
				obj.indent = xml.getFloatValue("indent");
			}
			if (xml.exists("virtualBufferCount")) {
				obj.virtualBufferCount = Std.parseInt(xml.get("virtualBufferCount"));
			}
			if (xml.exists("toggleFolderOnClick")) {
				obj.toggleFolderOnClick = xml.get("toggleFolderOnClick") == "true";
			}
			if (xml.exists("twistyToggleOnly")) {
				obj.twistyToggleOnly = xml.get("twistyToggleOnly") == "true";
			}
			if (xml.exists("rightClickSelectEnabled")) {
				obj.rightClickSelectEnabled = xml.get("rightClickSelectEnabled") == "true";
			}
		});
		addAttributesParse(FinderView, function(obj:FinderView, xml:Xml, assets:Assets) {
			if (xml.exists("rowHeight")) {
				obj.rowHeight = xml.getFloatValue("rowHeight");
			}
			if (xml.exists("iconSize")) {
				obj.iconSize = xml.getFloatValue("iconSize");
			}
			if (xml.exists("virtualBufferCount")) {
				obj.virtualBufferCount = Std.parseInt(xml.get("virtualBufferCount"));
			}
			if (xml.exists("foldersFirst")) {
				obj.foldersFirst = xml.get("foldersFirst") == "true";
			}
			if (xml.exists("showParentRow")) {
				obj.showParentRow = xml.get("showParentRow") == "true";
			}
			if (xml.exists("rightClickSelectEnabled")) {
				obj.rightClickSelectEnabled = xml.get("rightClickSelectEnabled") == "true";
			}
		});
		#if (spine_haxe || spine_hx)
		addCreateInstance(Spine, function(xml:Xml):Spine {
			var id = xml.getStringId("src");
			var spine = new Spine(UIManager.getSkeletonData(id));
			if (xml.exists("renderFps")) {
				var fps = Std.parseInt(xml.get("renderFps"));
				if (fps != null && fps > 0) spine.renderFps = fps;
			}
			return spine;
		});
		#end
		addCreateInstance(Particle, function(xml:Xml):Particle {
			var id = xml.getStringId("src");
			var json = xml.getStringId("json");
			var particle = new Particle(UIManager.getObject(json), UIManager.getBitmapData(id));
			if (json != null) {
				particle.start();
			}
			return particle;
		});
		addAttributesParse(Particle, function(obj:Particle, xml:Xml, assets:Assets) {
			var configXml = xml.elementsNamed("particle-config");
			if (configXml.hasNext()) {
				var config = configXml.next();
				obj.applyXmlData(config);
				if (config.exists("auto")) {
					if (config.get("auto") == "true") {
						obj.start();
					}
				} else
					obj.start();
				if (obj.isPlay && config.exists("time")) {
					obj.time = Std.parseFloat(config.get("time"));
				}
			}
		});
		#if (spine_haxe || spine_hx)
		addAttributesParse(Spine, function(obj:Spine, xml:Xml, assets:Assets) {
			var data = obj.skeleton.data;
			var skin = xml.get("skin");
			if (skin != null && skin != "" && data.findSkin(skin) != null) obj.setSkinByName(skin);

			var action = xml.get("action");
			if (action == null || action == "") return;
			// 优先使用完整动画名，找不到时兼容旧布局的目录或扩展名写法。
			if (data.findAnimation(action) == null) {
				var legacyAction = xml.getStringId("action");
				if (legacyAction == "" || legacyAction == action || data.findAnimation(legacyAction) == null) return;
				action = legacyAction;
			}
			var loop = xml.get("loop");
			var track = obj.play(action, 0, loop != "false");
			if (track == null) return;
			// 同一个动画可能复用已有轨道，显式配置时也要更新循环设置。
			if (loop != null) track.loop = loop != "false";
			if (xml.exists("timeScale")) {
				var speed = Std.parseFloat(xml.get("timeScale"));
				if (Math.isFinite(speed) && speed > 0) track.timeScale = speed;
			}
		});
		#end
		addAttributesParse(MovieClip, function(obj:MovieClip, xml:Xml, assets:Assets) {
			if (xml.exists("src")) {
				var id = xml.getStringId("src");
				var atlas = getAtlas(id);
				if (atlas != null) {
					var fps = xml.exists("fps") ? Std.parseInt(xml.get("fps")) : 12;
					var animate = xml.exists("action") ? xml.get("action") : "";
					obj.setBitmapDatas(atlas.getBitmapDatasByName(animate), fps);
					obj.play();
				}
			}
			if (xml.get("repeat") == "true") {
				obj.repeat = true;
			}
			if (xml.exists("smoothing")) {
				obj.smoothing = xml.get("smoothing") == "true";
			}
		});
		addCreateInstance(Graphics, function(xml:Xml):Graphics {
			if (xml.firstElement() != null || xml.exists("d") || xml.exists("viewBox")) return new XmlGraphics();
			return new Graphics();
		});
		addAttributesParse(XmlGraphics, function(obj:XmlGraphics, xml:Xml, assets:Assets):Void {
			obj.configure(xml);
		});
		addAttributesParse(Quad, function(obj:Quad, xml:Xml, assets:Assets) {
			// color
			if (xml.exists("color")) {
				var color = xml.get("color");
				obj.data = Std.parseInt(color);
			}
		});
	}

	/**
	 * 创建单例
	 * @param classType 
	 * @param xml 
	 * @return Dynamic
	 */
	public function createInstance(classType:Class<Dynamic>, xml:Xml):Dynamic {
		var name = Type.getClassName(classType);
		var ui:DisplayObject = __createInstance.exists(name) ? __createInstance.get(name)(xml) : Type.createInstance(classType, []);
		return ui;
	}

	public function createTextformat(color:String, fontSize:String):TextFormat {
		if (color != null || fontSize != null) {
			var colorValue = color != null ? Std.parseInt(color) : 0x0;
			var textFormat = new TextFormat(null, fontSize != null ? Std.parseInt(fontSize) : 26, colorValue);
			return textFormat;
		}
		return null;
	}

	/**
	 * 添加属性解析支持
	 * @param c 
	 * @param func 
	 */
	public function addAttributesParse<T>(c:Class<T>, func:T->Xml->Assets->Void):Void {
		var name = Type.getClassName(c);
		__applyAttributes.set(name, cast func);
	}

	public function addCreateInstance<T>(c:Class<T>, func:Xml->T):Void {
		var name = Type.getClassName(c);
		__createInstance.set(name, cast func);
	}

	/**
	 * 根据名称获得对应的UI类型
	 * @param name 
	 * @return Class<Dynamic>
	 */
	public function getClassType(name:String):Class<Dynamic> {
		if (__types.exists(name)) {
			return __types.get(name);
		}
		var c = Type.resolveClass("hx.display." + name);
		if (c != null) {
			__types.set(name, c);
		}
		return c;
	}

	/**
	 * 应用资源属性
	 * @param ui 
	 * @param attributes 
	 */
	public function applyAttributes(ui:DisplayObject, attributes:Xml, assets:Assets, applySuperClasses:Bool = false):Void {
		// 应用样式
		if (attributes.exists("style")) {
			var id = attributes.get("style");
			var xml = UIManager.getStyle(id);
			if (xml != null) {
				for (key in xml.attributes()) {
					if (!attributes.exists(key)) {
						attributes.set(key, xml.get(key));
					}
				}
			}
		}
		var uiClass:Class<Dynamic> = Type.getClass(ui);
		var name = Type.getClassName(uiClass);
		var parser = __applyAttributes.get(name);
		if (parser != null) {
			parser(ui, attributes, assets);
		} else if (applySuperClasses) {
			uiClass = Type.getSuperClass(uiClass);
			name = Type.getClassName(uiClass);
			parser = __applyAttributes.get(name);
			if (parser != null)
				parser(ui, attributes, assets);
			// Timer.getInstance().nextFrame(parser, ui, attributes, assets);
		}
		__applyAttributes.get("default")(ui, attributes, assets);
	}

	/**
	 * 构造UI
	 * @param id 
	 * @param parent 
	 */
	public function buildUi(id:String, parent:DisplayObjectContainer):Void {
		var id = Path.withoutDirectory(Path.withoutExtension(id));
		var uiAssets = getUIAssets(id);
		if (uiAssets != null) {
			uiAssets.build(parent);
		} else {
			trace("无法构造：" + id);
		}
	}
}
