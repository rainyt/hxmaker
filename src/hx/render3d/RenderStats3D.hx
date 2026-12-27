package hx.render3d;

import hx.light.CloudQuality3D;
import hx.render3d.QualityTier3D;
import hx.render3d.GpuTimerState3D;

/** 最近一次主场景提交的统计，独立于二维批次统计。 */
class RenderStats3D {
	#if hxmaker_3d_profile
	public var profile(default, null):RenderProfile3D = new RenderProfile3D();
	#end

	public var frames(default, null):Int = 0;
	/** 主画面实际提交的相机面片、贴花及启用风动的面片实例，其中风动为面片的子集。 */
	public var billboardInstances(default, null):Int = 0;
	public var decalInstances(default, null):Int = 0;
	public var windInstances(default, null):Int = 0;

	@:noCompletion public inline function recordScenery(cards:Int, decals:Int, wind:Int):Void {
		billboardInstances = cards;
		decalInstances = decals;
		windInstances = wind;
	}

	/** 副视图数量、当帧刷新数、几何与天空提交数。三角形包含副视图描边，不含全屏三角形。 */
	public var viewCount(default, null):Int = 0;
	public var viewUpdates(default, null):Int = 0;
	public var viewDrawCalls(default, null):Int = 0;
	public var viewTriangles(default, null):Int = 0;
	/** 主后处理和视口合成的总提交数。主画面直绘时后处理尺寸为零。 */
	public var postDrawCalls(default, null):Int = 0;
	public var postWidth(default, null):Int = 0;
	public var postHeight(default, null):Int = 0;
	public var postFxaa(default, null):Bool = false;
	public var postColor(default, null):Bool = false;
	public var postDepthOfField(default, null):Bool = false;
	/** 含副视图和主后处理的颜色、深度目标，已计入 targetBytes。 */
	public var viewBytes(default, null):Float = 0;
	public var viewWarning(default, null):String;

	@:noCompletion public function recordViews(count:Int, updates:Int, draws:Int, faces:Int, post:Int, bytes:Float, warning:String,
			width:Int, height:Int, fxaa:Bool, color:Bool, depth:Bool):Void {
		viewCount = count;
		viewUpdates = updates;
		viewDrawCalls = draws;
		viewTriangles = faces;
		postDrawCalls = post;
		viewBytes = bytes;
		viewWarning = warning;
		postWidth = width;
		postHeight = height;
		postFxaa = fxaa;
		postColor = color;
		postDepthOfField = depth;
	}

	/** 含主网格、阴影、天空、副视图和后处理，排除二维 UI。 */
	public var drawCalls(default, null):Int = 0;
	public var mainDrawCalls(default, null):Int = 0;
	public var shadowDrawCalls(default, null):Int = 0;
	public var skyDrawCalls(default, null):Int = 0;
	public var particleDrawCalls(default, null):Int = 0;
	public var bloomDrawCalls(default, null):Int = 0;
	public var shadowCached(default, null):Bool = false;
	public var targetBytes(default, null):Int = 0;
	public var effectWarning(default, null):String;

	/** 启用预算或性能统计后提供，按逻辑资源计数，几何顶点与索引视为同一项。 */
	public var usedResources(default, null):Int = 0;
	public var idleResources(default, null):Int = 0;
	public var activeBytes(default, null):Float = 0;
	public var idleBytes(default, null):Float = 0;
	public var overBudgetBytes(default, null):Float = 0;
	public var evictions(default, null):Int = 0;

	@:noCompletion public function recordResidency(used:Int, idle:Int, activeSize:Float, idleSize:Float, excess:Float, evicted:Int):Void {
		usedResources = used;
		idleResources = idle;
		activeBytes = activeSize;
		idleBytes = idleSize;
		overBudgetBytes = excess;
		evictions = evicted;
	}

	@:noCompletion public function recordEffects(shadows:Int, sky:Int, bloom:Int, cached:Bool, bytes:Int, warning:String, particles:Int = 0, outlines:Int = 0):Void {
		shadowDrawCalls = shadows;
		skyDrawCalls = sky;
		bloomDrawCalls = bloom;
		particleDrawCalls = particles;
		outlineDrawCalls = outlines;
		shadowCached = cached;
		targetBytes = bytes;
		effectWarning = warning;
		drawCalls = mainDrawCalls + outlines + shadows + sky + bloom + particles + viewDrawCalls + postDrawCalls;
	}
	/** 完成可见性裁剪后的网格数，每网格单独绘制时的提交次数。 */
	public var visibleMeshes(default, null):Int = 0;
	public var savedDrawCalls(get, never):Int;
	public var multiTextureBatches(default, null):Int = 0;

