package;

import haxe.Json;
import hx.assets.Assets;
import hx.assets.AssetObject;
import hx.core.Hxmaker;
import hx.core.Render;
import hx.display.Stage;
import hx.events.FutureErrorEvent;
import hx.render3d.DeviceCapabilities3D;
import hx.render3d.RenderProfile3D;
import hx.render3d.RenderStats3D;
import js.Browser;

/** 只在用户明确启动后采样。切换负载、建模、预热和保存报告都排除在采样窗口之外。 */
class GameStage extends Stage {
	private static inline var WARMUP:Float = 2000;
	private var _assets:Assets = new Assets();
	private var _world:BenchmarkWorld;
	private var _panel:Panel;
	private var _history:Baselines;
	private var _config:CaseConfig;
	private var _mixExplicit:Bool = false;
	private var _sunExplicit:Bool = false;
	private var _moonExplicit:Bool = false;
	private var _starsExplicit:Bool = false;
	private var _atmosphereExplicit:Bool = false;
	private var _sunHeightExplicit:Bool = false;
	private var _plan:Array<CaseConfig> = [];
	private var _recorder:Recorder;
	private var _index:Int = 0;
	private var _seconds:Int = 15;
	private var _phase:String = "idle";
	private var _elapsed:Float = 0;
	private var _skip:Bool = true;
	private var _width:Int;
	private var _height:Int;
	private var _rendererName:String;
	private var _timer:Int;
	private var _api:String;
	private var _lastFrameAt:Float;
	private var _lastWarning:String;
	private var _disposed:Bool = false;
	private var _canvas:js.html.CanvasElement;
	private var _gl:Dynamic;
	private var _lossExtension:Dynamic;
	private var _lost:Bool = false;

	override public function onStageInit():Void {
		super.onStageInit();
		_panel = new Panel();
		_history = new Baselines();
		_api = "WebGL";
		_canvas = cast Panel.el("stage").querySelector("canvas");
		var canvas:js.html.CanvasElement = _canvas;
		if (canvas != null) {
			var gl:Dynamic = canvas.getContext("webgl2");
			if (gl != null) _api = "WebGL 2";
			else {
				gl = canvas.getContext("webgl");
				_api = gl == null ? "无 WebGL" : "WebGL 1";
			}
			if (gl != null) _rendererName = Std.string(gl.getParameter(gl.RENDERER));
			_gl = gl;
			canvas.addEventListener("webglcontextlost", lostContext);
			canvas.addEventListener("webglcontextrestored", restoredContext);
		}
		Panel.text("api", _api);
		Panel.el("resetView").onclick = function(_) {
			if (_phase == "idle" && !_lost && _world != null) _world.orbit.reset();
		};
		Panel.el("rebind").onclick = function(_) {
			if (_phase != "idle" || _world == null || _lost) return;
			_world.rebind();
			resetWindow();
			Panel.text("status", "已解绑并重新挂接，检查三维画面与二维遮罩。");
		};
		Panel.el("restore").onclick = function(_) {
			if (_phase != "idle" || _gl == null || _lost) return;
			_lossExtension = _gl.getExtension("WEBGL_lose_context");
			if (_lossExtension == null) {
				Panel.text("status", "浏览器不支持模拟上下文丢失。");
				return;
			}
			_lossExtension.loseContext();
		};
		Panel.el("station").onchange = function(_) {
			if (_world == null || _world.route == null || _phase != "idle") return;
			_world.route.progress = Std.parseInt(Panel.select("station").value) / 10;
		};
		Panel.select("kind").onchange = function(_) choose(Cases.preset(Panel.select("kind").value));
		Panel.select("yaw").onchange = function(_) {
			if (_phase != "idle" || _world == null || _config == null) return;
			var sky:String = Panel.select("sky").value;
			if (!SampleSky.isRotatable(sky)) return;
			_config.yaw = Std.parseInt(Panel.select("yaw").value);
			if (_world.config != null && _world.scene.environment != null && _world.updateSky(_config)) {
				idleHint();
				return;
			}
			if (_world.scene.environment != null) _world.scene.environment.skyRotationY = _config.yaw;
			_world.scene.requestRender();
			resetWindow();
			idleHint();
		};
		Panel.select("sky").onchange = function(_) {
			var sky:String = Panel.select("sky").value;
			var previousSky:String = _world != null && _world.config != null ? Cases.sky(_world.config) : "";
			if (previousSky != "" && previousSky != sky) {
				// 未显式覆盖的日月、星空、大气与太阳高度随天空预设切换，显式设置保持不变。
				if (!_sunExplicit) Panel.select("sunPreset").value = SampleSky.modeSunPreset(sky);
				if (!_moonExplicit) Panel.select("moonPreset").value = SampleSky.modeMoonPreset(sky);
				if (!_starsExplicit) Panel.input("stars").checked = SampleSky.modeStars(sky);
				if (!_atmosphereExplicit) Panel.input("atmosphere").checked = SampleSky.modeAtmosphere(sky);
				if (!_sunHeightExplicit) setSunHeightControl(SampleSky.modeSunHeight(sky));
			}
			if (sky == "blend" && previousSky != "blend" && !_mixExplicit && mixValue() == 0) {
				Panel.input("mix").value = "50";
				Panel.text("mixValue", "50%");
			}
			change();
		};
		Panel.el("mix").oninput = function(_) onMixInput();
		Panel.el("starDensity").oninput = function(_) onStarDensityInput();
		Panel.select("volume").onchange = function(_) change();
		Panel.input("cloudShadow").onchange = function(_) change();
		Panel.el("volumeCoverage").oninput = function(_) onVolumeCoverageInput();
		Panel.input("normal").onchange = Panel.input("ibl").onchange = Panel.input("probe").onchange = function(_) onIblInput();
		for (id in ["normalScale","iblDiffuse","iblSpecular","roughnessOffset"])
			Panel.el(id).oninput = function(_) onIblInput();
		for (id in ["toon","rim","outline","lightmap","vertexColor","custom"])
			Panel.input(id).onchange = function(_) onToonInput();
		LakeSettings.bind(function():Void {
			if (_phase != "idle" || _config == null || _config.effects == null) return;
			_config = Reflect.copy(_config);
			_config.effects = LakeSettings.read();
			_world.updateEffects(_config);
			resetWindow();
			idleHint();
		});
		ViewControls.bind(function():Void {
			if (_phase != "idle" || _config == null || _config.views == null) return;
			_config = Reflect.copy(_config);
			_config.views = ViewControls.read();
			_world.updateViews(_config);
			resetWindow();
			idleHint();
		}, function():Void {
			if (_phase != "idle" || _world == null) return;
			for (view in _world.scene.views) if (view.enabled) view.requestRender();
		});
		Panel.select("toonBands").onchange = function(_) onToonInput();
		for (id in ["toonThreshold","toonSoftness","rimStrength","outlineWidth","lightmapStrength","customShift"])
			Panel.el(id).oninput = function(_) onToonInput();
		Panel.select("sunPreset").onchange = function(_) {
			_sunExplicit = true;
			if (!_sunHeightExplicit) setSunHeightControl(SampleSky.NO_SUN_HEIGHT);
			change();
		};
		Panel.select("moonPreset").onchange = function(_) { _moonExplicit = true; change(); };
		Panel.input("stars").onchange = function(_) { _starsExplicit = true; change(); };
		Panel.input("atmosphere").onchange = function(_) { _atmosphereExplicit = true; change(); };
		Panel.input("sunHeight").onchange = function(_) { _sunHeightExplicit = true; change(); };
		for (id in ["projection","spatial","lod","pose","regionMode","budget","hold","drawMode","indexed","chunk","batch","skin","animation","lighting","shadow","bloom","gpuTimer","quality","lights","clouds"])
			Panel.el(id).onchange = function(_) change();
		Panel.el("scope").onchange = Panel.el("duration").onchange = function(_) idleHint();
		Panel.el("reset").onclick = function(_) {
			Panel.select("scope").value = "one";
			Panel.select("duration").value = "15";
			_mixExplicit = _sunExplicit = _moonExplicit = _starsExplicit = _atmosphereExplicit = _sunHeightExplicit = false;
			choose(Cases.preset("actors"));
		};
		Panel.select("count").onchange = function(_) {
			if (Panel.select("kind").value == "ibl") Panel.input("animation").checked = Panel.select("count").value == "3";
			change();
		};
		Panel.el("run").onclick = function(_) {
			if (_phase == "idle") start();
			else interrupt("采样已停止。已完成项目保留，当前项目未写入。");
		};
		Browser.document.addEventListener("visibilitychange", visibility);
		_assets.loadModel("assets/robot.glb");
		_assets.onComplete(loaded);
		_assets.onError(function(err:FutureErrorEvent):Void {
			_assets.stop();
			warn("模型加载失败，请刷新重试。" + err.error);
		});
		_assets.start();
	}

