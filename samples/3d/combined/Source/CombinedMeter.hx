package;

#if (hxmaker_3d_profile && hxmaker_terrain_profile)
import hx.collision3d.TerrainCollider3D;
import hx.render3d.RenderProfile3D;
import hx.render3d.RenderStats3D;
import hx.geom.Vector3D;

/** 首帧和预热分开处理。固定逻辑步长和操作时刻，帧间隔仍取实际绘制时间。 */
class CombinedMeter {
	private var _mode:String;
	private var _frames:Array<Float> = [];
	private var _render:Array<Float> = [];
	private var _updates:Array<Float> = [];
	private var _uploads:Float = 0;
	private var _peak:Float = 0;
	private var _resident:Float = 0;
	private var _reuploads:Int = 0;
	private var _initial:Dynamic;
	private var _warm:Int = 0;
	private var _step:Int = 0;
	private var _baseCells:Int;
	private var _expanded:Int = 0;
	private var _plans:Int = 0;
	private var _session:HighlandSession;
	public var result(default, null):Dynamic;
	public var active(default, null):Bool = true;
	public static inline var COUNT:Int = 120;

	public function new(mode:String, session:HighlandSession) {
		_mode = mode;
		_session = session;
		session.live.scene.stats.profile.gpuEnabled = false;
		session.live.scene.stats.profile.onFrame = frame;
	}

	public function advance(move:Vector3D):Void {
		move.setTo(0, 0, 0);
		if (_warm < 20 || !active) return;
		if (_mode == "actor") move.z = _step % 60 < 30 ? -1 : 1;
		if (_mode == "full") {
			switch (_step) {
				case 0: _session.toLodge();
				case 12: _session.route.toggleGate();
				case 24: _session.route.toggleGate();
				case 44: _session.sculpt(-3, 2, 0.42);
				case 78: _session.sculpt(-3, 2, -0.42);
				default:
			}
		}
		_step++;
	}

	private static inline function uploaded(p:RenderProfile3D):Float {
		return p.vertexUploadBytes + p.indexUploadBytes + p.instanceUploadBytes + p.textureUploadBytes;
	}

	private function frame(p:RenderProfile3D):Void {
		if (!active) return;
		var stats:RenderStats3D = _session.live.scene.stats;
		if (_warm < 20) {
			if (_warm == 0) _initial = {renderMs:p.renderMs, uploadBytes:uploaded(p), peak:p.beforeCollectionBytes};
			_warm++;
			_baseCells = TerrainCollider3D.candidateCells;
			return;
		}
		if (_step == 0) return;
		_frames.push(p.frameMs);
		_render.push(p.renderMs);
		_updates.push(p.updateMs);
		_uploads += uploaded(p);
		_reuploads += p.reuploads;
		_peak = Math.max(_peak, p.beforeCollectionBytes);
		_resident = Math.max(_resident, stats.activeBytes + stats.idleBytes);
		if (_session.route != null && _session.route.agent.planCount != _plans) {
			_plans = _session.route.agent.planCount;
			if (_session.route.agent.path != null) _expanded += _session.route.agent.path.visitedCount;
		}
		if (_frames.length < COUNT) return;
		active = false;
		result = {
			build:BuildInfo.metadata(), mode:_mode, frames:_frames.length, width:p.width, height:p.height, quality:stats.effectiveQuality,
			initial:_initial, intervals:summary(_frames), render:summary(_render), update:summary(_updates),
			uploadBytes:_uploads, reuploads:p.reuploadTracking ? _reuploads : null, peakBytes:_peak, residentBytes:_resident,
			candidates:TerrainCollider3D.candidateCells - _baseCells, chunks:_session.rebuilt, plans:_plans, expanded:_expanded,
			over60:over(1000 / 60), over30:over(1000 / 30), draws:stats.drawCalls, warning:stats.effectWarning
		};
		stats.profile.onFrame = null;
	}

	private function over(limit:Float):Float {
		var count:Int = 0;
		for (v in _frames) if (v > limit) count++;
		return count / _frames.length;
	}

	private static function summary(values:Array<Float>):Dynamic {
		values.sort(function(a:Float, b:Float):Int return a > b ? 1 : a < b ? -1 : 0);
		return {p50:values[Math.ceil(values.length * 0.5)-1], p95:values[Math.ceil(values.length * 0.95)-1],
			p99:values[Math.ceil(values.length * 0.99)-1], max:values[values.length-1]};
	}

	public function cancel():Void {
		if (!active) return;
		active = false;
		_session.live.scene.stats.profile.onFrame = null;
		result = {mode:_mode, interrupted:true};
	}
}
#end
