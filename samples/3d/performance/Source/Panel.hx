package;

import hx.render3d.DeviceCapabilities3D;
import hx.render3d.GpuTimerState3D;
import hx.render3d.RenderProfile3D;
import hx.render3d.RenderStats3D;
import js.Browser;
import js.html.CanvasElement;
import js.html.Element;
import js.html.InputElement;
import js.html.SelectElement;

/** DOM 与趋势图限频刷新，三维帧回调只写入固定长度的环形记录。 */
class Panel {
	private static inline var SIZE:Int = 120;
	private static inline var COLUMNS:Int = 18;
	private var _rows:Array<Array<Float>> = [for (_ in 0...SIZE) [for (_ in 0...COLUMNS) 0.0]];
	private var _next:Int = 0;
	private var _length:Int = 0;
	private var _chart:CanvasElement;
	private var _last:RenderStats3D;
	private var _case:CaseConfig;
	private var _ui:Int = 0;
	private var _created:Int = 0;
	private var _released:Int = 0;
	private var _reuploads:Int = 0;
	private var _evicted:Int = 0;
	private var _route:String = "";
	private var _budget:Float = -1;
	private var _lastGpu:Int = -1;
	private var _ms:Array<String> = ["更新 CPU","　其中动画","渲染 CPU","　队列与裁剪","　主场景提交","　阴影提交","　天空与特效","　状态保护","GPU 三维绘制"];

	public static inline function el(id:String):Element return Browser.document.getElementById(id);
	public static inline function input(id:String):InputElement return cast el(id);
	public static inline function select(id:String):SelectElement return cast el(id);
	public static function text(id:String, value:String):Void {
		var node:Element = el(id);
		if (node.textContent != value) node.textContent = value;
	}
	public static inline function fmt(value:Float, precision:Int = 2):String return js.Syntax.code("{0}.toFixed({1})", value, precision);
	public static inline function mib(bytes:Float):String return fmt(bytes / 1048576);
	public static function option(id:String, value:String, label:String):Void {
		var item:js.html.OptionElement = Browser.document.createOptionElement();
		item.value = value;
		item.textContent = label;
		select(id).appendChild(item);
	}

	public function new() {
		_chart = cast el("chart");
		for (i in 0...Cases.kinds.length) option("kind", Cases.kinds[i], Cases.names[i]);
		_ms.push("　资源回收与计量");
		_ms.push("　副相机与目标准备");
		_ms.push("　主后处理与视口合成");
		rows("timings", _ms);
		rows("draw", ["主场景 / 阴影","天空 / 粒子 / 泛光","合批节省 / 多纹理批次","网格程序 / 纹理绑定","二维绘制估计","阴影图","索引 / 实例绘制","静态批次","描边提交 / 三角形",
			"副视图 / 当帧刷新","副视图提交 / 三角形","后处理与视口合成","主画面离屏尺寸","FXAA / 调色 / 景深","视图与后处理 MiB","面片 / 风动 / 贴花"]);
		rows("nodes", ["可见 / 剔除网格","层级访问 / 矩阵更新","主场景 / 阴影三角形","GPU / CPU 蒙皮网格","透明网格 / 粒子","深度位 / VAO","驻留顶点","硬件 / 回退实例",
			"索引检测 / 跳过物件","索引重建 / 更新叶块","降档物件 / 减少三角形","姿态计算 / 复用 / 跳过"]);
		rows("buffers", ["顶点缓冲 / 纹理数量","顶点缓冲 MiB","纹理含多级贴图 MiB","效果目标 MiB","顶点上传 KiB/帧","纹理上传 KiB/帧","索引 / 实例 KiB","两类上传 B/帧"]);
		rows("qualityPanel", ["请求 / 实际档位","实际阴影 / 局部光","泛光 / 实例路径","GPU 计时状态","设备推荐档","纹理槽 / 顶点 uniform","纹理上限 / 阴影上限","VAO / 实例化 / 32 位索引","能力探测","天空模式 / 混合 / 云档","背景采样 / 日月 / 降级","实际星空 / 大气档","体积云请求 / 实际","积分步数 / 采样上限","云影请求 / 实际","法线请求 / 实际网格","法线读取 / 降级","IBL 请求 / 实际路径","IBL 全局 / 探针网格","IBL 图集尺寸 / 字节","预滤参数 / 读取预算","IBL 降级","Toon / 边缘光网格","顶点色 / UV1 网格","Lightmap 请求 / 实际网格","Lightmap 读取 / 降级","自定义请求 / 实际网格","自定义 / 扩展降级","描边请求 / 实际 draw","描边三角形 / 降级"]);
		scaleView();
		Browser.window.addEventListener("resize", onResize);
	}