	private function loaded(result:AssetObject<Assets>):Void {
		if (_disposed) { _assets.clean(); return; }
		_world = new BenchmarkWorld(this, result.data.getModel("robot"));
		_world.scene.stats.profile.onFrame = sample;
		var query:js.html.URLSearchParams = new js.html.URLSearchParams(Browser.window.location.search);
		var kind:String = query.get("case");
		var c:CaseConfig = Cases.preset(Cases.kinds.indexOf(kind) < 0 ? "actors" : kind);
		var count:Null<Int> = Std.parseInt(query.get("count") ?? "");
		if (count != null && Cases.levels[Cases.kinds.indexOf(c.kind)].indexOf(count) >= 0) c.count = count;
		if (Cases.repeated(c.kind)) {
			var draw:String = query.get("draw");
			if (["plain","instance","static"].indexOf(draw) >= 0) c.draw = draw;
			var chunk:Null<Int> = Std.parseInt(query.get("chunk") ?? "");
			if (chunk != null && [0,8,16,32,64].indexOf(chunk) >= 0) c.chunk = chunk;
		}
		if (c.kind == "zones") {
			var mode:String = query.get("mode");
			if (["camera","hide","detach"].indexOf(mode) >= 0) c.regionMode = mode;
			var budget:Null<Int> = Std.parseInt(query.get("budget") ?? "");
			if (budget != null && [-1,0,1,2,4,8].indexOf(budget) >= 0) c.budget = budget;
			var hold:Null<Int> = Std.parseInt(query.get("hold") ?? "");
			if (hold != null && [0,30,120,600,1800].indexOf(hold) >= 0) c.hold = hold;
		}
		var sky:String = query.get("sky");
		if (["off","gradient","cube","procedural","blend","night","sunset","day"].indexOf(sky) >= 0 && (Cases.repeated(c.kind) || c.lighting)) {
			c.sky = sky;
			if (sky != "off") c.lighting = true;
		}
		var skyMode:String = Cases.sky(c);
		c.stars = SampleSky.modeStars(skyMode);
		c.atmosphere = SampleSky.modeAtmosphere(skyMode);
		c.starDensity = 55;
		c.sunHeight = SampleSky.modeSunHeight(skyMode);
		var mix:String = query.get("mix");
		var mixParsed:Null<Int> = Std.parseInt(mix ?? "");
		if (mixParsed != null) {
			c.mix = mixParsed < 0 ? 0 : mixParsed > 100 ? 100 : mixParsed;
			_mixExplicit = true;
		} else if (c.sky == "blend") c.mix = 50;
		var clouds:String = query.get("clouds");
		if (["off","low","high"].indexOf(clouds) >= 0) c.clouds = clouds;
		var volumeParam:String = query.get("volume");
		if (["off","low","high"].indexOf(volumeParam) >= 0) c.volume = volumeParam;
		var shadowParam:String = query.get("cloudShadow");
		if (shadowParam == "on") c.cloudShadow = true;
		else if (shadowParam == "off") c.cloudShadow = false;
		var coverageParsed:Null<Int> = Std.parseInt(query.get("volumeCoverage") ?? "");
		if (coverageParsed != null) c.volumeCoverage = coverageParsed < 0 ? 0 : coverageParsed > 100 ? 100 : coverageParsed;
		if (c.kind == "ibl") {
			if (query.get("view") == "skin") c.count = 3;
			c.animation = c.count == 3;
			if (query.get("skin") == "cpu") c.skin = "cpu";
			var normalParam:String = query.get("normal");
			if (normalParam == "on" || normalParam == "off") c.normal = normalParam == "on";
			var iblParam:String = query.get("ibl");
			if (iblParam == "on" || iblParam == "off") c.ibl = iblParam == "on";
			var probeParam:String = query.get("probe");
			if (probeParam == "on" || probeParam == "off") c.probe = probeParam == "on";
			var scaleParsed:Null<Int> = Std.parseInt(query.get("normalScale") ?? "");
			if (scaleParsed != null) c.normalScale = scaleParsed < 0 ? 0 : scaleParsed > 200 ? 200 : scaleParsed;
			var diffuseParsed:Null<Int> = Std.parseInt(query.get("diffuse") ?? query.get("iblDiffuse") ?? "");
			if (diffuseParsed != null) c.iblDiffuse = diffuseParsed < 0 ? 0 : diffuseParsed > 200 ? 200 : diffuseParsed;
			var specularParsed:Null<Int> = Std.parseInt(query.get("specular") ?? query.get("iblSpecular") ?? "");
			if (specularParsed != null) c.iblSpecular = specularParsed < 0 ? 0 : specularParsed > 200 ? 200 : specularParsed;
			var roughParsed:Null<Int> = Std.parseInt(query.get("roughness") ?? query.get("roughnessOffset") ?? "");
			if (roughParsed != null) c.roughnessOffset = roughParsed < -50 ? -50 : roughParsed > 50 ? 50 : roughParsed;
		}
		if (c.kind == "toon") {
			if (query.get("animation") == "off") c.animation = false;
			var toonFlag:String = query.get("toon");
			if (toonFlag == "on" || toonFlag == "off") c.toon = toonFlag == "on";
			var rimFlag:String = query.get("rim");
			if (rimFlag == "on" || rimFlag == "off") c.rim = rimFlag == "on";
			var outlineFlag:String = query.get("outline");
			if (outlineFlag == "on" || outlineFlag == "off") c.outline = outlineFlag == "on";
			var lmFlag:String = query.get("lightmap");
			if (lmFlag == "on" || lmFlag == "off") c.lightmap = lmFlag == "on";
			var vcFlag:String = query.get("vertexColor");
			if (vcFlag == "on" || vcFlag == "off") c.vertexColor = vcFlag == "on";
			var customFlag:String = query.get("custom");
			if (customFlag == "on" || customFlag == "off") c.custom = customFlag == "on";
			var bandsParsed:Null<Int> = Std.parseInt(query.get("toonBands") ?? query.get("bands") ?? "");
			if (bandsParsed != null) c.toonBands = bandsParsed < 2 ? 2 : bandsParsed > 4 ? 4 : bandsParsed;
			var thresholdParsed:Null<Int> = Std.parseInt(query.get("toonThreshold") ?? query.get("threshold") ?? "");
			if (thresholdParsed != null) c.toonThreshold = thresholdParsed < 0 ? 0 : thresholdParsed > 100 ? 100 : thresholdParsed;
			var softnessParsed:Null<Int> = Std.parseInt(query.get("toonSoftness") ?? query.get("softness") ?? "");
			if (softnessParsed != null) c.toonSoftness = softnessParsed < 0 ? 0 : softnessParsed > 100 ? 100 : softnessParsed;
			var rimParsed:Null<Int> = Std.parseInt(query.get("rimStrength") ?? "");
			if (rimParsed != null) c.rimStrength = rimParsed < 0 ? 0 : rimParsed > 200 ? 200 : rimParsed;
			var widthParsed:Null<Int> = Std.parseInt(query.get("outlineWidth") ?? "");
			if (widthParsed != null) c.outlineWidth = widthParsed < 0 ? 0 : widthParsed > 80 ? 80 : widthParsed;
			var lmParsed:Null<Int> = Std.parseInt(query.get("lightmapStrength") ?? "");
			if (lmParsed != null) c.lightmapStrength = lmParsed < 0 ? 0 : lmParsed > 200 ? 200 : lmParsed;
			var shiftParsed:Null<Int> = Std.parseInt(query.get("customShift") ?? query.get("shift") ?? "");
			if (shiftParsed != null) c.customShift = shiftParsed < 0 ? 0 : shiftParsed > 100 ? 100 : shiftParsed;
			if (query.get("skin") == "cpu") c.skin = "cpu";
		}
		var sun:String = query.get("sun");
		if (["off","follow","noon","dusk"].indexOf(sun) >= 0) {
			c.sunPreset = sun;
			_sunExplicit = true;
		} else c.sunPreset = SampleSky.modeSunPreset(skyMode);
		var moon:String = query.get("moon");
		if (["off","night","follow"].indexOf(moon) >= 0) {
			c.moonPreset = moon;
			_moonExplicit = true;
		} else c.moonPreset = SampleSky.modeMoonPreset(skyMode);
		var starsParam:String = query.get("stars");
		if (starsParam == "on" || starsParam == "off") {
			c.stars = starsParam == "on";
			_starsExplicit = true;
		}
		var atmoParam:String = query.get("atmosphere");
		if (atmoParam == "on" || atmoParam == "off") {
			c.atmosphere = atmoParam == "on";
			_atmosphereExplicit = true;
		}
		var densityParsed:Null<Int> = Std.parseInt(query.get("starDensity") ?? "");
		if (densityParsed != null) c.starDensity = densityParsed < 0 ? 0 : densityParsed >100 ? 100 : densityParsed;
		var heightParsed:Null<Int> = Std.parseInt(query.get("sunHeight") ?? "");
		if (heightParsed != null) {
			c.sunHeight = heightParsed == SampleSky.NO_SUN_HEIGHT ? heightParsed : heightParsed < -90 ? -90 : heightParsed > 90 ? 90 : heightParsed;
			_sunHeightExplicit = true;
		} else if (_sunExplicit && c.sunPreset != "off") c.sunHeight = SampleSky.NO_SUN_HEIGHT;
		var yaw:Null<Int> = Std.parseInt(query.get("yaw") ?? "");
		if (yaw != null && [0,45,90,180,270].indexOf(yaw) >= 0) c.yaw = yaw;
		var pose:String = query.get("pose");
		if (Cases.actor(c.kind) && ["full","lod","sync","shared"].indexOf(pose) >= 0) c.pose = pose;
		var quality:String = query.get("quality");
		if (["default","auto","low","medium","high"].indexOf(quality) >= 0) c.quality = quality;
		var lights:String = query.get("lights");
		if (lights == "0" || lights == "1" || lights == "2") c.lights = Std.parseInt(lights);
		var shadow:String = query.get("shadow");
		if (["0","256","512","1024","2048"].indexOf(shadow) >= 0) {
			c.shadow = Std.parseInt(shadow);
			if (c.shadow > 0) c.lighting = true;
		}
		var bloom:String = query.get("bloom");
		if (bloom == "on") c.bloom = true;
		else if (bloom == "off") c.bloom = false;
		c.spatial = Cases.repeated(c.kind) && query.get("spatial") == "on";
		c.lod = c.kind == "spheres" && c.draw != "static" && query.get("lod") == "on";
		if (Cases.actor(c.kind) || Cases.repeated(c.kind)) c.perspective = query.get("projection") == "perspective";
		var scope:String = query.get("scope");
		if (scope == "spatial" || scope == "quality" || scope == "sky" || scope == "atmosphere" || scope == "volume" || scope == "ibl" || scope == "toon" || scope == "views" || scope == "effects") Panel.select("scope").value = scope;
		c.indexed = query.get("indexed") != "off";
		if (c.views != null) {
			c.views.readQuery();
			if (query.get("animation") == "off") c.animation = false;
			if (query.get("skin") == "cpu") c.skin = "cpu";
		}
		if (c.effects != null) {
			c.effects.readQuery();
			c.animation = query.get("animation") != "off";
		}
		if (c.kind == "toon" || c.views != null || c.effects != null) {
			// 两组展台对照沿用相同的镜头、暖主光和深色渐变背景。
			c.sky = "gradient";
			c.yaw = 0;
			c.perspective = true;
			c.mix = 0;
			c.clouds = "off";
			c.stars = false;
			c.atmosphere = false;
			c.starDensity = 55;
			c.sunHeight = SampleSky.NO_SUN_HEIGHT;
			c.volume = "off";
			c.cloudShadow = false;
			c.volumeCoverage = 55;
		}
		if (c.kind == "ibl") {
			// 6.2 摄影棚实验用例固定背景、镜头与主光，只由 6.2 开关控制可选效果。
			c.sky = "cube";
			c.yaw = 0;
			c.perspective = true;
			c.mix = 0;
			c.clouds = "off";
			c.stars = false;
			c.atmosphere = false;
			c.starDensity = 55;
			c.sunHeight = SampleSky.NO_SUN_HEIGHT;
			c.volume = "off";
			c.cloudShadow = false;
			c.volumeCoverage = 55;
		}
		choose(c);
		lock(false);
		_timer = Browser.window.setInterval(paint, 300);
	}

