package hx.display;

import hx.core.Hxmaker;
import hx.filters.StageBitmapData;
import hx.utils.ContextStats;
import hx.events.Event;
#if hxmaker_3d
import hx.render3d.RenderStats3D;
#if hxmaker_3d_profile
import hx.render3d.RenderProfile3D;
#end
#end

/**
 * 渲染着hxmaker的主要数据
 */
class FPS extends DisplayObjectContainer {
	private var __bg:Quad;

	public var label:Label;

	/**
	 * 是否自动显示顶部
	 */
	public var autoShowTop:Bool = true;

	public function new(autoShowTop:Bool = true) {
		super();
		this.autoShowTop = autoShowTop;
	}

	override function onInit() {
		super.onInit();
		this.mouseEnabled = false;
		this.updateEnabled = true;
		__bg = new Quad(0, 0, 0x0);
		__bg.alpha = 0.8;
		this.addChild(__bg);
		this.label = new Label();
		label.textFormat = new TextFormat(null, 26, 0xffffff);
		this.addChild(label);
	}

	override function onUpdate(dt:Float) {
		super.onUpdate(dt);
		// 使用数组存储统计信息，方便后续追加其他内容
		var stats:Array<String> = [
			"FPS:" + ContextStats.fps,
			"drawCall:" + ContextStats.drawCall,
			"vertexCount:" + ContextStats.vertexCount,
			"displays:" + ContextStats.visibleDisplayCounts,
			"CPU:" + Std.int(ContextStats.cpu * 100) + "%",
			"FrameDelay:" + (Std.int(ContextStats.frameUsedTime * 100000) / 100) + "ms",
			"Memory:" + Std.int(ContextStats.memory / 1024 / 1024) + "mb",
			#if webgl_memory
			"GPUMemory:" + Std.int(ContextStats.gpuMemory / 1024 / 1024) + "mb",
			#end
			"spineRender:" + ContextStats.spineRenderCount,
			"graphicRender:" + ContextStats.graphicRenderCount,
			"timerTask:" + ContextStats.timerTaskCount,
			"blendModeFilter:" + ContextStats.blendModeFilterDrawCall,
			"stageBitmapDatas:" + StageBitmapData.counts,
			"resourceRef:" + ContextStats.totalRefCount + "/" + ContextStats.totalCacheCount,
			"cacheAsBitmap:" + Hxmaker.engine.renderer.cacheAsBitmap,
			"devicePixelRatio:" + Hxmaker.engine.devicePixelRatio,
		];
		#if hxmaker_3d
		var renderStats3D:RenderStats3D = ContextStats.renderStats3D;
		if (renderStats3D != null) {
			stats.push("3D DrawCall:" + renderStats3D.drawCalls);
			stats.push("3D Passes: main " + renderStats3D.mainDrawCalls + " shadow " + renderStats3D.shadowDrawCalls
				+ " view " + renderStats3D.viewDrawCalls + " post " + renderStats3D.postDrawCalls);
			stats.push("3D Effects: sky " + renderStats3D.skyDrawCalls + " particles " + renderStats3D.particleDrawCalls
				+ " bloom " + renderStats3D.bloomDrawCalls + " outline " + renderStats3D.outlineDrawCalls);
			stats.push("3D Triangles: main " + renderStats3D.triangles + " view " + renderStats3D.viewTriangles);
			stats.push("3D Meshes: visible " + renderStats3D.visibleMeshes + " culled " + renderStats3D.culledMeshes);
			stats.push("3D Instances: draws " + renderStats3D.instancedDrawCalls + " hardware " + renderStats3D.hardwareInstances
				+ " fallback " + renderStats3D.fallbackInstances);
			stats.push("3D Resources: textures " + renderStats3D.textures + " targets "
				+ (Math.round(renderStats3D.targetBytes / 1048576 * 100) / 100) + " MiB");
			#if hxmaker_3d_profile
			if (renderStats3D.device != null) {
				var profile:RenderProfile3D = renderStats3D.profile;
				stats.push("3D CPU: update " + (Math.round(profile.updateMs * 100) / 100) + " ms render "
					+ (Math.round(profile.renderMs * 100) / 100) + " ms");
				if (profile.gpuMs >= 0)
					stats.push("3D GPU Sample:" + (Math.round(profile.gpuMs * 100) / 100) + " ms");
			}
			#end
		}
		#end
		this.label.data = stats.join("\n");
		this.__bg.width = label.width + 10;
		this.__bg.height = label.height + 10;
		if (autoShowTop && this.parent != null && this.parent.children[this.parent.children.length - 1] != this) {
			this.parent.addChild(this);
		}
	}
}