	private function onResize(_:js.html.Event):Void {
		scaleView();
	}

	public function dispose():Void {
		Browser.window.removeEventListener("resize", onResize);
	}

	private function scaleView():Void {
		el("stage").style.transform = "scale(" + el("surface").clientWidth / 960 + ")";
	}

	private function rows(id:String, names:Array<String>):Void {
		for (i in 0...names.length) {
			var row:Element = Browser.document.createDivElement();
			row.className = "row";
			row.textContent = names[i];
			var number:Element = Browser.document.createElement("b");
			number.id = id + i;
			number.textContent = "—";
			row.appendChild(number);
			el(id).appendChild(row);
		}
	}

	public function reset(config:CaseConfig):Void {
		_next = _length = 0;
		_last = null;
		_lastGpu = -1;
		_created = _released = _reuploads = _evicted = 0;
		_budget = config.budget;
		_case = config;
		_route = "";
		text("caseName", Cases.label(config));
	}

	public function resourceEvents(world:BenchmarkWorld, p:RenderProfile3D):Void {
		var s:RenderStats3D = world.scene.stats;
		_created += p.createdResources;
		_released += p.releasedResources;
		_reuploads += p.reuploads;
		_evicted += s.evictions;
		_route = world.route == null ? "" : RegionRoute.labels[world.route.phase];
	}

	public function push(world:BenchmarkWorld, p:RenderProfile3D, ui:Int, animation:Float):Void {
		_last = world.scene.stats;
		_case = world.config;
		_ui = ui;
		var row:Array<Float> = _rows[_next];
		row[0] = p.frameMs;
		row[1] = p.updateMs;
		row[2] = animation;
		row[3] = p.renderMs;
		row[4] = p.queueMs;
		row[5] = p.mainMs;
		row[6] = p.shadowMs;
		row[7] = p.effectsMs;
		row[8] = p.stateMs;
		row[9] = -1;
		row[10] = p.vertexUploadBytes;
		row[11] = p.textureUploadBytes;
		row[12] = p.indexUploadBytes;
		row[13] = p.instanceUploadBytes;
		row[14] = p.stateQueries;
		row[15] = p.residencyMs;
		row[16] = p.viewMs;
		row[17] = p.postMs;
		if (p.gpuFrame >= 0 && p.frame - p.gpuFrame <= _length && p.frame - p.gpuFrame < SIZE) {
			_rows[(_next + SIZE - (p.frame - p.gpuFrame)) % SIZE][9] = p.gpuMs;
			_lastGpu = p.gpuFrame;
		}
		_next = (_next + 1) % SIZE;
		if (_length < SIZE) _length++;
	}