	private function choose(c:CaseConfig, displayOnly:Bool = false):Void {
		LakeSettings.show(c.effects);
		ViewControls.show(c.views);
		var zones:Bool = c.kind == "zones";
		Panel.el("regionSettings").hidden = !zones;
		var repeated:Bool = Cases.repeated(c.kind);
		var actor:Bool = Cases.actor(c.kind);
		Panel.el("geometrySettings").hidden = !repeated && !actor && c.kind != "sky";
		Panel.el("modelSettings").hidden = !actor && !(c.kind == "ibl" && c.count == 3) && c.kind != "toon" && c.views == null;
		Panel.el("poseSettings").hidden = !actor || c.kind == "toon";
		Panel.el("iblSettings").hidden = c.kind != "ibl";
		Panel.el("toonSettings").hidden = c.kind != "toon";
		Panel.el("viewSettings").hidden = !actor && !repeated;
		Panel.el("spatialSetting").hidden = !repeated;
		Panel.el("lodSetting").hidden = c.kind != "spheres";
		Panel.el("skySettings").hidden = !c.lighting || c.kind == "ibl" || c.kind == "toon" || c.views != null || c.effects != null;
		Panel.select("sky").value = c.lighting ? Cases.sky(c) : "gradient";
		Panel.select("yaw").value = Std.string(c.yaw);
		Panel.input("mix").value = Std.string(Cases.mix(c));
		Panel.text("mixValue", Cases.mix(c) + "%");
		Panel.select("clouds").value = Cases.clouds(c);
		Panel.select("sunPreset").value = Cases.sunPreset(c);
		Panel.select("moonPreset").value = Cases.moonPreset(c);
		Panel.input("stars").checked = Cases.stars(c);
		Panel.input("atmosphere").checked = Cases.atmosphere(c);
		Panel.input("starDensity").value = Std.string(Cases.starDensity(c));
		Panel.text("starDensityValue", Cases.starDensity(c) + "%");
		setSunHeightControl(Cases.sunHeight(c));
		Panel.select("volume").value = Cases.volume(c);
		Panel.input("cloudShadow").checked = Cases.cloudShadow(c);
		Panel.input("volumeCoverage").value = Std.string(Cases.volumeCoverage(c));
		Panel.text("volumeCoverageValue", Cases.volumeCoverage(c) + "%");
		Panel.select("projection").value = c.perspective ? "perspective" : "ortho";
		Panel.select("pose").value = c.pose;
		Panel.input("spatial").checked = c.spatial;
		Panel.input("lod").checked = c.lod;
		Panel.select("station").value = "0";
		Panel.select("regionMode").value = c.regionMode;
		Panel.select("budget").value = Std.string(c.budget);
		Panel.select("hold").value = Std.string(c.hold);
		Panel.select("kind").value = c.kind;
		var i:Int = Cases.kinds.indexOf(c.kind);
		Panel.text("unit", Cases.units[i]);
		Panel.el("count").textContent = "";
		for (n in Cases.levels[i]) Panel.option("count", Std.string(n), c.kind == "ibl" ? (n == 3 ? "镜像与蒙皮" : "材质球") : c.effects != null ? "湖心灯塔" : c.views != null ? "角色展台" : c.kind == "toon" ? "主视觉" : Std.string(n));
		Panel.select("count").value = Std.string(c.count);
		Panel.select("drawMode").value = c.draw;
		Panel.select("indexed").value = c.indexed ? "yes" : "no";
		Panel.select("chunk").value = Std.string(c.chunk);
		Panel.select("batch").value = c.batch;
		Panel.select("skin").value = c.skin;
		Panel.select("shadow").value = Std.string(c.shadow);
		Panel.input("animation").checked = c.animation;
		Panel.input("lighting").checked = c.lighting;
		Panel.input("bloom").checked = c.bloom;
		Panel.input("gpuTimer").checked = c.gpuTimer;
		Panel.select("quality").value = Cases.quality(c);
		Panel.select("lights").value = Std.string(Cases.lights(c));
		Panel.input("normal").checked = Cases.normal(c);
		Panel.input("ibl").checked = Cases.ibl(c);
		Panel.input("probe").checked = Cases.probe(c);
		Panel.input("normalScale").value = Std.string(Cases.normalScale(c));
		Panel.text("normalScaleValue", Cases.normalScale(c) + "%");
		Panel.input("iblDiffuse").value = Std.string(Cases.iblDiffuse(c));
		Panel.text("iblDiffuseValue", Cases.iblDiffuse(c) + "%");
		Panel.input("iblSpecular").value = Std.string(Cases.iblSpecular(c));
		Panel.text("iblSpecularValue", Cases.iblSpecular(c) + "%");
		Panel.input("roughnessOffset").value = Std.string(Cases.roughnessOffset(c));
		Panel.text("roughnessOffsetValue", Cases.roughnessOffset(c) + "%");
		Panel.input("toon").checked = Cases.toon(c);
		Panel.input("rim").checked = Cases.rim(c);
		Panel.input("outline").checked = Cases.outline(c);
		Panel.input("lightmap").checked = Cases.lightmap(c);
		Panel.input("vertexColor").checked = Cases.vertexColor(c);
		Panel.input("custom").checked = Cases.custom(c);
		Panel.select("toonBands").value = Std.string(Cases.toonBands(c));
		Panel.input("toonThreshold").value = Std.string(Cases.toonThreshold(c));
		Panel.text("toonThresholdValue", Cases.toonThreshold(c) + "%");
		Panel.input("toonSoftness").value = Std.string(Cases.toonSoftness(c));
		Panel.text("toonSoftnessValue", Cases.toonSoftness(c) + "%");
		Panel.input("rimStrength").value = Std.string(Cases.rimStrength(c));
		Panel.text("rimStrengthValue", Cases.rimStrength(c) + "%");
		Panel.input("outlineWidth").value = Std.string(Cases.outlineWidth(c));
		Panel.text("outlineWidthValue", (Cases.outlineWidth(c) / 10) + " px");
		Panel.input("lightmapStrength").value = Std.string(Cases.lightmapStrength(c));
		Panel.text("lightmapStrengthValue", Cases.lightmapStrength(c) + "%");
		Panel.input("customShift").value = Std.string(Cases.customShift(c));
		Panel.text("customShiftValue", Cases.customShift(c) + "%");
		if (!displayOnly) change();
	}

