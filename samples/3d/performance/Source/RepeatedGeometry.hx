package;

import hx.display3d.InstancedMesh3D;
import hx.display3d.Mesh3D;
import hx.display3d.Scene3D;
import hx.display3d.StaticBatch3D;
import hx.geom.Matrix3D;
import hx.geometry3d.Geometry3D;
import hx.geometry3d.GeometryLod3D;
import hx.material3d.Material3D;

/** 使用同一份布局描述生成独立网格、硬件实例或分块烘焙三种负载。 */
class RepeatedGeometry {
	private var _scene:Scene3D;
	private var _geometry:Geometry3D;
	private var _lod:GeometryLod3D;
	private var _materials:Array<Material3D> = [];
	private var _white:Material3D = new Material3D();
	private var _matrix:Matrix3D = new Matrix3D();
	private var _crops:Bool;
	private var _spheres:Bool;
	private var _tint:Bool;
	private var _cols:Int;
	private var _rows:Int;
	private var _config:CaseConfig;
	private var _groups:Array<InstancedMesh3D> = [];
	private var _tick:Int = 0;

	public function new(scene:Scene3D, config:CaseConfig, cols:Int, rows:Int) {
		_scene = scene;
		_config = config;
		_cols = cols;
		_rows = rows;
		_crops = config.kind == "crops";
		_spheres = config.kind == "spheres";
		_tint = _crops || !config.lighting;
		_geometry = _crops ? crop() : _spheres ? Geometry3D.sphere(0.52, 24, 16) : Geometry3D.box();
		if (config.lod) _lod = new GeometryLod3D(_geometry)
			.add(64, Geometry3D.sphere(0.52, 12, 8)).add(30, Geometry3D.sphere(0.52, 8, 4));
		var colors:Array<Int> = _crops ? [0x83ad38,0xa1c043,0xbace45,0xe0bb43,0xefad37,0xf1ca4c] :
			[0x58c8b0,0x3779be,0xfda65c,0x8da6db,0x40a6c1,0xe9d9a6];
		for (i in 0...(_tint ? 6 : 36)) {
			var mat:Material3D = new Material3D(colors[i % 6]);
			if (!_tint) {
				mat.metallic = (i % 6) / 5;
				mat.roughness = 0.12 + Std.int(i / 6) * 0.155;
			}
			_materials.push(mat);
		}
		if (_crops) {
			var floor:Mesh3D = new Mesh3D(Geometry3D.plane(cols * 1.22, rows * 1.4), 0x69422e);
			floor.rotationX = -90;
			floor.y = -0.7;
			floor.castShadow = false;
			scene.addChild(floor);
		}
		var step:Int = config.chunk == 0 ? Std.int(Math.max(cols, rows)) : config.chunk;
		var z:Int = 0;
		while (z < rows) {
			var x:Int = 0;
			while (x < cols) {
				buildChunk(x, z, Std.int(Math.min(x + step, cols)), Std.int(Math.min(z + step, rows)));
				x += step;
			}
			z += step;
		}
	}

	private inline function materialAt(x:Int, z:Int):Int {
		return _tint ? (_crops ? (x * 7 + z * 13 + x * z) % 6 : x % 6) : (z % 6) * 6 + x % 6;
	}

	private function buildChunk(x0:Int, z0:Int, x1:Int, z1:Int):Void {
		var instanced:Bool = _config.draw == "instance";
		var frozen:Bool = _config.draw == "static";
		var sources:Array<Mesh3D> = frozen ? [] : null;
		var groups:Array<InstancedMesh3D> = [];
		if (instanced) {
			var sizes:Array<Int> = [for (_ in 0...(_tint ? 1 : _materials.length)) 0];
			for (row in z0...z1) for (col in x0...x1) {
				if (row * _cols + col < _config.count) sizes[_tint ? 0 : materialAt(col,row)]++;
			}
			for (i in 0...sizes.length) {
				if (sizes[i] == 0) continue;
				var group:InstancedMesh3D = new InstancedMesh3D(_geometry, _tint ? _white : _materials[i], sizes[i]);
				if (_lod != null) group.lod = _lod;
				_scene.addChild(group);
				groups[i] = group;
				_groups.push(group);
			}
		}
		for (row in z0...z1) for (col in x0...x1) {
			if (row * _cols + col >= _config.count) break;
			var id:Int = materialAt(col, row);
			var mat:Material3D = _materials[id];
			var x:Float = (col - (_cols - 1) * 0.5) * 1.18;
			var z:Float = (row - (_rows - 1) * 0.5) * 1.35;
			var y:Float = _crops ? -0.7 : 0.32 * Math.sin(col * 0.5 + row * 0.24);
			var sy:Float = _crops ? 0.65 + id * 0.085 : _spheres ? 1 : 1 + y;
			if (instanced) {
				var m:Array<Float> = _matrix.rawData;
				m[5] = sy; m[12] = x; m[13] = y; m[14] = z;
				groups[_tint ? 0 : id].addInstance(_matrix, _tint ? mat.color : 0xffffff);
			} else {
				var mesh:Mesh3D = new Mesh3D(_geometry, 0xffffff, mat);
				if (_lod != null) mesh.lod = _lod;
				mesh.setPosition(x, y, z);
				mesh.scaleY = sy;
				if (frozen) sources.push(mesh);
				else _scene.addChild(mesh);
			}
		}
		if (frozen) for (mesh in StaticBatch3D.build(sources)) _scene.addChild(mesh);
	}

	/** 每次只修改一个实例的颜色，方便观察局部更新的传输量。 */
	public function changeOne():Void {
		if (_groups.length == 0) return;
		var group:InstancedMesh3D = _groups[_tick % _groups.length];
		var index:Int = Std.int(_tick / _groups.length) % group.count;
		group.setColorAt(index, (_tick & 1) == 0 ? 0xf6d451 : 0x71c84f);
		_tick++;
	}

	/** 沿 Y 轴生长的小麦，交错叶片与四棱麦穗共用一份静态几何。 */
	private static function crop():Geometry3D {
		var v:Array<Float> = [], ids:Array<Int> = [];
		for (i in 0...4) {
			var a:Float = i * Math.PI * 0.5;
			var x:Float = Math.cos(a), z:Float = Math.sin(a);
			var base:Int = Std.int(v.length / 4);
			for (n in [0.,0.,0.,0.46, x*0.16-z*0.13,0.36,z*0.16+x*0.13,0.76,
				x*0.49,0.75,z*0.49,0.93, x*0.16+z*0.13,0.36,z*0.16-x*0.13,0.76,
				0.,0.12,0.,0.5, x*0.155,0.87,z*0.155,0.95, -z*0.155,0.87,x*0.155,0.94, 0.,1.32,0.,1.]) v.push(n);
			for (id in [0,1,2,0,2,3,4,5,6,6,5,7]) ids.push(base + id);
		}
		return new Geometry3D(v, null, null, null, ids);
	}
}