	private inline function get_savedDrawCalls():Int {
		return visibleMeshes - mainDrawCalls;
	}
	public var lodMeshes(default, null):Int = 0;
	public var lodSavedTriangles(default, null):Int = 0;

	@:noCompletion public inline function recordLod(meshes:Int, triangles:Int):Void {
		lodMeshes = meshes;
		lodSavedTriangles = triangles;
	}

	public var triangles(default, null):Int = 0;
	public var culledMeshes(default, null):Int = 0;
	public var transparentMeshes(default, null):Int = 0;
	/** 主场景中实际通过索引提交的绘制次数，阴影单独计数。 */
	public var indexedDrawCalls(default, null):Int = 0;
	public var instancedDrawCalls(default, null):Int = 0;
	public var hardwareInstances(default, null):Int = 0;
	public var fallbackInstances(default, null):Int = 0;
	public var staticBatches(default, null):Int = 0;
	public var vertexBuffers(default, null):Int = 0;
	public var textures(default, null):Int = 0;
	public var gpuSkinnedMeshes(default, null):Int = 0;
	public var cpuSkinnedMeshes(default, null):Int = 0;
	public var depthBits(default, null):Int = 0;
	public var lastError(default, null):String;
	/** 当前设备的能力快照。解绑、上下文丢失或尚未建立设备时为 null。 */
	public var device(default, null):DeviceCapabilities3D;
	/** 场景请求的画质档位，未配置为 default。 */
	public var requestedQuality(default, null):String = "default";
	/** 实际生效的画质档位；default 对应 high（保留全部请求）。 */
	public var effectiveQuality(default, null):QualityTier3D = HIGH;
	public var effectiveShadows(default, null):Bool = false;
	/** 实际阴影目标边长，未启用或尚未建立目标为 0。 */
	public var effectiveShadowSize(default, null):Int = 0;
	/** 实际打包并生效的局部光源数量。 */
	public var effectiveLocalLights(default, null):Int = 0;
	public var effectiveBloom(default, null):Bool = false;
	public var gpuTimerState(default, null):GpuTimerState3D = UNCOMPILED;
	/** 实际天空模式，关闭或未提交时为 null。 */
	public var skyMode(default, null):String;
	/** 实际双天空混合权重，单层或未混合为 0。 */
	public var skyBlend(default, null):Float = 0;
	/** 实际生效的云层档位，关闭或未提交为 off。 */
	public var skyClouds(default, null):CloudQuality3D = OFF;
	/** 天空着色器每像素纹理采样估算，不是硬件实际采样次数。 */
	public var skyTextureReads(default, null):Int = 0;
	/** 实际启用的太阳与月亮。 */
	public var skySun(default, null):Bool = false;
	public var skyMoon(default, null):Bool = false;
	/** 实际星空/大气档位：无天空提交为 null，天空提交时为 off、low 或 high。 */
	public var skyStars(default, null):String;
	public var skyAtmosphere(default, null):String;
	/** 实际体积云档位：无天空提交为 null，天空提交时为 off、low 或 high。 */
	public var skyVolume(default, null):String;
	/** 体积云每像素的积分步数上限，关闭为 0，低档为 3，高档为 7。 */
	public var skyVolumeSteps(default, null):Int = 0;
	/** 体积云每像素纹理读取上限，含一次细节采样与每步一次密度采样，非硬件实测。 */
	public var skyVolumeReads(default, null):Int = 0;
	/** 实际已提交受光云影及每受光像素额外采样估算上限（0/1）；无接收物/主光无效/无天空时为 false。 */
	public var skyCloudShadow(default, null):Bool = false;
	public var skyCloudShadowReads(default, null):Int = 0;
	/** 天空降级或回退原因。 */
	public var skyWarning(default, null):String;