	private function change():Void {
		var kind:String = Panel.select("kind").value;
		var actor:Bool = Cases.actor(kind);
		var iblKind:Bool = kind == "ibl";
		var toonKind:Bool = kind == "toon";
		var gallery:Bool = toonKind || kind == "views";
		var lake:Bool = kind == "effects";
		var repeated:Bool = Cases.repeated(kind);
		var draw:String = kind == "zones" ? "instance" : repeated ? Panel.select("drawMode").value : "plain";
		Panel.select("drawMode").disabled = !repeated;
		Panel.select("chunk").disabled = draw == "plain";
		Panel.select("indexed").disabled = kind == "particles" || kind == "empty";
		Panel.select("drawMode").value = draw;
		Panel.select("hold").disabled = Std.parseInt(Panel.select("budget").value) <= 0;
		Panel.select("station").value = "0";
		var noLights:Bool = kind == "zones" || kind == "empty" || kind == "particles" || kind == "cycle";
		Panel.input("lighting").disabled = noLights || lake;
		if (lake) Panel.input("lighting").checked = true;
		var lit:Bool = !noLights && Panel.input("lighting").checked;
		Panel.select("count").disabled = kind == "empty" || gallery || lake;
		var iblSkin:Bool = iblKind && Panel.select("count").value == "3";
		Panel.select("batch").disabled = !actor && !iblSkin && !gallery;
		Panel.select("skin").disabled = !actor && !iblSkin && !gallery;
		Panel.el("modelSettings").hidden = !actor && !iblSkin && !gallery;
		Panel.el("iblSettings").hidden = !iblKind;
		Panel.el("toonSettings").hidden = !toonKind;
		Panel.el("poseSettings").hidden = !actor || toonKind;
		Panel.el("viewSettings").hidden = !actor && !repeated;
		Panel.select("shadow").disabled = Panel.input("bloom").disabled = Panel.select("lights").disabled = !lit;
		Panel.input("animation").disabled = !actor && kind != "particles" && kind != "culling" && !iblSkin && !gallery && !lake && !(kind == "crops" && draw == "instance");
		if (Panel.input("animation").disabled) Panel.input("animation").checked = false;
		var sky:String = lit ? Panel.select("sky").value : "off";
		var procSky:Bool = lit && SampleSky.isProcedural(sky);
		Panel.el("skySettings").hidden = !lit || iblKind || gallery || lake;
		for (id in ["normal","ibl","probe","normalScale","iblDiffuse","iblSpecular","roughnessOffset"])
			Panel.input(id).disabled = !lit;
		var toonExplicit:Bool = toonKind && lit;
		for (id in ["toon","rim","outline","lightmap","vertexColor","custom","toonBands","toonThreshold","toonSoftness","rimStrength","outlineWidth","lightmapStrength","customShift"])
			Panel.input(id).disabled = !toonExplicit;
		var cloudsValue:String = Panel.select("clouds").value;
		var sunValue:String = Panel.select("sunPreset").value;
		var moonValue:String = Panel.select("moonPreset").value;
		var starsValue:Bool = Panel.input("stars").checked;
		var atmoValue:Bool = Panel.input("atmosphere").checked;
		var densityValue:Int = starDensityValue();
		Panel.text("starDensityValue", densityValue + "%");
		var sunHeightValue:Int = sunHeightValue();
		var volumeValue:String = Panel.select("volume").value;
		var cloudShadowValue:Bool = Panel.input("cloudShadow").checked;
		var coverageValue:Int = volumeCoverageValue();
		Panel.text("volumeCoverageValue", coverageValue + "%");
		var mixPercent:Int = mixValue();
		Panel.text("mixValue", mixPercent + "%");
		var normalScalePercent:Int = normalScaleValue();
		var iblDiffusePercent:Int = iblPercentValue("iblDiffuse");
		var iblSpecularPercent:Int = iblPercentValue("iblSpecular");
		var roughnessPercent:Int = roughnessOffsetValue();
		Panel.text("normalScaleValue", normalScalePercent + "%");
		Panel.text("iblDiffuseValue", iblDiffusePercent + "%");
		Panel.text("iblSpecularValue", iblSpecularPercent + "%");
		Panel.text("roughnessOffsetValue", roughnessPercent + "%");
		// 正交相机的背景射线彼此平行；六面、程序化、混合以及云/日月叠加渐变都需要透视相机。
		var toonBandsPercent:Int = toonInt("toonBands", 2, 2, 4);
		var toonThresholdPercent:Int = toonInt("toonThreshold", 35, 0, 100);
		var toonSoftnessPercent:Int = toonInt("toonSoftness", 8, 0, 100);
		var rimStrengthPercent:Int = toonInt("rimStrength", 80, 0, 200);
		var outlineWidthPercent:Int = toonInt("outlineWidth", 20, 0, 80);
		var lightmapStrengthPercent:Int = toonInt("lightmapStrength", 100, 0, 200);
		var customShiftPercent:Int = toonInt("customShift", 12, 0, 100);
		Panel.text("toonThresholdValue", toonThresholdPercent + "%");
		Panel.text("toonSoftnessValue", toonSoftnessPercent + "%");
		Panel.text("rimStrengthValue", rimStrengthPercent + "%");
		Panel.text("outlineWidthValue", (outlineWidthPercent / 10) + " px");
		Panel.text("lightmapStrengthValue", lightmapStrengthPercent + "%");
		Panel.text("customShiftValue", customShiftPercent + "%");
		var perspectiveOverlay:Bool = sky != "off" && (cloudsValue != "off" || sunValue != "off" || moonValue != "off");
		var perspectiveSky:Bool = lake || iblKind || gallery || sky == "cube" || SampleSky.isProcedural(sky) || sky == "blend" || perspectiveOverlay;
		if (perspectiveSky) Panel.select("projection").value = "perspective";
		Panel.select("projection").disabled = perspectiveSky;
		Panel.select("yaw").disabled = !SampleSky.isRotatable(sky);
		Panel.input("mix").disabled = !lit || sky != "blend";
		Panel.select("clouds").disabled = !lit || sky == "off";
		Panel.select("sunPreset").disabled = !lit || sky == "off";
		Panel.select("moonPreset").disabled = !lit || sky == "off";
		Panel.input("stars").disabled = !procSky;
		Panel.input("atmosphere").disabled = !procSky;
		Panel.input("starDensity").disabled = !procSky;
		Panel.input("sunHeight").disabled = !procSky;
		Panel.select("volume").disabled = !procSky;
		Panel.input("cloudShadow").disabled = !procSky || volumeValue == "off";
		Panel.input("volumeCoverage").disabled = !procSky || volumeValue == "off";
		Panel.input("lod").disabled = draw == "static";
		if (draw == "static") Panel.input("lod").checked = false;
		Panel.select("pose").disabled = !Panel.input("animation").checked;
		_config = {
			spatial:repeated && Panel.input("spatial").checked, lod:kind == "spheres" && draw != "static" && Panel.input("lod").checked,
			pose:actor && Panel.input("animation").checked ? Panel.select("pose").value : "full",
			sky:sky, yaw:SampleSky.isRotatable(sky) ? Std.parseInt(Panel.select("yaw").value) : 0,
			perspective:Panel.select("projection").value == "perspective",
			regionMode:Panel.select("regionMode").value, budget:Std.parseInt(Panel.select("budget").value),
			hold:Std.parseInt(Panel.select("hold").value),
			draw:draw, chunk:draw == "plain" ? 0 : Std.parseInt(Panel.select("chunk").value), indexed:Panel.select("indexed").value == "yes",
			views:kind == "views" ? ViewControls.read() : null, effects:lake ? LakeSettings.read() : null,
			kind:kind, count:Std.parseInt(Panel.select("count").value), batch:Panel.select("batch").value, skin:Panel.select("skin").value,
			animation:Panel.input("animation").checked, lighting:lit, shadow:lit ? Std.parseInt(Panel.select("shadow").value) : 0,
			bloom:lit && Panel.input("bloom").checked, gpuTimer:Panel.input("gpuTimer").checked, quality:Panel.select("quality").value,
			lights:Std.parseInt(Panel.select("lights").value), mix:mixPercent,
			clouds:cloudsValue, sunPreset:sunValue, moonPreset:moonValue,
			stars:procSky && starsValue, atmosphere:procSky && atmoValue,
			starDensity:procSky ? densityValue : 55, sunHeight:procSky ? sunHeightValue : SampleSky.NO_SUN_HEIGHT,
			volume:procSky ? volumeValue : "off", cloudShadow:procSky && volumeValue != "off" && cloudShadowValue,
			volumeCoverage:procSky && volumeValue != "off" ? coverageValue : 55,
			normal:iblKind && Panel.input("normal").checked, ibl:iblKind && Panel.input("ibl").checked, probe:iblKind && Panel.input("probe").checked,
			normalScale:iblKind ? normalScalePercent : 100, iblDiffuse:iblKind ? iblDiffusePercent : 100,
			iblSpecular:iblKind ? iblSpecularPercent : 100, roughnessOffset:iblKind ? roughnessPercent : 0,
			toon:toonKind && Panel.input("toon").checked, rim:toonKind && Panel.input("rim").checked,
			outline:toonKind && Panel.input("outline").checked, lightmap:toonKind && Panel.input("lightmap").checked,
			vertexColor:toonKind && Panel.input("vertexColor").checked, custom:toonKind && Panel.input("custom").checked,
			toonBands:toonKind ? toonBandsPercent : 2, toonThreshold:toonKind ? toonThresholdPercent : 35,
			toonSoftness:toonKind ? toonSoftnessPercent : 8, rimStrength:toonKind ? rimStrengthPercent : 80,
			outlineWidth:toonKind ? outlineWidthPercent : 20, lightmapStrength:toonKind ? lightmapStrengthPercent : 100,
			customShift:toonKind ? customShiftPercent : 12
		};
		if (_world != null) {
			var previous:CaseConfig = _world.config;
			if (previous != null && _world.scene.environment != null && sameSceneSettings(previous, _config)) {
				if (iblKind && _world.updateIbl(_config)) {
					Panel.text("caseName", Cases.label(_config));
					idleHint();
					return;
				}
				if (toonKind && _world.updateToon(_config)) {
					Panel.text("caseName", Cases.label(_config));
					idleHint();
					return;
				}
				if (!lake && !iblKind && !gallery && _world.updateSky(_config)) {
					Panel.text("caseName", Cases.label(_config));
					idleHint();
					return;
				}
			}
			_world.configure(_config);
			resetWindow();
			idleHint();
		}
	}

