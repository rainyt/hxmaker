package;

import haxe.Json;
import js.Browser;
import js.html.Blob;
import js.html.URL;

/** 本机只保存最近 30 组。导出包含当前会话中仍保留的逐秒记录。 */
class Baselines {
	private static inline var KEY:String = "hxmaker.3d.lab.v1";
	private var _records:Array<Dynamic> = [];
	public var build(default, null):Dynamic = BuildInfo.metadata();

	public function new() {
		Panel.text("build", 'hxmaker ${build.core}  /  OpenFL 后端 ${build.backend}  ·  ${build.debug ? "调试构建" : "发布构建"}');
		try {
			var raw:String = Browser.window.localStorage.getItem(KEY);
			if (raw != null) {
				var data:Dynamic = Json.parse(raw);
				if (Std.isOfType(data, Array)) {
					var entries:Array<Dynamic> = data;
					for (entry in entries) if (entry != null && entry.config != null && entry.frameMs != null && entry.renderMs != null && entry.runtime != null
						&& Cases.kinds.indexOf(entry.config.kind) >= 0 && entry.signature != null) _records.push(entry);
				}
			}
		} catch (_:Dynamic) {}
		Panel.el("export").onclick = function(_) download();
		refresh();
	}

	public function save(result:Dynamic):Void {
		result.build = build;
		for (old in _records) {
			if (old.signature == result.signature && old.warning == null && result.warning == null && old.frameMs.p95 > 0) {
				result.reference = old.started;
				result.delta = 100 * (result.frameMs.p95 / old.frameMs.p95 - 1);
				break;
			}
		}
		_records.unshift(result);
		if (_records.length > 30) _records.pop();
		try {
			Browser.window.localStorage.setItem(KEY, Json.stringify(_records));
		} catch (_:Dynamic) {
			Panel.text("historyInfo", "本机存储不可用，请在关闭前导出");
		}
		refresh();
	}

