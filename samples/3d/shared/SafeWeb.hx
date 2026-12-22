package;

/** 示例在移动端或小游戏环境读取地址参数前先确认 DOM 可用，缺失时返回 null。 */
class SafeWeb {
	#if (js && html5)
	public static function hasDom():Bool {
		try {
			if (!js.Syntax.code("typeof window !== 'undefined' && typeof document !== 'undefined'")) return false;
			var doc:Dynamic = js.Browser.document;
			return doc != null && Reflect.isFunction(Reflect.field(doc, "querySelector"));
		} catch (_:Dynamic) {
			return false;
		}
	}

	public static function query(name:String):Null<String> {
		if (!hasDom()) return null;
		try {
			var location:Dynamic = Reflect.field(js.Browser.window, "location");
			if (location == null) return null;
			var search:String = Reflect.field(location, "search");
			if (search == null || search.length < 2) return null;
			var parts:Array<String> = search.substr(1).split("&");
			for (part in parts) {
				var index:Int = part.indexOf("=");
				var key:String = index < 0 ? part : part.substring(0, index);
				if (key == name) return index < 0 ? "" : StringTools.urlDecode(part.substring(index + 1));
			}
			return null;
		} catch (_:Dynamic) {
			return null;
		}
	}
	#else
	public static inline function hasDom():Bool return false;
	public static inline function query(name:String):Null<String> return null;
	#end
}