	/** 6.2 实时面板调参：只更新材质、环境 IBL 强度与探针开关，不重建场景或重置镜头。 */
	private function onIblInput():Void {
		if (_config == null || _config.kind != "ibl") return;
		var normalScalePercent:Int = normalScaleValue();
		var iblDiffusePercent:Int = iblPercentValue("iblDiffuse");
		var iblSpecularPercent:Int = iblPercentValue("iblSpecular");
		var roughnessPercent:Int = roughnessOffsetValue();
		Panel.text("normalScaleValue", normalScalePercent + "%");
		Panel.text("iblDiffuseValue", iblDiffusePercent + "%");
		Panel.text("iblSpecularValue", iblSpecularPercent + "%");
		Panel.text("roughnessOffsetValue", roughnessPercent + "%");
		if (_phase != "idle" || _world == null) return;
		_config.normal = Panel.input("normal").checked;
		_config.ibl = Panel.input("ibl").checked;
		_config.probe = Panel.input("probe").checked;
		_config.normalScale = normalScalePercent;
		_config.iblDiffuse = iblDiffusePercent;
		_config.iblSpecular = iblSpecularPercent;
		_config.roughnessOffset = roughnessPercent;
		if (_world.updateIbl(_config)) {
			Panel.text("caseName", Cases.label(_config));
			Panel.text("status", "已实时更新 6.2 法线 / IBL 参数，镜头保持不变。");
			return;
		}
		change();
	}

	/** 6.3 实时面板调参：只更新材质开关与参数，不重建场景、不重置镜头。 */
	private function onToonInput():Void {
		if (_config == null || _config.kind != "toon") return;
		var bands:Int = toonInt("toonBands", 2, 2, 4);
		var threshold:Int = toonInt("toonThreshold", 35, 0, 100);
		var softness:Int = toonInt("toonSoftness", 8, 0, 100);
		var rimValue:Int = toonInt("rimStrength", 80, 0, 200);
		var outlineValue:Int = toonInt("outlineWidth", 20, 0, 80);
		var lmValue:Int = toonInt("lightmapStrength", 100, 0, 200);
		var shift:Int = toonInt("customShift", 12, 0, 100);
		Panel.text("toonThresholdValue", threshold + "%");
		Panel.text("toonSoftnessValue", softness + "%");
		Panel.text("rimStrengthValue", rimValue + "%");
		Panel.text("outlineWidthValue", (outlineValue / 10) + " px");
		Panel.text("lightmapStrengthValue", lmValue + "%");
		Panel.text("customShiftValue", shift + "%");
		if (_phase != "idle" || _world == null) return;
		_config.toon = Panel.input("toon").checked;
		_config.rim = Panel.input("rim").checked;
		_config.outline = Panel.input("outline").checked;
		_config.lightmap = Panel.input("lightmap").checked;
		_config.vertexColor = Panel.input("vertexColor").checked;
		_config.custom = Panel.input("custom").checked;
		_config.toonBands = bands;
		_config.toonThreshold = threshold;
		_config.toonSoftness = softness;
		_config.rimStrength = rimValue;
		_config.outlineWidth = outlineValue;
		_config.lightmapStrength = lmValue;
		_config.customShift = shift;
		if (_world.updateToon(_config)) {
			Panel.text("caseName", Cases.label(_config));
			Panel.text("status", "已实时更新 6.3 材质参数，镜头保持不变。");
			return;
		}
		change();
	}

	private function toonInt(id:String, fallback:Int, min:Int, max:Int):Int {
		var element:js.html.Element = Panel.el(id);
		if (element == null) return fallback;
		var raw:String = cast Reflect.field(element, "value");
		var parsed:Null<Int> = Std.parseInt(raw);
		if (parsed == null) return fallback;
		return parsed < min ? min : parsed > max ? max : parsed;
	}

	private function iblPercentValue(id:String):Int {
		var raw:String = Panel.input(id).value;
		var parsed:Null<Int> = Std.parseInt(raw);
		if (parsed == null) return 100;
		return parsed < 0 ? 0 : parsed > 200 ? 200 : parsed;
	}

	private function normalScaleValue():Int return iblPercentValue("normalScale");

	private function roughnessOffsetValue():Int {
		var raw:String = Panel.input("roughnessOffset").value;
		var parsed:Null<Int> = Std.parseInt(raw);
		if (parsed == null) return 0;
		return parsed < -50 ? -50 : parsed > 50 ? 50 : parsed;
	}

	/** 星空密度滑块高频路径：只更新现有 Sky3D.starDensity，避免重建场景。 */
	private function onStarDensityInput():Void {
		var densityPercent:Int = starDensityValue();
		Panel.text("starDensityValue", densityPercent + "%");
		if (_phase == "idle" && _world != null && _config != null && _world.updateSkyStarDensity(densityPercent)) {
			_config.starDensity = densityPercent;
			return;
		}
		change();
	}

	private function starDensityValue():Int {
		var raw:String = Panel.input("starDensity").value;
		var parsed:Null<Int> = Std.parseInt(raw);
		if (parsed == null) return 55;
		return parsed < 0 ? 0 : parsed > 100 ? 100 : parsed;
	}

	private function sunHeightValue():Int {
		var raw:String = StringTools.trim(Panel.input("sunHeight").value);
		if (raw == "") return SampleSky.NO_SUN_HEIGHT;
		var parsed:Null<Int> = Std.parseInt(raw);
		if (parsed == null) return SampleSky.NO_SUN_HEIGHT;
		if (parsed == SampleSky.NO_SUN_HEIGHT) return parsed;
		return parsed < -90 ? -90 : parsed > 90 ? 90 : parsed;
	}

	private function setSunHeightControl(value:Int):Void {
		Panel.input("sunHeight").value = value == SampleSky.NO_SUN_HEIGHT ? "" : Std.string(value);
	}

	/** 体积云覆盖滑块高频路径：只更新现有 VolumeClouds3D.coverage，避免重建场景和重置风相位。 */
	private function onVolumeCoverageInput():Void {
		var coverage:Int = volumeCoverageValue();
		Panel.text("volumeCoverageValue", coverage + "%");
		if (_phase == "idle" && _world != null && _config != null && _world.updateSkyVolumeCoverage(coverage)) {
			_config.volumeCoverage = coverage;
			return;
		}
		change();
	}

	private function volumeCoverageValue():Int {
		var raw:String = Panel.input("volumeCoverage").value;
		var parsed:Null<Int> = Std.parseInt(raw);
		if (parsed == null) return 55;
		return parsed < 0 ? 0 : parsed > 100 ? 100 : parsed;
	}

