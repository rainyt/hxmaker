package;

class Cases {
	public static var kinds:Array<String> = ["actors","boxes","spheres","culling","particles","mixed","cycle","empty"];
	public static var names:Array<String> = ["GLB 骨骼角色","静态立方体","PBR 材质球","大场景裁剪","动态粒子","2D 与 3D 混合","角色资源循环","空场景"];
	public static var units:Array<String> = ["角色数量","方块数量","球体数量","方块数量","粒子数量","角色数量","每轮角色数","场景数量"];
	public static var levels:Array<Array<Int>> = [
		[1,3,10,30,50,100,200,500],[100,500,1000,5000,10000,20000,50000],[10,50,100,250,500,1000],
		[1000,5000,10000,20000,50000],[100,500,1000,5000,10000,20000],[1,3,10,30,50,100],[1,3,10,30],[1]
	];
	public static var defaults:Array<Int> = [10,500,50,10000,1000,10,3,1];

	public static inline function label(c:CaseConfig):String {
		return names[kinds.indexOf(c.kind)] + (c.kind == "empty" ? "" : " × " + c.count);
	}

	public static inline function actor(kind:String):Bool {
		return kind == "actors" || kind == "mixed" || kind == "cycle";
	}

	public static function preset(kind:String, count:Int = 0):CaseConfig {
		var lit:Bool = kind == "actors" || kind == "mixed" || kind == "spheres";
		return {kind:kind, count:count == 0 ? defaults[kinds.indexOf(kind)] : count, batch:"multi", skin:"gpu",
			shadow:actor(kind) && lit ? 512 : 0, animation:kind != "empty" && kind != "boxes" && kind != "spheres",
			lighting:lit, bloom:false, gpuTimer:true};
	}

	/** 保留固定规模和顺序，跨版本对照时不受当前自定义面板参数影响。 */
	public static function suite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [preset("empty"), preset("boxes", 1000), preset("culling"), preset("spheres", 100)];
		for (batch in ["off","material","multi"]) {
			var c:CaseConfig = preset("actors");
			c.batch = batch;
			c.shadow = 0;
			c.lighting = false;
			result.push(c);
		}
		var cpu:CaseConfig = preset("actors");
		cpu.skin = "cpu";
		cpu.lighting = false;
		cpu.shadow = 0;
		result.push(cpu);
		result.push(preset("actors"));
		result.push(preset("particles", 5000));
		result.push(preset("mixed"));
		for (c in result) c.gpuTimer = gpuTimer;
		return result;
	}
}
