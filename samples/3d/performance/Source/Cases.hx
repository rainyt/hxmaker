package;

class Cases {
	public static var kinds:Array<String> = ["actors","boxes","spheres","culling","particles","mixed","cycle","empty","crops","zones","sky","clouds","ibl","toon","views","effects"];
	public static var names:Array<String> = ["GLB 骨骼角色","静态立方体","PBR 材质球","大场景裁剪","动态粒子","2D 与 3D 混合","角色资源循环","空场景","农田作物","跨区资源往返","天空盒与环境","体积云与云影","法线贴图与 IBL","Toon 与扩展材质","多相机与后处理","湖心灯塔 · 风场与水面"];
	public static var units:Array<String> = ["角色数量","方块数量","球体数量","方块数量","粒子数量","角色数量","每轮角色数","场景数量","作物数量","每区实例数","材质球数量","参照物体","展示内容","展示内容","展示内容","展示内容"];
	public static var levels:Array<Array<Int>> = [
		[1,3,10,30,50,100,200,500],[100,500,1000,5000,10000,20000,50000],[10,50,100,250,500,1000],
		[1000,5000,10000,20000,50000],[100,500,1000,5000,10000,20000],[1,3,10,30,50,100],[1,3,10,30],[1],[100,500,1000,5000,10000,20000],[128,512,2048,8192],[0,1,3],[1,3,5],[6,3],[1],[1],[1]
	];
	public static var defaults:Array<Int> = [10,500,50,10000,1000,10,3,1,1000,512,3,3,6,1,1,1];

	/** 兼容旧基线中缺失 quality 字段的记录。 */
	public static inline function quality(c:CaseConfig):String {
		if (c == null) return "default";
		var value:String = c.quality;
		return value == "auto" || value == "low" || value == "medium" || value == "high" ? value : "default";
	}

	/** 兼容旧基线中缺失 lights 字段的记录，默认仍请求一盏局部光。 */
	public static inline function lights(c:CaseConfig):Int {
		if (c == null) return 1;
		var value:Dynamic = c.lights;
		return value == 0 ? 0 : value == 2 ? 2 : 1;
	}


	public static inline function sky(c:CaseConfig):String {
		if (c == null) return "gradient";
		var value:String = c.sky;
		return value == "off" || value == "gradient" || value == "cube" || value == "procedural" || value == "blend"
			|| value == "night" || value == "sunset" || value == "day" ? value : "gradient";
	}

	public static inline function mix(c:CaseConfig):Int {
		if (c == null) return 0;
		var value:Dynamic = Reflect.field(c, "mix");
		if (value == null) return 0;
		var number:Float = Std.parseFloat(Std.string(value));
		if (!Math.isFinite(number)) return 0;
		var result:Int = Std.int(number);
		return result < 0 ? 0 : result > 100 ? 100 : result;
	}

	public static inline function clouds(c:CaseConfig):String {
		if (c == null) return "off";
		var value:String = c.clouds;
		return value == "low" || value == "high" ? value : "off";
	}

	public static inline function sunPreset(c:CaseConfig):String {
		if (c == null) return "off";
		var value:String = c.sunPreset;
		return value == "follow" || value == "noon" || value == "dusk" ? value : "off";
	}

	public static inline function moonPreset(c:CaseConfig):String {
		if (c == null) return "off";
		var value:String = c.moonPreset;
		return value == "night" || value == "follow" ? value : "off";
	}

	public static inline function stars(c:CaseConfig):Bool {
		if (c == null) return false;
		var value:Dynamic = Reflect.field(c, "stars");
		return value == true;
	}

	public static inline function atmosphere(c:CaseConfig):Bool {
		if (c == null) return false;
		var value:Dynamic = Reflect.field(c, "atmosphere");
		return value == true;
	}

	public static inline function starDensity(c:CaseConfig):Int {
		if (c == null) return 55;
		var value:Dynamic = Reflect.field(c, "starDensity");
		if (value == null) return 55;
		var number:Float = Std.parseFloat(Std.string(value));
		if (!Math.isFinite(number)) return 55;
		var result:Int = Std.int(number);
		return result < 0 ? 0 : result > 100 ? 100 : result;
	}