	/** 混合滑块高频路径：只更新现有 Sky3D.blend 和懒加载第二张图，避免重建场景。 */
	private function onMixInput():Void {
		_mixExplicit = true;
		var mixPercent:Int = mixValue();
		Panel.text("mixValue", mixPercent + "%");
		if (_phase == "idle" && _world != null && _config != null && _world.updateSkyBlend(mixPercent)) {
			_config.mix = mixPercent;
			return;
		}
		change();
	}

	private function mixValue():Int {
		var raw:String = Panel.input("mix").value;
		var parsed:Null<Int> = Std.parseInt(raw);
		if (parsed == null) return 0;
		return parsed < 0 ? 0 : parsed > 100 ? 100 : parsed;
	}

	/** 仅天空/日月/云/混合参数变化时复用场景与镜头。 */
	private function sameSceneSettings(previous:CaseConfig, next:CaseConfig):Bool {
		return previous.kind == next.kind && previous.count == next.count && previous.spatial == next.spatial
			&& previous.lod == next.lod && previous.pose == next.pose && previous.perspective == next.perspective
			&& previous.regionMode == next.regionMode && previous.budget == next.budget && previous.hold == next.hold
			&& previous.draw == next.draw && previous.chunk == next.chunk && previous.indexed == next.indexed
			&& previous.batch == next.batch && previous.skin == next.skin && previous.animation == next.animation
			&& previous.lighting == next.lighting && previous.shadow == next.shadow && previous.bloom == next.bloom
			&& previous.gpuTimer == next.gpuTimer && previous.quality == next.quality && previous.lights == next.lights;
	}

	private function idleHint():Void {
		if (_config == null) return;
		var all:Bool = Panel.select("scope").value != "one";
		var cycle:Bool = !all && _config.kind == "cycle";
		Panel.select("duration").disabled = cycle;
		Panel.text("status", cycle ? "手动启动后创建和释放角色 100 轮。" :
			Panel.select("scope").value == "spatial" ? "11 项固定对照，分别比较空间索引、几何 LOD、姿态与天空。" :
			Panel.select("scope").value == "quality" ? "5 项画质对照，相同相机、光照、1024 阴影、两盏局部光与泛光请求。" :
			Panel.select("scope").value == "sky" ? "6 项天空对照，相同视角与前景比较渐变、单/双天空、程序化日月与低/高云。" :
			Panel.select("scope").value == "atmosphere" ? "6 项 P2 对照：相同镜头/前景比较夜景星空关开、日落大气关开与白天大气关开。" :
			Panel.select("scope").value == "volume" ? "6 项 P3 对照：相同镜头/光照/地面比较无云、解析云与低/高体积云及云影。" :
			Panel.select("scope").value == "ibl" ? "6 项固定对照，分别比较法线、环境漫射、镜面反射和局部探针。" :
			Panel.select("scope").value == "effects" ? "9 项固定对照。点击湖面触发涟漪，拖动镜头观察植被朝向和倒影。" :
			_config.kind == "effects" && !all ? "点击湖面触发涟漪，拖动镜头观察面片朝向。可单独关闭风、贴花与倒影。" :
			Panel.select("scope").value == "views" ? "10 项固定对照，分别比较副相机、刷新间隔、分辨率和后处理。" :
			_config.kind == "views" && !all ? "右侧屏幕拍摄角色，左上角显示俯视画面。将散焦半径调至 0 可关闭景深。" :
			Panel.select("scope").value == "toon" ? "7 项固定对照，从基础材质开始，逐项加入 6 个效果。" :
			_config.kind == "sky" && !all ? "拖拽环视天空，选择 0 个材质球可单独观察背景。" :
			_config.kind == "ibl" && !all ? (_config.count == 3 ? "左右面板采用相反的 X 缩放。可切换 CPU 与 GPU 蒙皮。" : "切换局部探针看左前球，切换法线贴图看前排金球。") :
			_config.kind == "toon" && !all ? "查看两侧球体的色阶与轮廓。拖动自定义相位可旋转背板光环。" :
			Panel.select("scope").value == "regions" ? "9 项固定对照，覆盖三种处理方式和三档预算。" :
			_config.kind == "zones" && !all ? "采样时依次经过 A、B、C，再返回并卸载。" :
			Panel.select("scope").value == "geometry" ? "20 项索引和提交方式对照，每项预热 2 秒。" :
			(_config.kind == "culling" || _config.kind == "spheres") && !all ? "单击物件查看拾取结果，滚轮缩放可观察细节变化。" :
			_config.kind == "crops" && _config.draw == "instance" && !all ? "动态更新开启后，每帧只修改一株作物的颜色。" : all ?
			"11 项固定负载，每项先预热 2 秒。" : "预热 2 秒，完成后自动保存本机基线。");
	}

	private function resetWindow():Void {
		_skip = true;
		_lastFrameAt = RenderProfile3D.now();
		_panel.reset(_world.config);
	}

	private function lock(active:Bool):Void {
		Panel.el("live").innerHTML = active ? "<i></i>采样任务" : "<i></i>实时预览";
		var manual:Bool = !active && !_lost && _world != null;
		if (_world != null) _world.orbit.enabled = manual;
		Panel.input("resetView").disabled = !manual;
		Panel.text("cameraHint", active ? "采样中 · 镜头已锁定" : "拖拽旋转 · 滚轮/双指缩放");
		Panel.input("rebind").disabled = active || _lost;
		Panel.input("restore").disabled = active || _lost || _gl == null;
		Panel.input("options").disabled = active || _lost;
		Panel.input("reset").disabled = active || _lost;
		Panel.input("run").disabled = _lost;
		Panel.input("export").disabled = active || Panel.el("history").childElementCount == 0;
		Panel.el("run").className = active ? "running" : "";
		Panel.text("run", active ? "■　停止采样" : "▶　开始采样");
	}

	private function start():Void {
		if (_world == null || _world.scene.stats.lastError != null) return;
		_seconds = Std.parseInt(Panel.select("duration").value);
		_plan = switch (Panel.select("scope").value) {
			case "suite": Cases.suite(_config.gpuTimer);
			case "spatial": Cases.spatialSuite(_config.gpuTimer);
			case "regions": Cases.regionSuite(_config.gpuTimer);
			case "geometry": Cases.geometrySuite(_config.gpuTimer);
			case "quality": Cases.qualitySuite(_config.gpuTimer);
			case "sky": Cases.skySuite(_config.gpuTimer);
			case "atmosphere": Cases.atmosphereSuite(_config.gpuTimer);
			case "volume": Cases.volumeSuite(_config.gpuTimer);
			case "ibl": Cases.iblSuite(_config.gpuTimer);
			case "effects": Cases.effectSuite(_config.gpuTimer);
			case "views": Cases.viewSuite(_config.gpuTimer);
			case "toon": Cases.toonSuite(_config.gpuTimer);
			default: [_config];
		};
		_index = 0;
		lock(true);
		prepare();
	}

	private function prepare():Void {
		_phase = "warm";
		_elapsed = 0;
		choose(_plan[_index], true);
		_world.configure(_plan[_index]);
		// 跨区场景在空画面预热，保留第一段资源创建和上传的真实开销。
		if (_world.route != null) {
			_world.route.progress = 0.95;
			_world.route.update();
		}
		resetWindow();
		progress();
	}

	private function sample(p:RenderProfile3D):Void {
		_lastFrameAt = RenderProfile3D.now();
		var animation:Float = _world.takeAnimationMs();
		if (Browser.document.hidden || _disposed) return;
		_panel.resourceEvents(_world, p);
		if (_skip || p.frameMs <= 0) {
			_skip = false;
			return;
		}
		var engineRender:Render = cast Hxmaker.engine.renderer;
		_panel.push(_world, p, engineRender.drawCall, animation);
		if (_phase == "idle" || _phase == "finish") return;
		_elapsed += p.frameMs;
		switch (_phase) {
			case "warm":
				if (_elapsed >= WARMUP) {
					_elapsed = 0;
					_recorder = new Recorder();
					_width = p.width;
					_height = p.height;
					if (_world.route != null) _world.route.progress = 0;
					_world.recycling = _world.config.kind == "cycle";
					_phase = "record";
				}
			case "record":
				if (p.width != _width || p.height != _height) {
					cancelLater("渲染尺寸发生变化，本项未写入基线。");
					return;
				}
				_recorder.sample(_world, p, engineRender.drawCall, animation);
				if (_world.route != null) _world.route.progress = _elapsed / (_seconds * 1000);
				if (_world.recycling ? _world.cycles >= 100 : _elapsed >= _seconds * 1000 && (_world.route == null || _world.route.phase == 9)) {
					_world.recycling = false;
					_elapsed = 0;
					_phase = "drain";
				}
			case "drain":
				_recorder.gpu(p);
				if (!p.gpuEnabled || !p.gpuSupported || _elapsed >= 300) {
					_phase = "finish";
					Browser.window.setTimeout(complete, 0);
				}
		}
	}