	public function paint():Void {
		if (_last == null || _length == 0) return;
		var s:RenderStats3D = _last;
		var p:RenderProfile3D = s.profile;
		var sum:Array<Float> = [for (_ in 0...COLUMNS) 0.0];
		var times:Array<Float> = [];
		var samples:Int = 0;
		for (i in 0..._length) {
			var row:Array<Float> = _rows[i];
			times.push(row[0]);
			for (k in 0...COLUMNS) if (row[k] >= 0) sum[k] += row[k];
			if (row[9] >= 0) samples++;
		}
		times.sort(function(a:Float,b:Float):Int return a < b ? -1 : a > b ? 1 : 0);
		text("tail", 'P95  ${fmt(times[Math.ceil(_length * 0.95) - 1])} ms   ·   P99  ${fmt(times[Math.ceil(_length * 0.99) - 1])} ms');
		text("fps", sum[0] > 0 ? fmt(1000 * _length / sum[0], 1) : "—");
		text("frame", fmt(sum[0] / _length));
		text("calls", Std.string(s.drawCalls));
		text("memory", mib(Recorder.memory(p, s)));
		text("resolution", p.width + " × " + p.height);
		for (i in 0...8) text("timings" + i, fmt(sum[i + 1] / _length));
		var timerState:GpuTimerState3D = s.gpuTimerState;
		text("timings8", timerState == UNCOMPILED ? "未编译" : timerState == UNAVAILABLE ? "不可用" : timerState == DISABLED ? "已关闭" :
			samples > 0 && _lastGpu >= 0 ? fmt(sum[9] / samples) : "等待结果");
		text("draw0", s.mainDrawCalls + " / " + s.shadowDrawCalls);
		text("draw1", s.skyDrawCalls + " / " + s.particleDrawCalls + " / " + s.bloomDrawCalls);
		text("draw2", s.savedDrawCalls + " / " + s.multiTextureBatches);
		text("draw3", p.programBinds + " / " + p.textureBinds);
		text("draw4", Std.string(_ui));
		text("draw5", p.shadowSize == 0 ? "未启用" : p.shadowSize + (s.shadowCached ? " · 复用" : " · 更新"));
		text("draw6", s.indexedDrawCalls + " / " + s.instancedDrawCalls);
		text("draw7", Std.string(s.staticBatches));
		text("draw8", s.outlineDrawCalls + " / " + s.outlineTriangles);
		text("draw9", s.viewCount + " / " + s.viewUpdates);
		text("draw10", s.viewDrawCalls + " / " + s.viewTriangles);
		text("draw11", Std.string(s.postDrawCalls));
		text("draw12", s.postWidth > 0 ? s.postWidth + " × " + s.postHeight : "直绘");
		text("draw13", (s.postFxaa ? "开" : "关") + " / " + (s.postColor ? "开" : "关") + " / " + (s.postDepthOfField ? "开" : "关"));
		text("draw14", mib(s.viewBytes));
		text("draw15", s.billboardInstances + " / " + s.windInstances + " / " + s.decalInstances);
		text("path", s.fallbackInstances > 0 ? "逐实例回退" : s.instancedDrawCalls > 0 ? 'GPU 实例 × ${s.hardwareInstances}' :
			s.staticBatches > 0 ? '静态合批 × ${s.staticBatches}' : s.indexedDrawCalls > 0 ? "索引绘制" : "");
		text("nodes0", s.visibleMeshes + " / " + s.culledMeshes);
		text("nodes1", p.visitedNodes + " / " + p.worldUpdates);
		text("nodes2", s.triangles + " / " + p.shadowTriangles);
		text("nodes3", s.gpuSkinnedMeshes + " / " + s.cpuSkinnedMeshes);
		text("nodes4", s.transparentMeshes + " / " + p.particles);
		text("nodes5", s.depthBits + " / " + (p.vao ? "启用" : "回退"));
		text("nodes6", Std.string(p.residentVertices));
		text("nodes7", s.hardwareInstances + " / " + s.fallbackInstances);
		text("nodes8", p.spatialTests + " / " + p.spatialSkipped);
		text("nodes9", p.spatialBuilds + " / " + p.spatialRefits);
		text("nodes10", s.lodMeshes + " / " + s.lodSavedTriangles);
		text("nodes11", p.poseUpdates + " / " + p.poseReuses + " / " + p.poseSkipped);
		text("buffers0", s.vertexBuffers + " / " + s.textures);
		text("buffers1", mib(p.vertexBytes));
		text("buffers2", mib(p.textureBytes));
		text("buffers3", mib(s.targetBytes));
		text("buffers4", fmt(sum[10] / _length / 1024));
		text("buffers5", fmt(sum[11] / _length / 1024));
		text("buffers6", fmt(p.indexBytes / 1024) + " / " + fmt(p.instanceBytes / 1024));
		text("buffers7", fmt(sum[12] / _length,1) + " / " + fmt(sum[13] / _length,1));
		text("timings9", fmt(sum[15] / _length));
		text("timings10", fmt(sum[16] / _length));
		text("timings11", fmt(sum[17] / _length));
		text("queries", fmt(sum[14] / _length, 1));
		text("qualityPanel0", tierName(s.requestedQuality) + " → " + tierName(s.effectiveQuality));
		text("qualityPanel1", (s.effectiveShadows ? s.effectiveShadowSize + " px" : "关闭") + " / " + s.effectiveLocalLights);
		var instances:String = s.fallbackInstances > 0 ? "回退 " + s.fallbackInstances : s.hardwareInstances > 0 ? "硬件 " + s.hardwareInstances : "未使用";
		text("qualityPanel2", (s.effectiveBloom ? "开启" : "关闭") + " / " + instances);
		text("qualityPanel3", timerName(timerState));
		var d:DeviceCapabilities3D = s.device;
		if (d == null) {
			for (i in 4...9) text("qualityPanel" + i, "—");
		} else {
			text("qualityPanel4", tierName(d.recommended));
			text("qualityPanel5", d.textureSlots + " / " + d.vertexUniformVectors);
			text("qualityPanel6", d.maxTextureSize + " / " + d.maxShadowSize);
			text("qualityPanel7", (d.vao ? "有" : "无") + " / " + (d.instancing ? "有" : "无") + " / " + (d.uintIndices ? "有" : "无"));
			text("qualityPanel8", d.warning ?? "完整");
		}
		var skyMode:String = s.skyMode == null ? "无" : skyModeName(s.skyMode);
		text("qualityPanel9", skyMode + " / " + (s.skyBlend > 0 ? fmt(s.skyBlend, 2) : "单层") + " / 云 " + cloudName(Std.string(s.skyClouds)));
		text("qualityPanel10", (s.skyMode == null ? "—" : s.skyTextureReads + " 次/像素（估算）") + " / " + (s.skySun ? "日" : "无日") + (s.skyMoon ? "月" : "无月")
			+ (s.skyWarning != null ? " · " + s.skyWarning : ""));
		if (s.skyMode == null || _case == null) text("qualityPanel11", "—");
		else text("qualityPanel11", "星 " + (Cases.stars(_case) ? "开" : "关") + "→" + featureName(s.skyStars)
			+ " / 大气 " + (Cases.atmosphere(_case) ? "开" : "关") + "→" + featureName(s.skyAtmosphere));
		if (s.skyMode == null || _case == null) {
			for (i in 12...15) text("qualityPanel" + i, "—");
		} else {
			text("qualityPanel12", featureName(Cases.volume(_case)) + " → " + featureName(s.skyVolume));
			text("qualityPanel13", s.skyVolumeSteps + " 步 / " + s.skyVolumeReads + " 次");
			text("qualityPanel14", (Cases.cloudShadow(_case) ? "开" : "关") + " → "
				+ (s.skyCloudShadow ? "开 · " + s.skyCloudShadowReads + " 次采样" : "关"));
		}
		text("qualityPanel15", s.normalRequestedMeshes + " / " + s.normalMappedMeshes);
		text("qualityPanel16", (s.normalTextureReads > 0 ? "1 次/像素" : "0 次") + (s.normalWarning != null ? " · " + s.normalWarning : ""));
		text("qualityPanel17", ((s.iblRequested || (_case != null && (Cases.ibl(_case) || Cases.probe(_case)))) ? "开" : "关") + " → " + iblModeName(s.iblMode));
		text("qualityPanel18", s.iblGlobalMeshes + " / " + s.iblProbeMeshes);
		text("qualityPanel19", (s.iblAtlasWidth > 0 ? s.iblAtlasWidth + "×" + s.iblAtlasHeight : "—") + " / " + fmt(s.iblAtlasBytes / 1024, 1) + " KiB");
		text("qualityPanel20", s.iblBakeSamples + " / 漫射 " + s.iblDiffuseReads + " · 镜面 " + s.iblSpecularReads);
		text("qualityPanel21", s.iblWarning ?? "正常");
		text("qualityPanel22", s.toonMeshes + " / " + s.rimMeshes);
		text("qualityPanel23", s.vertexColorMeshes + " / " + s.uv1Meshes);
		text("qualityPanel24", s.lightmapRequestedMeshes + " / " + s.lightmapMeshes);
		text("qualityPanel25", (s.lightmapTextureReads > 0 ? "1 次/像素" : "0 次") + (s.lightmapWarning != null ? " · " + s.lightmapWarning : ""));
		text("qualityPanel26", s.customRequestedMeshes + " / " + s.customShadedMeshes);
		text("qualityPanel27", s.customWarning ?? s.extensionWarning ?? "正常");
		text("qualityPanel28", s.outlineRequestedMeshes + " / " + s.outlineDrawCalls);
		text("qualityPanel29", s.outlineTriangles + " 三角形" + (s.outlineWarning != null ? " · " + s.outlineWarning : ""));
		text("routeStage", _route + (_budget < 0 ? " · 原有策略" : " · 预算 " + _budget + " MiB"));
		text("activeBytes", mib(s.activeBytes) + " MiB");
		text("idleBytes", mib(s.idleBytes) + " MiB");
		text("excess", _budget < 0 ? "—" : mib(s.overBudgetBytes) + " MiB");
		text("churn", _created + " / " + _released);
		text("evictions", (p.reuploadTracking ? Std.string(_reuploads) : "—") + " / " + _evicted);
		var total:Float = Math.max(1, Math.max(_budget * 1048576, s.activeBytes + s.idleBytes));
		el("busyBar").style.width = (100 * s.activeBytes / total) + "%";
		el("idleBar").style.width = (100 * s.idleBytes / total) + "%";
		plot(times[times.length - 1]);
	}