	public static inline function sunHeight(c:CaseConfig):Int {
		if (c == null) return SampleSky.NO_SUN_HEIGHT;
		var value:Dynamic = Reflect.field(c, "sunHeight");
		if (value == null) return SampleSky.NO_SUN_HEIGHT;
		var number:Float = Std.parseFloat(Std.string(value));
		if (!Math.isFinite(number)) return SampleSky.NO_SUN_HEIGHT;
		var result:Int = Std.int(number);
		if (result == SampleSky.NO_SUN_HEIGHT) return result;
		return result < -90 ? -90 : result > 90 ? 90 : result;
	}

	public static inline function volume(c:CaseConfig):String {
		if (c == null) return "off";
		var value:Dynamic = Reflect.field(c, "volume");
		return value == "low" || value == "high" ? value : "off";
	}

	public static inline function cloudShadow(c:CaseConfig):Bool {
		if (c == null) return false;
		var value:Dynamic = Reflect.field(c, "cloudShadow");
		return value == true;
	}

	public static inline function volumeCoverage(c:CaseConfig):Int {
		if (c == null) return 55;
		var value:Dynamic = Reflect.field(c, "volumeCoverage");
		if (value == null) return 55;
		var number:Float = Std.parseFloat(Std.string(value));
		if (!Math.isFinite(number)) return 55;
		var result:Int = Std.int(number);
		return result < 0 ? 0 : result > 100 ? 100 : result;
	}

	public static inline function skyP3(c:CaseConfig):Bool {
		return c != null && (volume(c) != "off" || cloudShadow(c) || volumeCoverage(c) != 55);
	}

	public static inline function skyExtended(c:CaseConfig):Bool {
		if (c == null) return false;
		var mode:String = sky(c);
		return SampleSky.isExtendedMode(mode)
			|| clouds(c) != "off" || sunPreset(c) != "off" || moonPreset(c) != "off";
	}

	public static inline function skyP2(c:CaseConfig):Bool {
		if (c == null) return false;
		var mode:String = sky(c);
		return mode == "night" || mode == "sunset" || mode == "day"
			|| stars(c) || atmosphere(c) || starDensity(c) != 55 || sunHeight(c) != SampleSky.NO_SUN_HEIGHT;
	}


	/** 6.2 开关兼容旧基线：缺失时按关闭，默认强度 100，粗糙度偏移 0。 */
	public static inline function normal(c:CaseConfig):Bool {
		return c != null && Reflect.field(c, "normal") == true;
	}

	public static inline function ibl(c:CaseConfig):Bool {
		return c != null && Reflect.field(c, "ibl") == true;
	}

	public static inline function probe(c:CaseConfig):Bool {
		return c != null && Reflect.field(c, "probe") == true;
	}

	private static function percent(c:CaseConfig, field:String):Int {
		if (c == null) return 100;
		var value:Dynamic = Reflect.field(c, field);
		if (value == null) return 100;
		var number:Float = Std.parseFloat(Std.string(value));
		if (!Math.isFinite(number)) return 100;
		var result:Int = Std.int(number);
		return result < 0 ? 0 : result > 200 ? 200 : result;
	}

	public static inline function normalScale(c:CaseConfig):Int return percent(c, "normalScale");
	public static inline function iblDiffuse(c:CaseConfig):Int return percent(c, "iblDiffuse");
	public static inline function iblSpecular(c:CaseConfig):Int return percent(c, "iblSpecular");

	public static function roughnessOffset(c:CaseConfig):Int {
		if (c == null) return 0;
		var value:Dynamic = Reflect.field(c, "roughnessOffset");
		if (value == null) return 0;
		var number:Float = Std.parseFloat(Std.string(value));
		if (!Math.isFinite(number)) return 0;
		var result:Int = Std.int(number);
		return result < -50 ? -50 : result > 50 ? 50 : result;
	}


	public static inline function toon(c:CaseConfig):Bool return c != null && Reflect.field(c, "toon") == true;
	public static inline function rim(c:CaseConfig):Bool return c != null && Reflect.field(c, "rim") == true;
	public static inline function outline(c:CaseConfig):Bool return c != null && Reflect.field(c, "outline") == true;
	public static inline function lightmap(c:CaseConfig):Bool return c != null && Reflect.field(c, "lightmap") == true;
	public static inline function vertexColor(c:CaseConfig):Bool return c != null && Reflect.field(c, "vertexColor") == true;
	public static inline function custom(c:CaseConfig):Bool return c != null && Reflect.field(c, "custom") == true;