	/** 法线贴图请求与 6.2 实际路径统计；与渲染队列分离，深度/无光照 pass 不计入。 */
	public var normalRequestedMeshes(default, null):Int = 0;
	public var normalMappedMeshes(default, null):Int = 0;
	public var normalTextureReads(default, null):Int = 0;
	public var normalWarning(default, null):String;
	/** 全局 IBL / 局部探针请求、实际路径、图集大小与每像素采样预算。 */
	public var iblRequested(default, null):Bool = false;
	public var iblActive(default, null):Bool = false;
	public var iblMode(default, null):String = "off";
	public var iblProbeMeshes(default, null):Int = 0;
	public var iblGlobalMeshes(default, null):Int = 0;
	public var iblAtlasWidth(default, null):Int = 0;
	public var iblAtlasHeight(default, null):Int = 0;
	public var iblAtlasBytes(default, null):Float = 0;
	public var iblBakeSamples(default, null):Int = 0;
	public var iblDiffuseReads(default, null):Int = 0;
	public var iblSpecularReads(default, null):Int = 0;
	public var iblWarning(default, null):String;
	/** 6.3 扩展材质统计；实际启用网格、路径失败/降级与描边额外提交。 */
	public var customRequestedMeshes(default, null):Int = 0;
	public var customShadedMeshes(default, null):Int = 0;
	public var customWarning(default, null):String;
	public var toonMeshes(default, null):Int = 0;
	public var rimMeshes(default, null):Int = 0;
	public var vertexColorMeshes(default, null):Int = 0;
	public var uv1Meshes(default, null):Int = 0;
	public var lightmapRequestedMeshes(default, null):Int = 0;
	public var lightmapMeshes(default, null):Int = 0;
	public var lightmapTextureReads(default, null):Int = 0;
	public var lightmapWarning(default, null):String;
	public var outlineRequestedMeshes(default, null):Int = 0;
	public var outlineDrawCalls(default, null):Int = 0;
	public var outlineTriangles(default, null):Int = 0;
	public var outlineWarning(default, null):String;
	public var extensionWarning(default, null):String;

	@:noCompletion public inline function recordDevice(value:DeviceCapabilities3D):Void {
		device = value;
	}

	@:noCompletion public inline function recordSky(mode:String, blend:Float, clouds:CloudQuality3D, textureReads:Int, sun:Bool, moon:Bool,
			stars:String, atmosphere:String, warning:String, volume:String = "off", volumeSteps:Int = 0,
			volumeReads:Int = 0, cloudShadow:Bool = false, cloudShadowReads:Int = 0):Void {
		skyMode = mode;
		skyBlend = blend;
		skyClouds = clouds;
		skyTextureReads = textureReads;
		skySun = sun;
		skyMoon = moon;
		skyStars = stars;
		skyAtmosphere = atmosphere;
		skyVolume = volume;
		skyVolumeSteps = volumeSteps;
		skyVolumeReads = volumeReads;
		skyCloudShadow = cloudShadow;
		skyCloudShadowReads = cloudShadowReads;
		skyWarning = warning;
	}


	@:noCompletion public function recordMaterials(normalRequested:Int, normalMapped:Int, normalReads:Int, normalWarning:String,
			iblRequested:Bool, iblMode:String, iblProbe:Int, iblGlobal:Int, atlasWidth:Int, atlasHeight:Int, atlasBytes:Float,
			bakeSamples:Int, diffuseReads:Int, specularReads:Int, iblWarning:String):Void {
		this.normalRequestedMeshes = normalRequested;
		this.normalMappedMeshes = normalMapped;
		this.normalTextureReads = normalReads;
		this.normalWarning = normalWarning;
		this.iblRequested = iblRequested;
		this.iblMode = iblMode == null ? "off" : iblMode;
		this.iblActive = this.iblMode != "off";
		this.iblProbeMeshes = iblProbe;
		this.iblGlobalMeshes = iblGlobal;
		this.iblAtlasWidth = atlasWidth;
		this.iblAtlasHeight = atlasHeight;
		this.iblAtlasBytes = atlasBytes;
		this.iblBakeSamples = bakeSamples;
		this.iblDiffuseReads = diffuseReads;
		this.iblSpecularReads = specularReads;
		this.iblWarning = iblWarning;
	}


	@:noCompletion public function recordExtensions(customRequested:Int, customShaded:Int, customWarning:String, toonMeshes:Int, rimMeshes:Int,
			vertexColorMeshes:Int, uv1Meshes:Int, lightmapRequested:Int, lightmapMeshes:Int, lightmapReads:Int, lightmapWarning:String,
			outlineRequested:Int, outlineDraws:Int, outlineTriangles:Int, outlineWarning:String, extensionWarning:String):Void {
		this.customRequestedMeshes = customRequested;
		this.customShadedMeshes = customShaded;
		this.customWarning = customWarning;
		this.toonMeshes = toonMeshes;
		this.rimMeshes = rimMeshes;
		this.vertexColorMeshes = vertexColorMeshes;
		this.uv1Meshes = uv1Meshes;
		this.lightmapRequestedMeshes = lightmapRequested;
		this.lightmapMeshes = lightmapMeshes;
		this.lightmapTextureReads = lightmapReads;
		this.lightmapWarning = lightmapWarning;
		this.outlineRequestedMeshes = outlineRequested;
		this.outlineDrawCalls = outlineDraws;
		this.outlineTriangles = outlineTriangles;
		this.outlineWarning = outlineWarning;
		this.extensionWarning = extensionWarning;
	}