	private function complete():Void {
		if (_disposed || _phase != "finish") return;
		var p:RenderProfile3D = _world.scene.stats.profile;
		var actualSkin:String = _recorder.sawGpu ? (_recorder.sawCpu ? "mixed" : "gpu") : _recorder.sawCpu ? "cpu" : "none";
		var stats:RenderStats3D = _world.scene.stats;
		var caps:DeviceCapabilities3D = stats.device;
		var runtime:Dynamic = {
			actualSkin:actualSkin, multiTextureUsed:_recorder.sawMulti, hardwareInstances:_recorder.sawHardware, fallbackInstances:_recorder.sawFallback, usedIndices:_recorder.sawIndex,
			width:p.width, height:p.height, api:_api, renderer:_rendererName, depthBits:stats.depthBits, vao:p.vao,
			devicePixelRatio:Browser.window.devicePixelRatio, browser:Browser.navigator.userAgent, gpuTimer:p.gpuSupported,
			gpuTimerState:Std.string(stats.gpuTimerState), qualityRequested:Cases.quality(_world.config), lightsRequested:Cases.lights(_world.config),
			qualityEffective:Std.string(stats.effectiveQuality), effectiveShadows:stats.effectiveShadows,
			effectiveShadowSize:stats.effectiveShadowSize, effectiveLocalLights:stats.effectiveLocalLights, effectiveBloom:stats.effectiveBloom,
			skyRequested:Cases.sky(_world.config), skyMixRequested:Cases.mix(_world.config), cloudsRequested:Cases.clouds(_world.config),
			sunPreset:Cases.sunPreset(_world.config), moonPreset:Cases.moonPreset(_world.config),
			skyMode:stats.skyMode, skyBlend:stats.skyBlend, skyClouds:Std.string(stats.skyClouds), skyTextureReads:stats.skyTextureReads,
			skySun:stats.skySun, skyMoon:stats.skyMoon, skyWarning:stats.skyWarning,
			starsRequested:Cases.stars(_world.config), atmosphereRequested:Cases.atmosphere(_world.config),
			starDensityRequested:Cases.starDensity(_world.config), sunHeightRequested:Cases.sunHeight(_world.config),
			skyStars:stats.skyStars, skyAtmosphere:stats.skyAtmosphere,
			volumeRequested:Cases.volume(_world.config), cloudShadowRequested:Cases.cloudShadow(_world.config),
			volumeCoverageRequested:Cases.volumeCoverage(_world.config), skyVolume:stats.skyVolume,
			skyVolumeSteps:stats.skyVolumeSteps, skyVolumeReads:stats.skyVolumeReads,
			skyCloudShadow:stats.skyCloudShadow, skyCloudShadowReads:stats.skyCloudShadowReads,
			normalRequested:Cases.normal(_world.config), iblRequested:Cases.ibl(_world.config), probeRequested:Cases.probe(_world.config),
			normalScaleRequested:Cases.normalScale(_world.config), iblDiffuseRequested:Cases.iblDiffuse(_world.config),
			iblSpecularRequested:Cases.iblSpecular(_world.config), roughnessOffsetRequested:Cases.roughnessOffset(_world.config),
			normalRequestedMeshes:stats.normalRequestedMeshes, normalMappedMeshes:stats.normalMappedMeshes,
			normalTextureReads:stats.normalTextureReads, normalWarning:stats.normalWarning,
			iblActive:stats.iblActive, iblMode:stats.iblMode, iblProbeMeshes:stats.iblProbeMeshes, iblGlobalMeshes:stats.iblGlobalMeshes,
			iblAtlasWidth:stats.iblAtlasWidth, iblAtlasHeight:stats.iblAtlasHeight, iblAtlasBytes:stats.iblAtlasBytes,
			iblBakeSamples:stats.iblBakeSamples, iblDiffuseReads:stats.iblDiffuseReads, iblSpecularReads:stats.iblSpecularReads,
			iblWarning:stats.iblWarning,
			billboardInstances:stats.billboardInstances, decalInstances:stats.decalInstances, windInstances:stats.windInstances,
			viewCount:stats.viewCount, viewUpdates:stats.viewUpdates, viewDrawCalls:stats.viewDrawCalls,
			viewTriangles:stats.viewTriangles, postDrawCalls:stats.postDrawCalls, viewBytes:stats.viewBytes,
			viewWarning:stats.viewWarning, postWidth:stats.postWidth, postHeight:stats.postHeight,
			postFxaa:stats.postFxaa, postColor:stats.postColor, postDepthOfField:stats.postDepthOfField,
			toonRequested:Cases.toon(_world.config), rimRequested:Cases.rim(_world.config), outlineRequested:Cases.outline(_world.config),
			lightmapRequested:Cases.lightmap(_world.config), vertexColorRequested:Cases.vertexColor(_world.config), customRequested:Cases.custom(_world.config),
			toonBandsRequested:Cases.toonBands(_world.config), toonThresholdRequested:Cases.toonThreshold(_world.config),
			toonSoftnessRequested:Cases.toonSoftness(_world.config), rimStrengthRequested:Cases.rimStrength(_world.config),
			outlineWidthRequested:Cases.outlineWidth(_world.config), lightmapStrengthRequested:Cases.lightmapStrength(_world.config),
			customShiftRequested:Cases.customShift(_world.config),
			customRequestedMeshes:stats.customRequestedMeshes, customShadedMeshes:stats.customShadedMeshes, customWarning:stats.customWarning,
			toonMeshes:stats.toonMeshes, rimMeshes:stats.rimMeshes, vertexColorMeshes:stats.vertexColorMeshes, uv1Meshes:stats.uv1Meshes,
			lightmapRequestedMeshes:stats.lightmapRequestedMeshes, lightmapMeshes:stats.lightmapMeshes,
			lightmapTextureReads:stats.lightmapTextureReads, lightmapWarning:stats.lightmapWarning,
			outlineRequestedMeshes:stats.outlineRequestedMeshes, outlineDrawCalls:stats.outlineDrawCalls, outlineTriangles:stats.outlineTriangles,
			outlineWarning:stats.outlineWarning, extensionWarning:stats.extensionWarning,
			device:caps == null ? null : {
				textureSlots:caps.textureSlots, vertexUniformVectors:caps.vertexUniformVectors, maxTextureSize:caps.maxTextureSize,
				maxCubeMapSize:caps.maxCubeMapSize, maxRenderbufferSize:caps.maxRenderbufferSize, maxShadowSize:caps.maxShadowSize,
				maxVertexAttribs:caps.maxVertexAttribs, vao:caps.vao, instancing:caps.instancing, uintIndices:caps.uintIndices,
				multiTexture:caps.multiTexture, recommended:Std.string(caps.recommended), gpuTimerCompiled:caps.gpuTimerCompiled,
				gpuTimerSupported:caps.gpuTimerSupported, warning:caps.warning
			},
			warmupMs:WARMUP, duration:_world.config.kind == "cycle" ? "100轮" : _seconds + "秒"
		};
		var c:CaseConfig = _world.config;
		var signature:String = Json.stringify([c.kind,c.count,c.batch,c.skin,c.animation,c.shadow,c.lighting,c.bloom,c.gpuTimer,
			_width,_height,_api,_rendererName,runtime.devicePixelRatio,runtime.browser,p.vao,runtime.depthBits,p.gpuSupported,
			runtime.duration,_history.build.debug,actualSkin,_recorder.sawMulti,c.draw,c.chunk,c.indexed,_recorder.sawHardware,_recorder.sawFallback,_recorder.sawIndex]);
		if (c.spatial || c.lod || c.pose != "full" || c.perspective || c.sky != (c.lighting ? "gradient" : "off"))
			signature += Json.stringify([c.spatial,c.lod,c.pose,c.perspective,c.sky,c.yaw]);
		if (Cases.skyExtended(c)) {
			signature += Json.stringify(["sky61", Cases.sky(c), Cases.mix(c), Cases.clouds(c), Cases.sunPreset(c), Cases.moonPreset(c),
				stats.skyMode, stats.skyBlend, Std.string(stats.skyClouds), stats.skyTextureReads, stats.skySun, stats.skyMoon, stats.skyWarning != null]);
		}
		if (Cases.skyP2(c)) {
			signature += Json.stringify(["skyP2", Cases.stars(c), Cases.atmosphere(c), Cases.starDensity(c), Cases.sunHeight(c),
				stats.skyStars, stats.skyAtmosphere, stats.skyWarning != null]);
		}
		if (Cases.skyP3(c)) {
			signature += Json.stringify(["skyP3", Cases.volume(c), Cases.cloudShadow(c), Cases.volumeCoverage(c),
				stats.skyVolume, stats.skyVolumeSteps, stats.skyVolumeReads, stats.skyCloudShadow, stats.skyCloudShadowReads,
				stats.skyWarning != null]);
		}
		if (Cases.iblSuiteCase(c) || Cases.normal(c) || Cases.ibl(c) || Cases.probe(c) || Cases.normalScale(c) != 100
			|| Cases.iblDiffuse(c) != 100 || Cases.iblSpecular(c) != 100 || Cases.roughnessOffset(c) != 0) {
			signature += Json.stringify(["lighting62", Cases.normal(c), Cases.ibl(c), Cases.probe(c), Cases.normalScale(c),
				Cases.iblDiffuse(c), Cases.iblSpecular(c), Cases.roughnessOffset(c), stats.iblMode, stats.normalMappedMeshes > 0,
				stats.iblProbeMeshes > 0, stats.normalWarning != null, stats.iblWarning != null, stats.iblAtlasWidth, stats.iblBakeSamples]);
		}
		if (Cases.toonSuiteCase(c) || Cases.toon(c) || Cases.rim(c) || Cases.outline(c) || Cases.lightmap(c) || Cases.vertexColor(c) || Cases.custom(c)
			|| Cases.toonBands(c) != 2 || Cases.toonThreshold(c) != 35 || Cases.toonSoftness(c) != 8 || Cases.rimStrength(c) != 80
			|| Cases.outlineWidth(c) != 20 || Cases.lightmapStrength(c) != 100 || Cases.customShift(c) != 12) {
			signature += Json.stringify(["material63", Cases.toon(c), Cases.rim(c), Cases.outline(c), Cases.lightmap(c), Cases.vertexColor(c),
				Cases.custom(c), Cases.toonBands(c), Cases.toonThreshold(c), Cases.toonSoftness(c), Cases.rimStrength(c), Cases.outlineWidth(c),
				Cases.lightmapStrength(c), Cases.customShift(c), stats.customShadedMeshes > 0, stats.toonMeshes > 0, stats.rimMeshes > 0,
				stats.vertexColorMeshes > 0, stats.uv1Meshes > 0, stats.lightmapMeshes > 0, stats.outlineDrawCalls, stats.customWarning != null,
				stats.lightmapWarning != null, stats.outlineWarning != null, stats.extensionWarning != null]);
		}
		if (c.effects != null) {
			signature += Json.stringify(["effects65", c.effects, stats.billboardInstances, stats.decalInstances,
				stats.windInstances, stats.viewCount, stats.customShadedMeshes, stats.viewWarning != null, stats.extensionWarning != null]);
		}
		if (c.views != null) {
			// 刷新间隔可能使末帧提交次数为零，签名只使用稳定的配置与实际路径。
			signature += Json.stringify(["views64", c.views, stats.viewCount, stats.postWidth, stats.postHeight,
				stats.postFxaa, stats.postColor, stats.postDepthOfField, stats.postDrawCalls, stats.viewWarning != null]);
		}
		if (!Cases.skyExtended(c) && c.lighting && c.sky != null && c.sky != "off") {
			// 旧天空设置保持旧签名；实际模式未按请求生效或出现回退时附加实际信息，避免误比。
			var expectedMode:String = c.sky == "cube" ? "cube" : c.sky == "gradient" ? "gradient" : null;
			if (expectedMode != null && (stats.skyMode != expectedMode || stats.skyWarning != null))
				signature += Json.stringify(["skyActual", stats.skyMode, stats.skyTextureReads, stats.skyWarning != null]);
		}
		if (c.kind == "zones") signature += Json.stringify([c.regionMode,c.budget,c.hold]);
		var quality:String = Cases.quality(c);
		var requestedLights:Int = Cases.lights(c);
		var actualShadow:Bool = stats.effectiveShadows;
		var actualShadowSize:Int = stats.effectiveShadowSize;
		var actualLocal:Int = stats.effectiveLocalLights;
		var actualBloom:Bool = stats.effectiveBloom;
		if (quality != "default") {
			signature += Json.stringify([quality, runtime.qualityEffective, actualShadow, actualShadowSize, actualLocal, actualBloom, requestedLights]);
		} else if (requestedLights != 1) {
			signature += Json.stringify(["lights", requestedLights, actualShadow, actualShadowSize, actualLocal, actualBloom]);
		} else {
			// 默认档在设备能力足够且效果正常时保持旧签名；实际路径降级时附加实际结果，避免与正常基线误比。
			var baseLighting:Bool = c.lighting && c.kind != "particles" && c.kind != "empty";
			var requestedShadows:Bool = baseLighting && c.shadow > 0;
			var expectedShadowSize:Int = requestedShadows ? c.shadow : 0;
			var requestedLocal:Int = baseLighting ? requestedLights : 0;
			var requestedBloom:Bool = baseLighting && c.bloom;
			if (actualShadow != requestedShadows || actualShadowSize != expectedShadowSize || actualLocal != requestedLocal || actualBloom != requestedBloom)
				signature += Json.stringify(["actual", actualShadow, actualShadowSize, actualLocal, actualBloom]);
		}
		var result:Dynamic = _recorder.finish(_world, runtime, signature);
		_history.save(result);
		_index++;
		if (_index < _plan.length) {
			lock(true);
			prepare();
			return;
		}
		if (_world.config.kind == "cycle") {
			end('已完成 ${result.cycles} 轮，最后一次释放后剩余 ${Panel.mib(result.lastEmptyBytes)} MiB。');
		} else end('已保存 ${_plan.length} 项记录，可在下方查看或导出。');
	}