	private static function intField(c:CaseConfig, field:String, fallback:Int, min:Int, max:Int):Int {
		if (c == null) return fallback;
		var value:Dynamic = Reflect.field(c, field);
		if (value == null) return fallback;
		var number:Float = Std.parseFloat(Std.string(value));
		if (!Math.isFinite(number)) return fallback;
		var result:Int = Std.int(number);
		return result < min ? min : result > max ? max : result;
	}

	public static inline function toonBands(c:CaseConfig):Int return intField(c, "toonBands", 2, 2, 4);
	public static inline function toonThreshold(c:CaseConfig):Int return intField(c, "toonThreshold", 35, 0, 100);
	public static inline function toonSoftness(c:CaseConfig):Int return intField(c, "toonSoftness", 8, 0, 100);
	public static inline function rimStrength(c:CaseConfig):Int return intField(c, "rimStrength", 80, 0, 200);
	public static inline function outlineWidth(c:CaseConfig):Int return intField(c, "outlineWidth", 20, 0, 80);
	public static inline function lightmapStrength(c:CaseConfig):Int return intField(c, "lightmapStrength", 100, 0, 200);
	public static inline function customShift(c:CaseConfig):Int return intField(c, "customShift", 12, 0, 100);

	public static inline function iblSuiteCase(c:CaseConfig):Bool {
		return c != null && c.kind == "ibl";
	}

	public static inline function toonSuiteCase(c:CaseConfig):Bool {
		return c != null && c.kind == "toon";
	}

	public static function label(c:CaseConfig):String {
		if (c.kind == "effects" && c.effects != null) return c.effects.label();
		if (c.kind == "ibl") return c.count == 3 ? "镜像与蒙皮" : "摄影棚材质球";
		if (c.kind == "views" && c.views != null) {
			var v:SampleViews = c.views;
			var label:String = switch (v.mode) {
				case "texture": "展台屏幕";
				case "inset": "俯视窗口";
				case "both": "双副相机";
				default: "主相机";
			};
			if (v.mode != "off") label += v.interval == 0 ? " · 手动" : " · 每 " + v.interval + " 帧";
			if (v.scale != 100) label += " · " + v.scale + "%";
			if (v.fxaa) label += " · FXAA";
			if (v.exposure != 100 || v.contrast != 100 || v.saturation != 100) label += " · 调色";
			if (v.blur > 0) label += " · 景深";
			return label;
		}
		if (c.kind == "toon") return "Toon 与扩展材质";
		var q:String = quality(c);
		var n:Int = lights(c);
		return names[kinds.indexOf(c.kind)] + (c.kind == "empty" || c.kind == "sky" ? "" : " × " + c.count)
			+ (q == "default" ? "" : " · 画质 " + q) + (n == 1 ? "" : " · 局部光 " + n);
	}

	public static inline function actor(kind:String):Bool {
		return kind == "actors" || kind == "mixed" || kind == "cycle";
	}

	public static inline function repeated(kind:String):Bool {
		return kind == "boxes" || kind == "culling" || kind == "spheres" || kind == "crops";
	}

