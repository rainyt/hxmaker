package hx.macro;

import sys.io.Process;
import haxe.Exception;
import sys.FileSystem;
import haxe.io.Path;
import haxe.macro.TypeTools;
#if hxscript_runtime
import haxe.macro.Type.ClassType;
#end
import haxe.macro.Expr.ComplexType;
import haxe.macro.Expr.Var;
import sys.io.File;
import haxe.macro.Context;
import haxe.macro.Expr.Field;

#if macro
class UIBuilder {
	#if hxscript_runtime
	/** 可选的编译期布局路径映射，宏生成的运行时资源路径仍使用注解参数。 */
	public static var resolveLayoutFile:Null<String->String>;

	/** 分别传入作者字段和原生布局字段，供集成层接入页面启动逻辑。 */
	public static var extendFields:Null<(ClassType, String, Array<Field>, Array<Field>)->Array<Field>>;
	#end

	/**
	 * 模块组件
	 */
	public static var moudle(get, never):UIMoudle;

	@:persistent private static var __moudle:UIMoudle;

	private static function get_moudle():UIMoudle {
		if (__moudle == null) {
			var path = UIMoudle.getUIBuilderPath();
			var moudlePath = Path.join([path, "moudle.xml"]);
			if (FileSystem.exists(moudlePath)) {
				__moudle = new UIMoudle(File.getContent(moudlePath), path);
			}
		}
		return __moudle;
	}

	/**
	 * 构造一个XML布局
	 * @param xmlid 
	 * @return Array<Field>
	 */
	public static function build(path:String):Array<Field> {
		// 绑定继承类
		var localClass = Context.getLocalClass().get();
		localClass.meta.add(":keep", [], Context.currentPos());
		var authoredFields:Array<Field> = Context.getBuildFields();
		var fields:Array<Field> = [];
		// 将在该布局中新增ids的字段，以便访问
		fields.push({
			name: "ids",
			kind: FVar(macro :Map<String, Dynamic>, macro new Map()),
			meta: [
				{
					name: ":noCompletion",
					pos: Context.currentPos()
				}
			],
			pos: Context.currentPos()
		});
		// 追加一个__ui_id__属性，记录path
		fields.push({
			name: "__ui_id__",
			kind: FVar(macro :String, macro $v{path}),
			meta: [
				{
					name: ":noCompletion",
					pos: Context.currentPos()
				}
			],
			pos: Context.currentPos(),
		});
		// 新增一个通过ids访问控件的函数
		fields.push({
			name: "setUIAssetsPath",
			kind: FFun({
				args: [
					{
						name: "path",
						type: macro :String
					}
				],
				expr: macro {
					return this.__ui_id__ = path;
				}
			}),
			pos: Context.currentPos(),
		});
		// 新增一个通过ids访问控件的函数
		fields.push({
			name: "getChildById",
			kind: FFun({
				args: [
					{
						name: "id",
						type: macro :String
					}
				],
				expr: macro {
					return this.ids.get(id);
				}
			}),
			pos: Context.currentPos(),
		});
		var layoutFile:String = getPath(
			#if hxscript_runtime
			resolveLayoutFile == null ? path : resolveLayoutFile(path)
			#else
			path
			#end
		);
		var xml:Xml = Xml.parse(File.getContent(layoutFile));
		var layoutFields:Array<Field> = fields.concat(parseXmlFields(xml));
		#if hxscript_runtime
		Context.registerModuleDependency(localClass.module, FileSystem.fullPath(layoutFile));
		if (extendFields != null)
			return extendFields(localClass, path, authoredFields, layoutFields);
		#end
		return authoredFields.concat(layoutFields);
	}

	private static function getPath(path:String):String {
		if (FileSystem.exists(path))
			return path;
		var current = Sys.getCwd();
		for (i in 0...6) {
			var path = Path.join([current, path]);
			if (FileSystem.exists(path)) {
				return path;
			} else {
				current = Path.directory(current);
			}
		}
		if (moudle != null && moudle.uibuildPath != null) {
			return Path.join([moudle.uibuildPath, path]);
		}
		return path;
	}

	/**
	 * 解析XML的节点定义实现
	 * @param xml 
	 * @return Array<Field>
	 */
	private static function parseXmlFields(xml:Xml):Array<Field> {
		var array:Array<Field> = [];
		for (item in xml.elements()) {
			if (item.exists("id")) {
				var timeline:Bool = item.nodeName == "timeline";
				if (timeline || item.nodeName == "animate" || item.nodeName == "animate-group") {
					var typePath = ComplexType.TPath({
						name: timeline ? "TimelineAnimate" : "UIAnimate",
						pack: ["hx", timeline ? "timeline" : "ui"]
					});
					array.push({
						name: item.get("id"),
						access: [APublic],
						kind: FProp("get", "null", typePath),
						pos: Context.currentPos()
					});
					array.push({
						name: "get_" + item.get("id"),
						access: [APrivate],
						kind: FFun({
							args: [],
							ret: typePath,
							expr: macro {
								return cast this.getChildById($v{item.get("id")});
							}
						}),
						meta: [
							{
								name: ":noCompletion",
								pos: Context.currentPos()
							}
						],
						pos: Context.currentPos()
					});
					continue;
				}

				// trace("create field", item);
				var classPkgName = moudle != null ? moudle.getType(item.nodeName) : "hx.display." + item.nodeName;
				var type:haxe.macro.Type = null;
				try {
					type = Context.getType(classPkgName);
				} catch (e:Exception) {
					type = null;
				}
				var typePath:Dynamic = null;
				if (type != null) {
					var pkgs = classPkgName.split(".");
					var className = pkgs.pop();
					typePath = ComplexType.TPath({
						name: className,
						pack: pkgs
					});
				} else {
					typePath = ComplexType.TPath({
						name: "DisplayObject",
						pack: ["hx", "display"]
					});
				}
				array.push({
					name: item.get("id"),
					access: [APublic],
					kind: FProp("get", "null", typePath),
					pos: Context.currentPos()
				});
				array.push({
					name: "get_" + item.get("id"),
					access: [APrivate],
					kind: FFun({
						args: [],
						ret: typePath,
						expr: macro {
							return cast this.getChildById($v{item.get("id")});
						}
					}),
					meta: [
						{
							name: ":noCompletion",
							pos: Context.currentPos()
						}
					],
					pos: Context.currentPos()
				});
			}
			if (item.nodeName == "timeline" || item.nodeName == "Graphics" || item.nodeName == "hx.display.Graphics") continue;
			var fileds = parseXmlFields(item);
			if (fileds.length > 0) {
				array = array.concat(fileds);
			}
		}
		return array;
	}
}
#end