	@:noCompletion public inline function recordQuality(requested:String, effective:QualityTier3D, shadows:Bool,
			shadowSize:Int, localLights:Int, bloom:Bool, timerState:GpuTimerState3D):Void {
		requestedQuality = requested;
		effectiveQuality = effective;
		effectiveShadows = shadows;
		effectiveShadowSize = shadowSize;
		effectiveLocalLights = localLights;
		effectiveBloom = bloom;
		gpuTimerState = timerState;
	}

	public function new() {}

	@:noCompletion public function record(calls:Int, faces:Int, buffers:Int, depth:Int, culled:Int = 0, transparent:Int = 0,
		textureCount:Int = 0, gpu:Int = 0, cpu:Int = 0, visible:Int = -1, multi:Int = 0, indexed:Int = 0, instanced:Int = 0, hardware:Int = 0, fallback:Int = 0, baked:Int = 0):Void {
		if (viewBytes != 0 || viewWarning != null) clearViews();
		frames++;
		mainDrawCalls = calls;
		recordEffects(0, 0, 0, false, 0, null);
		visibleMeshes = visible < 0 ? calls : visible;
		multiTextureBatches = multi;
		indexedDrawCalls = indexed;
		instancedDrawCalls = instanced;
		hardwareInstances = hardware;
		fallbackInstances = fallback;
		staticBatches = baked;
		triangles = faces;
		culledMeshes = culled;
		transparentMeshes = transparent;
		textures = textureCount;
		gpuSkinnedMeshes = gpu;
		cpuSkinnedMeshes = cpu;
		vertexBuffers = buffers;
		depthBits = depth;
		lastError = null;
	}

	private function clearViews():Void {
		recordViews(0, 0, 0, 0, 0, 0, null, 0, 0, false, false, false);
	}

	@:noCompletion public function reset(error:String = null):Void {
		clearViews();
		recordScenery(0, 0, 0);
		#if hxmaker_3d_profile
		profile.reset();
		#end
		recordResidency(0, 0, 0, 0, 0, 0);
		recordLod(0, 0);
		mainDrawCalls = triangles = vertexBuffers = depthBits = 0;
		recordEffects(0, 0, 0, false, 0, null);
		instancedDrawCalls = hardwareInstances = fallbackInstances = staticBatches = 0;
		indexedDrawCalls = visibleMeshes = multiTextureBatches = 0;
		culledMeshes = transparentMeshes = 0;
		textures = gpuSkinnedMeshes = cpuSkinnedMeshes = 0;
		lastError = error;
		device = null;
		requestedQuality = "default";
		effectiveQuality = HIGH;
		effectiveShadows = false;
		effectiveShadowSize = effectiveLocalLights = 0;
		effectiveBloom = false;
		gpuTimerState = UNCOMPILED;
		skyMode = null;
		skyBlend = 0;
		skyClouds = OFF;
		skyTextureReads = 0;
		skySun = skyMoon = false;
		skyStars = skyAtmosphere = null;
		skyVolume = null;
		skyVolumeSteps = 0;
		skyVolumeReads = 0;
		skyCloudShadow = false;
		skyCloudShadowReads = 0;
		skyWarning = null;
		normalRequestedMeshes = 0;
		normalMappedMeshes = 0;
		normalTextureReads = 0;
		normalWarning = null;
		iblRequested = false;
		iblActive = false;
		iblMode = "off";
		iblProbeMeshes = 0;
		iblGlobalMeshes = 0;
		iblAtlasWidth = 0;
		iblAtlasHeight = 0;
		iblAtlasBytes = 0;
		iblBakeSamples = 0;
		iblDiffuseReads = 0;
		iblSpecularReads = 0;
		iblWarning = null;
		customRequestedMeshes = customShadedMeshes = toonMeshes = rimMeshes = vertexColorMeshes = uv1Meshes = 0;
		customWarning = null;
		lightmapRequestedMeshes = lightmapMeshes = lightmapTextureReads = 0;
		lightmapWarning = null;
		outlineRequestedMeshes = outlineDrawCalls = outlineTriangles = 0;
		outlineWarning = null;
		extensionWarning = null;
	}
}
