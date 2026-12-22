package;

import haxe.io.Bytes;
import hx.display3d.Camera3D;
import hx.display3d.InstancedMesh3D;
import hx.display3d.Mesh3D;
import hx.display3d.Node3D;
import hx.display3d.Scene3D;
import hx.geom.Matrix3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;
import hx.material3d.Texture3D;
import hx.render3d.GpuCachePolicy3D;

/** 固定轨迹的跨区负载，仅通过场景图接口控制挂接与显隐。 */
class RegionRoute {
	public static var labels:Array<String> = ["A 停留","A → B","B 停留","B → C","C 停留","C → B","返回 B","B → A","返回 A","全部卸载"];
	public var phase(default, null):Int = 0;
	public var progress:Float = 0;
	private var _parent:Node3D;
	private var _orbit:OrbitPreview;
	private var _regions:Array<Node3D> = [];
	private var _mode:String;
	private var _positions:Array<Float> = [-16,-16,0,0,16,16,0,0,-16,-16];

	public function new(scene:Scene3D, camera:Camera3D, config:CaseConfig, orbit:OrbitPreview) {
		_parent = scene.root;
		_orbit = orbit;
		_mode = config.regionMode;
		camera.orthographicHeight = 9;
		camera.setPosition(-16, 0, 10);
		orbit.home(-16, 0, 0);
		if (config.budget >= 0) scene.gpuCache = new GpuCachePolicy3D(config.budget * 1048576.0, config.hold);
		var quad:Geometry3D = Geometry3D.plane(15.6, 8.6);
		var block:Geometry3D = Geometry3D.box();
		var colors:Array<Int> = [0x58e3c4,0x90abff,0xffb067];
		var cols:Int = Math.ceil(Math.sqrt(config.count * 1.8));
		var rows:Int = Math.ceil(config.count / cols);
		var matrix:Matrix3D = new Matrix3D();
		for (i in 0...3) {
			var region:Node3D = new Node3D();
			region.x = (i - 1) * 16;
			var backdrop:Mesh3D = new Mesh3D(quad);
			backdrop.material.texture = pattern(colors[i], i);
			backdrop.z = -1;
			region.addChild(backdrop);
			var instances:InstancedMesh3D = new InstancedMesh3D(block, new Material3D(), config.count);
			var m:Array<Float> = matrix.rawData;
			for (j in 0...config.count) {
				var x:Int = j % cols, y:Int = Std.int(j / cols);
				var wave:Float = Math.sin(x * 0.37 + y * 0.68 + i * 2);
				var scale:Float = (0.58 + wave * 0.2) * Math.min(14 / cols, 7.3 / rows);
				m[0] = scale * 0.87; m[1] = scale * 0.5;
				m[4] = -scale * 0.5; m[5] = scale * 0.87;
				m[10] = scale;
				m[12] = ((x + 0.5) / cols - 0.5) * 14;
				m[13] = ((y + 0.5) / rows - 0.5) * 7.3;
				m[14] = 0.15 * wave;
				instances.addInstance(matrix, wave > 0.76 ? 0xf5fbff : colors[i]);
			}
			region.addChild(instances);
			// 每区独有一份索引几何，和共享几何、独占纹理、独占实例流一起计量。
			var marker:Mesh3D = new Mesh3D(Geometry3D.sphere(0.68, 20 + i * 4, 14), colors[i]);
			marker.z = 2;
			region.addChild(marker);
			_regions.push(region);
		}
		update();
	}

	private static function pattern(color:Int, id:Int):Texture3D {
		var size:Int = 512;
		var bytes:Bytes = Bytes.alloc(size * size * 4);
		var offset:Int = 0;
		for (y in 0...size) for (x in 0...size) {
			var k:Float = ((x + y + id * 10) % 72 < 3 ? 0.3 : 0.12) + y * 0.00012;
			bytes.set(offset++, Std.int((color >> 16) * k));
			bytes.set(offset++, Std.int(((color >> 8) & 255) * k));
			bytes.set(offset++, Std.int((color & 255) * k));
			bytes.set(offset++, 255);
		}
		return new Texture3D(size, size, bytes);
	}

	public function update():Void {
		var t:Float = Math.min(9.99999, Math.max(0, progress * 10));
		phase = Std.int(t);
		var start:Float = _positions[phase];
		var center:Float = phase >= 9 ? start : start + (_positions[phase + 1] - start) * (t - phase);
		_orbit.followX(center);
		for (region in _regions) {
			var near:Bool = Math.abs(center - region.x) < 16;
			var attach:Bool = phase < 9 && (_mode != "detach" || near);
			region.visible = _mode != "hide" || near;
			if (attach && region.parent == null) _parent.addChild(region);
			if (!attach && region.parent != null) _parent.removeChild(region);
		}
	}
}