	private static function tierName(value:String):String {
		return switch (value) {
			case "auto": "自动 auto";
			case "low": "低 low";
			case "medium": "中 medium";
			case "high": "高 high";
			default: "默认 default";
		};
	}

	private static function skyModeName(value:String):String {
		return switch (value) {
			case "gradient": "渐变";
			case "procedural": "程序化";
			case "cube": "六面";
			case "panorama": "全景";
			case "cubeBlend": "双六面混合";
			case "panoramaBlend": "双全景混合";
			default: value;
		};
	}

	private static function featureName(value:String):String {
		return switch (value) {
			case "low": "低";
			case "high": "高";
			case "off": "关";
			default: "—";
		};
	}

	private static function iblModeName(value:String):String {
		return switch (value) {
			case "global": "全局 IBL";
			case "probe": "局部探针";
			case "mixed": "全局 + 探针";
			default: "关闭";
		};
	}

	private static function cloudName(value:String):String {
		return switch (value) {
			case "low": "低";
			case "high": "高";
			default: "关";
		};
	}

	private static function timerName(value:GpuTimerState3D):String {
		return switch (value) {
			case UNCOMPILED: "未编译";
			case UNAVAILABLE: "不可用";
			case DISABLED: "已关闭";
			case AVAILABLE: "可用";
		};
	}