	private function cancelLater(reason:String):Void {
		_phase = "finish";
		Browser.window.setTimeout(function() interrupt(reason), 0);
	}

	private function interrupt(reason:String):Void {
		if (_world == null || _disposed) return;
		if (_phase != "idle") end(reason);
		resetWindow();
	}

	private function end(message:String):Void {
		_phase = "idle";
		_recorder = null;
		_world.recycling = false;
		if (_world.config != _config || _config.kind == "cycle") {
			choose(_config);
		} else if (_world.route != null) {
			_world.route.progress = 0;
			Panel.select("station").value = "0";
		}
		lock(false);
		Panel.text("status", message);
		Panel.el("progress").style.width = "0%";
	}

	private function lostContext(event:js.html.Event):Void {
		event.preventDefault();
		_lost = true;
		_phase = "idle";
		_recorder = null;
		if (_world != null) _world.recycling = false;
		lock(false);
		Panel.text("status", "上下文已丢失，本次采样中止。等待设备恢复…");
		var extension:Dynamic = _lossExtension;
		_lossExtension = null;
		if (extension != null) Browser.window.setTimeout(function() {
			if (!_disposed && _lost) extension.restoreContext();
		}, 600);
	}

	private function restoredContext(_:js.html.Event):Void {
		_lost = false;
		if (_world == null || _disposed) return;
		// 保留现有场景和节点，观察同一批 CPU 资产的设备重建。
		if (_world.config != _config) choose(_config);
		else resetWindow();
		lock(false);
		Panel.el("progress").style.width = "0%";
		Panel.text("status", "浏览器报告设备已恢复，请检查画面、遮罩与计数。");
	}

	private function visibility(_:js.html.Event):Void {
		if (_world == null || _lost) return;
		if (Browser.document.hidden) interrupt("页面切到后台，停止本项采样，已完成的记录保留。");
		else resetWindow();
	}

	private function progress():Void {
		var cycle:Bool = _world.config.kind == "cycle";
		var ratio:Float = _phase == "warm" ? 0 : _phase == "record" ? (cycle ? _world.cycles / 100 : _elapsed / (_seconds * 1000)) : 1;
		var state:String = _phase == "warm" ? "预热中" : _phase == "record" ? (cycle ? '循环 ${_world.cycles} / 100' : '采样 ${Panel.fmt(_elapsed/1000,1)} / ${_seconds} 秒') : "收集结果";
		Panel.text("status", '${_index + 1} / ${_plan.length} · ${Cases.label(_world.config)} · ${state}');
		Panel.el("progress").style.width = (100 * (_index + Math.min(1, ratio)) / _plan.length) + "%";
	}

	private function warn(value:String):Void {
		if (value == _lastWarning) return;
		_lastWarning = value;
		Panel.el("warning").hidden = value == null;
		Panel.text("warning", value ?? "");
	}

	private function paint():Void {
		if (_disposed || _lost || Browser.document.hidden) return;
		var error:String = _world.scene.stats.lastError;
		if (error != null && _phase != "idle") interrupt("渲染失败，本项未写入。");
		if (_phase != "idle" && RenderProfile3D.now() - _lastFrameAt > 10000) interrupt("长时间没有收到新帧，本项未写入。");
		var warning:String = _world.scene.stats.viewWarning ?? _world.scene.stats.effectWarning;
		if (_world.config.effects != null) warning = warning ?? _world.scene.stats.customWarning ?? _world.scene.stats.extensionWarning;
		warn(error ?? warning);
		if (_phase != "idle") progress();
		_panel.paint();
	}

	override public function dispose():Void {
		_disposed = true;
		Browser.window.clearInterval(_timer);
		Browser.document.removeEventListener("visibilitychange", visibility);
		if (_panel != null) _panel.dispose();
		if (_world != null) _world.dispose();
		if (_canvas != null) {
			_canvas.removeEventListener("webglcontextlost", lostContext);
			_canvas.removeEventListener("webglcontextrestored", restoredContext);
		}
		_assets.clean();
		super.dispose();
	}
}