	public static function preset(kind:String, count:Int = 0):CaseConfig {
		var cloudScene:Bool = kind == "clouds";
		var iblScene:Bool = kind == "ibl";
		var toonScene:Bool = kind == "toon";
		var views:SampleViews = null;
		if (kind == "views") {
			views = new SampleViews();
			views.mode = "both";
		}
		var effects:LakeSettings = kind == "effects" ? new LakeSettings() : null;
		var lit:Bool = effects != null || views != null || iblScene || toonScene || kind == "sky" || cloudScene || kind == "actors" || kind == "mixed" || kind == "spheres" || kind == "crops";
		var animation:Bool = !iblScene && (kind != "sky" && !cloudScene && kind != "zones" && kind != "crops" && kind != "empty" && kind != "boxes" && kind != "spheres");
		return {kind:kind, views:views, effects:effects, spatial:false, lod:false, pose:"full", perspective:effects != null || views != null || iblScene || toonScene || kind == "sky" || cloudScene,
			sky:iblScene ? "cube" : toonScene ? "gradient" : kind == "sky" ? "cube" : cloudScene ? "day" : lit ? "gradient" : "off", yaw:0, regionMode:"camera", budget:kind == "zones" ? 2 : -1, hold:600, draw:(kind == "crops" || kind == "zones") ? "instance" : "plain", chunk:kind == "crops" ? 16 : 0,
			indexed:true, count:count == 0 ? defaults[kinds.indexOf(kind)] : count, batch:"multi", skin:"gpu",
			shadow:effects != null ? 1024 : toonScene || views != null ? 512 : iblScene ? 1024 : actor(kind) && lit ? 512 : 0, animation:animation,
			lighting:lit, bloom:false, gpuTimer:true, quality:"default", lights:(iblScene || toonScene || views != null || effects != null) ? 0 : 1,
			mix:0, clouds:"off", sunPreset:cloudScene ? "noon" : "off", moonPreset:"off",
			stars:false, atmosphere:cloudScene, starDensity:55, sunHeight:cloudScene ? 25 : SampleSky.NO_SUN_HEIGHT,
			volume:cloudScene ? "high" : "off", cloudShadow:cloudScene, volumeCoverage:55,
			normal:iblScene, ibl:iblScene, probe:iblScene, normalScale:100, iblDiffuse:100, iblSpecular:100, roughnessOffset:0,
			toon:toonScene, rim:toonScene, outline:toonScene, lightmap:toonScene, vertexColor:toonScene, custom:toonScene,
			toonBands:toonScene ? 3 : 2, toonThreshold:35, toonSoftness:toonScene ? 3 : 8, rimStrength:80, outlineWidth:20, lightmapStrength:100, customShift:12};
	}

