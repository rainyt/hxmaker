package;

#if macro
import haxe.macro.Context;
import sys.io.Process;
#end

/** 版本只在构建时读取，运行时不访问本地仓库。 */
class BuildInfo {
	#if macro
	private static function revision(dir:String):String {
		try {
			var proc:Process = new Process("git", ["-C", dir, "rev-parse", "--short", "HEAD"]);
			var value:String = StringTools.trim(proc.stdout.readAll().toString());
			var status:Int = proc.exitCode();
			proc.close();
			return status == 0 ? value : "未知";
		} catch (_:Dynamic) {
			return "未知";
		}
	}
	#end

	public static macro function metadata():haxe.macro.Expr {
		return Context.makeExpr({
			core:revision("../../../"), backend:revision("../../../../hxmaker-openfl"),
			haxe:Context.definedValue("haxe_ver"), openfl:Context.definedValue("openfl"), lime:Context.definedValue("lime"),
			debug:Context.defined("debug"), label:Context.definedValue("hxmaker_baseline_label")
		}, Context.currentPos());
	}
}