	private function plot(peak:Float):Void {
		var w:Int = _chart.clientWidth, h:Int = _chart.clientHeight;
		if (w <= 50 || h <= 35) return;
		var ratio:Float = Math.min(2, Browser.window.devicePixelRatio);
		if (_chart.width != Std.int(w * ratio) || _chart.height != Std.int(h * ratio)) {
			_chart.width = Std.int(w * ratio);
			_chart.height = Std.int(h * ratio);
		}
		var ctx:js.html.CanvasRenderingContext2D = _chart.getContext2d();
		ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
		ctx.clearRect(0, 0, w, h);
		ctx.font = "11px monospace";
		var high:Float = Math.max(33.333, Math.ceil(peak / 16.667) * 16.667);
		for (i in 0...5) {
			var y:Float = 9 + (h - 20) * i / 4;
			ctx.fillStyle = "#849aae";
			ctx.fillText(fmt(high * (4 - i) / 4, 1), 0, y + 4);
			ctx.strokeStyle = "#27374a";
			ctx.beginPath();
			ctx.moveTo(46, y);
			ctx.lineTo(w, y);
			ctx.stroke();
		}
		for (key in [0,3,9]) {
			ctx.strokeStyle = key == 0 ? "#62e2c5" : key == 3 ? "#8bafff" : "#ffc389";
			ctx.lineWidth = 1.7;
			ctx.beginPath();
			for (i in 0..._length) {
				var value:Float = _rows[(_next + SIZE - _length + i) % SIZE][key];
				if (value < 0) continue;
				var x:Float = w - (w - 46) * (_length - i - 1) / (SIZE - 1);
				var y:Float = h - 11 - (h - 20) * Math.min(1, value / high);
				ctx.lineTo(x, y);
			}
			ctx.stroke();
		}
	}
}