	/** 6.2 固定对照：同场景/相机/主光/背景，依次加入法线、漫射 IBL、预滤镜面反射与局部探针。 */
	public static function iblSuite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [];
		var base:CaseConfig = preset("ibl");
		base.normal = false;
		base.ibl = false;
		base.probe = false;
		result.push(base);
		var normalOnly:CaseConfig = preset("ibl");
		normalOnly.ibl = false;
		normalOnly.probe = false;
		result.push(normalOnly);
		var diffuse:CaseConfig = preset("ibl");
		diffuse.ibl = true;
		diffuse.probe = false;
		diffuse.iblDiffuse = 100;
		diffuse.iblSpecular = 0;
		result.push(diffuse);
		var specular:CaseConfig = preset("ibl");
		specular.ibl = true;
		specular.probe = false;
		specular.iblDiffuse = 0;
		specular.iblSpecular = 100;
		result.push(specular);
		var global:CaseConfig = preset("ibl");
		global.probe = false;
		result.push(global);
		var full:CaseConfig = preset("ibl");
		full.normal = true;
		full.ibl = true;
		full.probe = true;
		result.push(full);
		for (c in result) c.gpuTimer = gpuTimer;
		return result;
	}

	/** 保持布景和镜头不变，逐项加入植被、风、水面、贴花、波浪、冲击和镜面捕获。 */
	public static function effectSuite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [];
		for (i in 0...9) {
			var c:CaseConfig = preset("effects");
			c.gpuTimer = gpuTimer;
			var s:LakeSettings = c.effects;
			s.billboard = i >= 1;
			s.wind = i >= 2 ? 32 : 0;
			s.water = i >= 3;
			s.decal = i >= 4;
			s.waves = i >= 5 ? 60 : 0;
			s.ripple = i >= 6;
			s.reflection = i >= 7;
			s.interval = i == 8 ? 4 : 1;
			result.push(c);
		}
		return result;
	}

	/** 固定角色姿态、主光和视角。分别衡量单项、双视图降频与组合效果。 */
	public static function viewSuite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [];
		for (step in 0...10) {
			var c:CaseConfig = preset("views");
			c.animation = false;
			c.gpuTimer = gpuTimer;
			var v:SampleViews = c.views;
			v.mode = switch (step) {
				case 1: "texture";
				case 2: "inset";
				case 3, 4, 9: "both";
				default: "off";
			};
			if (step == 4) v.interval = 4;
			if (step == 5) v.scale = 75;
			if (step == 6 || step == 9) v.fxaa = true;
			if (step == 7 || step == 9) {
				v.exposure = 108;
				v.contrast = 112;
				v.saturation = 75;
			}
			if (step == 8 || step == 9) v.blur = 5;
			result.push(c);
		}
		return result;
	}

	/** 6.3 固定对照：同相机/光照/背景/前景，从 PBR 基准逐项累加 toon、rim、outline、lightmap、vertexColor、custom。 */
	public static function toonSuite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [];
		for (step in 0...7) {
			var c:CaseConfig = preset("toon");
			c.toon = step >= 1;
			c.rim = step >= 2;
			c.outline = step >= 3;
			c.lightmap = step >= 4;
			c.vertexColor = step >= 5;
			c.custom = step >= 6;
			c.gpuTimer = gpuTimer;
			result.push(c);
		}
		return result;
	}

	/** P3 固定对照：同相机/光照/地面/前景，无云、原解析云、低/高档体积云及云影开关共 6 项。 */
	public static function volumeSuite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [];
		var clear:CaseConfig = preset("clouds");
		clear.volume = "off";
		clear.cloudShadow = false;
		clear.clouds = "off";
		result.push(clear);
		var analytic:CaseConfig = preset("clouds");
		analytic.volume = "off";
		analytic.cloudShadow = false;
		analytic.clouds = "high";
		result.push(analytic);
		for (quality in ["low", "high"]) {
			for (shadow in [false, true]) {
				var c:CaseConfig = preset("clouds");
				c.volume = quality;
				c.cloudShadow = shadow;
				c.clouds = "off";
				result.push(c);
			}
		}
		for (c in result) c.gpuTimer = gpuTimer;
		return result;
	}


	/** 相同视角与前景的天空对照：原渐变、单/双天空、程序化日月、低/高云。 */
	public static function skySuite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [];
		var gradientCase:CaseConfig = preset("sky");
		gradientCase.sky = "gradient";
		result.push(gradientCase);
		result.push(preset("sky"));
		var blend:CaseConfig = preset("sky");
		blend.sky = "blend";
		blend.mix = 50;
		blend.sunPreset = "off";
		blend.moonPreset = "off";
		result.push(blend);
		var celestial:CaseConfig = preset("sky");
		celestial.sky = "procedural";
		celestial.sunPreset = "dusk";
		celestial.moonPreset = "night";
		result.push(celestial);
		for (cloudLevel in ["low", "high"]) {
			var c:CaseConfig = preset("sky");
			c.sky = "procedural";
			c.sunPreset = "dusk";
			c.moonPreset = "night";
			c.clouds = cloudLevel;
			result.push(c);
		}
		for (c in result) c.gpuTimer = gpuTimer;
		return result;
	}

	/** P2 固定对照：相同视角与前景，分别比较夜景星空关/开、日落大气关/开、白天大气关/开。 */
	public static function atmosphereSuite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [];
		for (enabled in [false, true]) {
			var night:CaseConfig = preset("sky");
			night.sky = "night";
			night.sunPreset = "off";
			night.moonPreset = "night";
			night.stars = enabled;
			night.atmosphere = true;
			night.starDensity = 70;
			night.sunHeight = -20;
			night.clouds = "off";
			result.push(night);
		}
		for (enabled in [false, true]) {
			var sunset:CaseConfig = preset("sky");
			sunset.sky = "sunset";
			sunset.sunPreset = "dusk";
			sunset.moonPreset = "off";
			sunset.stars = false;
			sunset.atmosphere = enabled;
			sunset.starDensity = 55;
			sunset.sunHeight = 10;
			sunset.clouds = "off";
			result.push(sunset);
		}
		for (enabled in [false, true]) {
			var day:CaseConfig = preset("sky");
			day.sky = "day";
			day.sunPreset = "noon";
			day.moonPreset = "off";
			day.stars = false;
			day.atmosphere = enabled;
			day.starDensity = 55;
			day.sunHeight = 25;
			day.clouds = "off";
			result.push(day);
		}
		for (c in result) c.gpuTimer = gpuTimer;
		return result;
	}

	/** 相同相机、光照、阴影和泛光请求，仅改变画质档位；中档会把 1024 阴影限制到 512。 */
	public static function qualitySuite(gpuTimer:Bool):Array<CaseConfig> {
		var result:Array<CaseConfig> = [];
		for (quality in ["default","high","medium","low","auto"]) {
			var c:CaseConfig = preset("actors", 30);
			c.shadow = 1024;
			c.lighting = true;
			c.bloom = true;
			c.lights = 2;
			c.quality = quality;
			c.gpuTimer = gpuTimer;
			result.push(c);
		}
		return result;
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
