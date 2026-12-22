package;

class Cases {
	public static var kinds:Array<String> = ["actors","boxes","spheres","culling","particles","mixed","cycle","empty","crops","zones","sky"];
	public static var names:Array<String> = ["GLB 骨骼角色","静态立方体","PBR 材质球","大场景裁剪","动态粒子","2D 与 3D 混合","角色资源循环","空场景","农田作物","跨区资源往返","天空盒与环境"];
	public static var units:Array<String> = ["角色数量","方块数量","球体数量","方块数量","粒子数量","角色数量","每轮角色数","场景数量","作物数量","每区实例数","材质球数量"];
	public static var levels:Array<Array<Int>> = [
		[1,3,10,30,50,100,200,500],[100,500,1000,5000,10000,20000,50000],[10,50,100,250,500,1000],
		[1000,5000,10000,20000,50000],[100,500,1000,5000,10000,20000],[1,3,10,30,50,100],[1,3,10,30],[1],[100,500,1000,5000,10000,20000],[128,512,2048,8192],[0,1,3]
	];
	public static var defaults:Array<Int> = [10,500,50,10000,1000,10,3,1,1000,512,3];

	public static inline function label(c:CaseConfig):String {
		return names[kinds.indexOf(c.kind)] + (c.kind == "empty" || c.kind == "sky" ? "" : " × " + c.count);
	}

	public static inline function actor(kind:String):Bool {
		return kind == "actors" || kind == "mixed" || kind == "cycle";
	}

	public static inline function repeated(kind:String):Bool {
		return kind == "boxes" || kind == "culling" || kind == "spheres" || kind == "crops";
	}

	public static function preset(kind:String, count:Int = 0):CaseConfig {
		var lit:Bool = kind == "sky" || kind == "actors" || kind == "mixed" || kind == "spheres" || kind == "crops";
		return {kind:kind, spatial:false, lod:false, pose:"full", perspective:kind == "sky",
			sky:kind == "sky" ? "cube" : lit ? "gradient" : "off", yaw:0, regionMode:"camera", budget:kind == "zones" ? 2 : -1, hold:600, draw:(kind == "crops" || kind == "zones") ? "instance" : "plain", chunk:kind == "crops" ? 16 : 0,
			indexed:true, count:count == 0 ? defaults[kinds.indexOf(kind)] : count, batch:"multi", skin:"gpu",
			shadow:actor(kind) && lit ? 512 : 0, animation:kind != "sky" && kind != "zones" && kind != "crops" && kind != "empty" && kind != "boxes" && kind != "spheres",
			lighting:lit, bloom:false, gpuTimer:true};
	}

	/** 每组固定相机与负载。同步播放单列基线，避免将相位变化的开销计入姿态复用。 */
	public static function spatialSuite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [];
		for (kind in ["culling","spheres"]) for (enabled in [false,true]) {
			var c:CaseConfig = preset(kind, kind == "culling" ? 10000 : 250);
			c.spatial = enabled && kind == "culling";
			c.lod = enabled && kind == "spheres";
			c.perspective = kind == "spheres";
			result.push(c);
		}
		for (mode in ["full","lod","sync","shared"]) {
			var c:CaseConfig = preset("actors", 30);
			c.pose = mode;
			result.push(c);
		}
		for (sky in ["off","gradient","cube"]) {
			var c:CaseConfig = preset("sky");
			c.sky = sky;
			result.push(c);
		}
		for (c in result) c.gpuTimer = gpuTimer;
		return result;
	}

	/** 相同相机轨迹，对照三个区块管理方式和三档缓存预算。 */
	public static function regionSuite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [];
		for (mode in ["camera", "hide", "detach"]) for (budget in [-1, 2, 4]) {
			var c:CaseConfig = preset("zones");
			c.regionMode = mode;
			c.budget = budget;
			c.gpuTimer = gpuTimer;
			result.push(c);
		}
		return result;
	}

	/** 相同场景对照索引开关、实例化和静态合批，避免混入灯光和动画差异。 */
	public static function geometrySuite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [];
		for (kind in ["actors","boxes","crops","culling"]) {
			var modes:Array<String> = kind == "actors" ? ["plain"] : ["plain","instance","static"];
			for (mode in modes) for (indexed in [false, true]) {
				var c:CaseConfig = preset(kind, kind == "actors" ? 10 : kind == "culling" ? 10000 : 1000);
				c.draw = mode;
				c.indexed = indexed;
				c.animation = false;
				c.chunk = mode == "plain" || kind == "boxes" ? 0 : 16;
				c.gpuTimer = gpuTimer;
				result.push(c);
			}
		}
		return result;
	}

	/** 保留固定规模和顺序，跨版本对照时不受当前自定义面板参数影响。 */
	public static function suite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [preset("empty"), preset("boxes", 1000), preset("culling"), preset("spheres", 100)];
		for (batch in ["off","material","multi"]) {
			var c:CaseConfig = preset("actors");
			c.batch = batch;
			c.shadow = 0;
			c.lighting = false;
			c.sky = "off";
			result.push(c);
		}
		var cpu:CaseConfig = preset("actors");
		cpu.skin = "cpu";
		cpu.lighting = false;
		cpu.sky = "off";
		cpu.shadow = 0;
		result.push(cpu);
		result.push(preset("actors"));
		result.push(preset("particles", 5000));
		result.push(preset("mixed"));
		for (c in result) c.gpuTimer = gpuTimer;
		return result;
	}
}