	private function refresh():Void {
		Panel.input("export").disabled = _records.length == 0;
		Panel.el("empty").hidden = _records.length != 0;
		var body:js.html.Element = Panel.el("history");
		body.textContent = "";
		for (r in _records) {
			var row:js.html.Element = Browser.document.createElement("tr");
			var c:CaseConfig = r.config;
			var detail:String = Cases.label(c);
			if (c.kind == "zones") {
				detail += c.regionMode == "hide" ? " · 隐藏" : c.regionMode == "detach" ? " · 重挂" : " · 移动";
				detail += c.budget < 0 ? " · 原策略" : ' · ${c.budget} MiB';
			}
			if (Cases.actor(c.kind)) detail += " · " + (c.batch == "multi" ? "多纹理" : c.batch == "off" ? "无合批" : "同材质") + " · " + Std.string(r.runtime.actualSkin ?? c.skin).toUpperCase();
			if (c.draw != null) {
				if (Cases.repeated(c.kind)) {
					detail += c.draw == "static" ? " · 静态" : c.draw == "instance" ? (r.runtime.fallbackInstances ? " · 实例回退" : " · GPU 实例") : " · 逐个";
					if (c.chunk > 0) detail += ' · ${c.chunk} 格';
				}
				if (c.kind != "particles" && c.kind != "empty") detail += c.indexed ? " · 索引" : " · 展开";
			}
			if (c.lighting) detail += c.shadow > 0 ? ' · 请求阴影 ${c.shadow}' : " · 请求光照";
			if (c.kind == "sky") detail += ' · 材质球 × ${c.count}';
			if (c.perspective) detail += " · 透视";
			if (c.lighting && c.sky != null) {
				var skyMode:String = Cases.sky(c);
				detail += skyMode == "cube" ? ' · 天空盒 ${c.yaw}°' : skyMode == "procedural" ? ' · 程序化天空 ${c.yaw}°'
					: skyMode == "blend" ? ' · 双六面 ${Cases.mix(c)}%' : skyMode == "night" ? ' · 夜空 ${c.yaw}°'
					: skyMode == "sunset" ? ' · 日落 ${c.yaw}°' : skyMode == "day" ? ' · 白天 ${c.yaw}°'
					: skyMode == "gradient" ? " · 渐变" : " · 无天空";
				if (skyMode != "off") {
					if (Cases.sunPreset(c) != "off") detail += " · 请求日 " + Cases.sunPreset(c);
					if (Cases.moonPreset(c) != "off") detail += " · 请求月 " + Cases.moonPreset(c);
					if (Cases.clouds(c) != "off") detail += " · 请求云 " + Cases.clouds(c);
					if (Cases.skyP2(c)) {
						if (Cases.stars(c)) detail += " · 请求星空";
						if (Cases.atmosphere(c)) detail += " · 请求大气";
						if (Cases.starDensity(c) != 55) detail += " · 星密度 " + Cases.starDensity(c) + "%";
						if (Cases.sunHeight(c) != SampleSky.NO_SUN_HEIGHT) detail += " · 太阳高度 " + Cases.sunHeight(c) + "°";
					}
					if (Cases.skyP3(c)) {
						if (Cases.volume(c) != "off") detail += " · 请求体积云 " + Cases.volume(c);
						if (Cases.cloudShadow(c)) detail += " · 请求云影";
						if (Cases.volumeCoverage(c) != 55) detail += " · 云覆盖 " + Cases.volumeCoverage(c) + "%";
					}
				}
			}
			if (c.kind == "ibl" || Cases.normal(c) || Cases.ibl(c) || Cases.probe(c)) {
				detail += " · 法线 " + (Cases.normal(c) ? "开" : "关") + "/" + Cases.normalScale(c) + "%"
					+ " · IBL " + (Cases.ibl(c) ? "开" : "关") + "/" + Cases.iblDiffuse(c) + "%/" + Cases.iblSpecular(c) + "%"
					+ " · 探针 " + (Cases.probe(c) ? "开" : "关") + " · 粗糙偏移 " + Cases.roughnessOffset(c) + "%";
			}
			if ((c.kind == "ibl" || Cases.normal(c) || Cases.ibl(c) || Cases.probe(c))
				&& Reflect.hasField(r.runtime, "iblMode") && r.runtime.iblMode != null) {
				detail += " · 实际法线 " + Std.string(r.runtime.normalMappedMeshes ?? 0) + "/" + Std.string(r.runtime.normalRequestedMeshes ?? 0)
					+ " · 实际 IBL " + r.runtime.iblMode;
				if (Reflect.hasField(r.runtime, "normalWarning") && r.runtime.normalWarning != null)
					detail += " · 法线降级：" + r.runtime.normalWarning;
				if (Reflect.hasField(r.runtime, "iblWarning") && r.runtime.iblWarning != null)
					detail += " · IBL 降级：" + r.runtime.iblWarning;
			}
			if (c.kind == "toon" || Cases.toon(c) || Cases.rim(c) || Cases.outline(c) || Cases.lightmap(c) || Cases.vertexColor(c) || Cases.custom(c)) {
				detail += " · Toon/边缘/描边/Lightmap/顶点色/自定义 "
					+ (Cases.toon(c) ? "开" : "关") + "/" + (Cases.rim(c) ? "开" : "关") + "/" + (Cases.outline(c) ? "开" : "关")
					+ "/" + (Cases.lightmap(c) ? "开" : "关") + "/" + (Cases.vertexColor(c) ? "开" : "关") + "/" + (Cases.custom(c) ? "开" : "关");
			}
			if ((c.kind == "toon" || Cases.toon(c) || Cases.rim(c) || Cases.outline(c) || Cases.lightmap(c) || Cases.vertexColor(c) || Cases.custom(c))
				&& Reflect.hasField(r.runtime, "outlineDrawCalls") && r.runtime.outlineDrawCalls != null) {
				detail += " · 实际 Toon " + Std.string(r.runtime.toonMeshes ?? 0) + " · 描边 " + Std.string(r.runtime.outlineDrawCalls ?? 0) + " 次/"
					+ Std.string(r.runtime.outlineTriangles ?? 0) + " 三角形";
				if (Reflect.hasField(r.runtime, "customWarning") && r.runtime.customWarning != null)
					detail += " · 自定义降级：" + r.runtime.customWarning;
				if (Reflect.hasField(r.runtime, "lightmapWarning") && r.runtime.lightmapWarning != null)
					detail += " · Lightmap 降级：" + r.runtime.lightmapWarning;
				if (Reflect.hasField(r.runtime, "outlineWarning") && r.runtime.outlineWarning != null)
					detail += " · 描边降级：" + r.runtime.outlineWarning;
			}
			if (c.effects != null && r.runtime.billboardInstances != null) {
				detail += " · 面片 " + r.runtime.billboardInstances + " · 风动 " + r.runtime.windInstances
					+ " · 贴花 " + r.runtime.decalInstances + " · 反射视图 " + r.runtime.viewCount;
			}
			if (c.views != null && r.runtime.viewCount != null) {
				detail += " · 副相机 " + r.runtime.viewCount + " 路";
				if (r.runtime.viewCount > 0) detail += " × " + c.views.width + " px";
				detail += r.runtime.postWidth > 0 ? " · 主画面 " + r.runtime.postWidth + "×" + r.runtime.postHeight : " · 直绘";
				detail += " · 合成 " + r.runtime.postDrawCalls + " 次 · 额外目标 " + Panel.mib(r.runtime.viewBytes) + " MiB";
				if (r.runtime.viewWarning != null) detail += " · " + r.runtime.viewWarning;
			}
			if (c.spatial) detail += " · 空间索引";
			if (c.lod) detail += " · 几何 LOD";
			if (c.pose == "lod") detail += " · 动画降频";
			if (c.pose == "sync") detail += " · 同步独立";
			if (c.pose == "shared") detail += " · 姿态复用";
			if (c.bloom) detail += " · 请求泛光";
			if (Reflect.hasField(r.runtime, "qualityEffective") && r.runtime.qualityEffective != null) {
				detail += " · 实际档 " + r.runtime.qualityEffective;
				if (Reflect.hasField(r.runtime, "effectiveShadowSize") && r.runtime.effectiveShadowSize != null) {
					var hasShadows:Bool = Reflect.hasField(r.runtime, "effectiveShadows") && r.runtime.effectiveShadows == true;
					detail += hasShadows ? " · 实际阴影 " + r.runtime.effectiveShadowSize : " · 实际无阴影";
				}
				if (Reflect.hasField(r.runtime, "effectiveLocalLights") && r.runtime.effectiveLocalLights != null)
					detail += " · 实际局部光 " + r.runtime.effectiveLocalLights;
				if (Reflect.hasField(r.runtime, "effectiveBloom") && r.runtime.effectiveBloom != null)
					detail += r.runtime.effectiveBloom ? " · 实际泛光" : " · 实际无泛光";
			}
			if (Reflect.hasField(r.runtime, "skyMode") && r.runtime.skyMode != null) {
				detail += " · 实际天空 " + r.runtime.skyMode;
				if (Reflect.hasField(r.runtime, "skyBlend") && r.runtime.skyBlend != null && r.runtime.skyBlend > 0)
					detail += " 混合 " + Panel.fmt(r.runtime.skyBlend, 2);
				if (Reflect.hasField(r.runtime, "skyClouds") && r.runtime.skyClouds != null)
					detail += " · 实际云 " + r.runtime.skyClouds;
				if (Reflect.hasField(r.runtime, "skyTextureReads") && r.runtime.skyTextureReads != null)
					detail += " · 采样估算 " + r.runtime.skyTextureReads + "/像素";
				if (Reflect.hasField(r.runtime, "skySun") && r.runtime.skySun == true) detail += " · 日";
				if (Reflect.hasField(r.runtime, "skyMoon") && r.runtime.skyMoon == true) detail += " · 月";
				if (Reflect.hasField(r.runtime, "skyWarning") && r.runtime.skyWarning != null)
					detail += " · 天空降级：" + r.runtime.skyWarning;
				if (Reflect.hasField(r.runtime, "skyStars") && r.runtime.skyStars != null) {
					detail += " · 实际星空 " + r.runtime.skyStars;
					if (Reflect.hasField(r.runtime, "skyAtmosphere") && r.runtime.skyAtmosphere != null)
						detail += " · 实际大气 " + r.runtime.skyAtmosphere;
				}
				if (Reflect.hasField(r.runtime, "skyVolume") && r.runtime.skyVolume != null) {
					detail += " · 实际体积云 " + r.runtime.skyVolume;
					if (Reflect.hasField(r.runtime, "skyVolumeSteps") && r.runtime.skyVolumeSteps != null)
						detail += " " + r.runtime.skyVolumeSteps + " 步，最多 " + Std.string(r.runtime.skyVolumeReads) + " 次采样";
					if (Reflect.hasField(r.runtime, "skyCloudShadow") && r.runtime.skyCloudShadow == true)
						detail += " · 云影开/" + Std.string(r.runtime.skyCloudShadowReads) + " 读";
					else detail += " · 云影关";
				}
			}
			if (!c.animation && Cases.actor(c.kind)) detail += " · 静止";
			detail += " · " + r.runtime.duration;
			if (r.warning != null) detail += " · 降级";
			var fields:Array<String> = [r.started, detail, Std.string(r.frames), Panel.fmt(r.fps,1), Panel.fmt(r.frameMs.p95) + " ms",
				Panel.fmt(r.renderMs.mean) + " ms", r.gpuMs == null ? "—" : Panel.fmt(r.gpuMs.mean) + " ms",
				Panel.mib(r.peakBytes) + " MiB",
				r.residency == null ? "—" : (r.residency.reuploads == null ? "—" : Std.string(r.residency.reuploads)) + " / " + r.residency.evictions,
				r.delta == null ? "—" : (r.delta > 0 ? "+" : "") + Panel.fmt(r.delta,1) + "%"];
			for (field in fields) {
				var cell:js.html.Element = Browser.document.createElement("td");
				cell.textContent = field;
				row.appendChild(cell);
			}
			row.title = Json.stringify({build:r.build, config:c, warning:r.warning, reference:r.reference});
			body.appendChild(row);
		}
	}

	private function download():Void {
		var content:String = Json.stringify({schema:"hxmaker-3d-profile-v1", exported:Date.now().toString(), records:_records}, null, "  ");
		var url:String = URL.createObjectURL(new Blob([content], {type:"application/json"}));
		var a:js.html.AnchorElement = Browser.document.createAnchorElement();
		a.href = url;
		a.download = "hxmaker-3d-" + Date.now().toString().split(":").join("-").split(" ").join("-") + ".json";
		a.click();
		Browser.window.setTimeout(function() URL.revokeObjectURL(url), 1000);
	}
}
