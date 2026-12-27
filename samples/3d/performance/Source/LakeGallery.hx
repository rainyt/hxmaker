package;

import haxe.io.Bytes;
import hx.display3d.BillboardBatch3D;
import hx.display3d.Camera3D;
import hx.display3d.DecalBatch3D;
import hx.display3d.InstancedMesh3D;
import hx.display3d.Mesh3D;
import hx.display3d.Node3D;
import hx.display3d.Scene3D;
import hx.display3d.WaterSurface3D;
import hx.effect3d.Wind3D;
import hx.geom.Matrix3D;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;
import hx.material3d.Texture3D;

/** 固定布景的湖心灯塔。岛、栈桥和植被进入镜像子树，水面和水上贴花独立提交。 */
class LakeGallery {
	private var _scene:Scene3D;
	private var _camera:Camera3D;
	private var _shore:Node3D = new Node3D();
	private var _wind:Wind3D = new Wind3D(1, 0.32);
	private var _grass:BillboardBatch3D;
	private var _flowers:BillboardBatch3D;
	private var _pads:DecalBatch3D;
	private var _water:WaterSurface3D;
	private var _ripples:Bool = false;
	private var _age:Float = 0;
	private var _pulse:Int = 0;
	private var _transform:Matrix3D = new Matrix3D();
	private static var _blades:Texture3D;
	private static var _petals:Texture3D;
	private static var _leaves:Texture3D;

	public function new(scene:Scene3D, camera:Camera3D, settings:LakeSettings) {
		_scene = scene;
		_camera = camera;
		scene.addChild(_shore);
		var env:hx.light.Environment3D = scene.environment;
		env.skyEnabled = true;
		env.skyColor = 0x528bc4;
		env.horizonColor = 0xffcfa8;
		env.sun.direction.setTo(0.68, -1.25, -0.48);
		env.sun.color = 0xffe6bf;
		env.sun.intensity = 3.15;
		env.sun.shadowExtent = 13;
		env.sun.softShadows = true;
		env.ambientColor = 0xb1dcff;
		env.ambientIntensity = 0.66;
		env.groundColor = 0x806476;
		env.fogStart = 18;
		env.fogEnd = 47;
		env.fogColor = 0xf1cdbc;
		buildIsland();
		buildTower();
		buildPier();
		buildPlants();
		_water = new WaterSurface3D(140, 140, 0x12647b);
		scene.addChild(_water);
		apply(settings);
	}

	/** 低多边形截锥，沿 Y 轴向上，使用独立侧面与端盖法线。 */
	private static function cone(top:Float, sides:Int):Geometry3D {
		var vertices:Array<Float> = [];
		var indices:Array<Int> = [];
		function point(x:Float, y:Float, z:Float):Void {
			vertices.push(x);
			vertices.push(y);
			vertices.push(z);
			vertices.push(1);
		}
		for (i in 0...sides) {
			var a:Float = i * Math.PI * 2 / sides, b:Float = (i + 1) * Math.PI * 2 / sides;
			var x:Float = Math.cos(a), z:Float = Math.sin(a), u:Float = Math.cos(b), v:Float = Math.sin(b);
			var first:Int = Std.int(vertices.length / 4);
			point(x, 0, z);
			point(x * top, 1, z * top);
			point(u * top, 1, v * top);
			point(u, 0, v);
			point(0, 1, 0);
			point(u * top, 1, v * top);
			point(x * top, 1, z * top);
			point(0, 0, 0);
			point(x, 0, z);
			point(u, 0, v);
			for (j in [0,1,2,0,2,3,4,5,6,7,8,9]) indices.push(first + j);
		}
		return new Geometry3D(vertices, null, null, null, indices);
	}

	private function piece(geometry:Geometry3D, color:Int, x:Float, y:Float, z:Float, w:Float, h:Float, d:Float):Mesh3D {
		var mesh:Mesh3D = new Mesh3D(geometry, color);
		mesh.setPosition(x, y, z);
		mesh.setScale(w, h, d);
		_shore.addChild(mesh);
		return mesh;
	}

	private function group(geometry:Geometry3D, capacity:Int):InstancedMesh3D {
		var mesh:InstancedMesh3D = new InstancedMesh3D(geometry, new Material3D(), capacity);
		_shore.addChild(mesh);
		return mesh;
	}

	private function place(group:InstancedMesh3D, color:Int, x:Float, y:Float, z:Float, w:Float, h:Float, d:Float):Void {
		var m:Array<Float> = _transform.rawData;
		m[0] = w;
		m[5] = h;
		m[10] = d;
		m[12] = x;
		m[13] = y;
		m[14] = z;
		group.addInstance(_transform, color);
	}

	private function buildIsland():Void {
		piece(cone(0.89, 24), 0x82614f, -0.7, -0.18, -1.2, 4.4, 0.69, 2.96);
		piece(cone(0.96, 24), 0x88ad51, -0.7, 0.49, -1.2, 3.98, 0.14, 2.69);
		var rocks:InstancedMesh3D = group(Geometry3D.sphere(1, 8, 5), 44);
		var firs:InstancedMesh3D = group(cone(0.035, 8), 32);
		var trunks:InstancedMesh3D = group(cone(0.78, 7), 12);
		for (i in 0...40) {
			var angle:Float = i * Math.PI / 20;
			var size:Float = 0.27 + ((i * 13) % 19) * 0.014;
			place(rocks, [0x58657b,0x756d79,0x465670,0x85818b][i % 4],
				-0.7 + 4.14 * Math.cos(angle), 0.06, -1.2 + 2.79 * Math.sin(angle), size * 1.22, size, size);
		}
		for (i in 0...10) {
			var x:Float = [-3.9,-3.23,-2.54,-2.08,0.48,1.2,1.85,2.51,2.2,0.85][i];
			var z:Float = [-1.0,-2.05,-2.5,-2.99,-2.7,-2.35,-1.64,-1.12,-0.5,-1.1][i];
			var size:Float = [1.52,2.5,1.86,1.39,1.55,2.32,2.97,1.81,1.22,1.7][i];
			place(trunks, 0x663e32, x, 0.61, z, 0.11, size * 0.52, 0.11);
			for (j in 0...3) {
				var radius:Float = size * (0.245 - j * 0.046);
				place(firs, [0x11635c,0x188576,0x43a481][j], x, 0.62 + size * (0.15 + j * 0.2), z, radius, size * 0.45, radius);
			}
		}
		// 远山保持在反射视锥内，环绕布景让拖动镜头时也有背景。
		var hills:InstancedMesh3D = group(cone(0.09, 7), 30);
		hills.castShadow = false;
		for (i in 0...30) {
			var a:Float = i * 2 * Math.PI / 30;
			var dist:Float = 24 + (i % 3) * 3.5;
			place(hills, i % 2 == 0 ? 0x4a788d : 0x7494aa, dist * Math.sin(a), -0.4, -dist * Math.cos(a),
				6.8, 2.7 + ((i * 11) % 7) * 0.72, 5.6);
		}
	}

	private function buildTower():Void {
		var cylinder:Geometry3D = cone(1, 20);
		var taper:Geometry3D = cone(0.905, 20);
		var x:Float = -1.08, z:Float = -0.94;
		piece(cylinder, 0x41465a, x, 0.61, z, 0.90, 0.24, 0.90);
		var r:Float = 0.78;
		for (i in 0...4) {
			piece(taper, i % 2 == 0 ? 0xf2e9c9 : 0xd94632, x, 0.85 + i * 0.68, z, r, 0.68, r);
			r *= 0.905;
		}
		piece(cylinder, 0x293956, x, 3.57, z, 0.82, 0.15, 0.82);
		var lamp:Mesh3D = piece(cylinder, 0xffc65b, x, 3.72, z, 0.44, 0.69, 0.44);
		lamp.material.emissive = 0xffb435;
		lamp.material.emissiveIntensity = 2.5;
		var bars:InstancedMesh3D = group(cylinder, 10);
		for (i in 0...8) {
			var angle:Float = i * Math.PI / 4;
			place(bars, 0x293956, x + Math.cos(angle) * 0.47, 3.72, z + Math.sin(angle) * 0.47, 0.036, 0.7, 0.036);
		}
		piece(cone(0.09, 16), 0xc3392c, x, 4.41, z, 0.72, 0.46, 0.72);
		piece(cylinder, 0x293956, x, 4.86, z, 0.055, 0.26, 0.055);
		var box:Geometry3D = Geometry3D.box();
		piece(box, 0x23334a, x, 1.34, z + 0.725, 0.41, 0.98, 0.115);
		for (i in 0...2) {
			var pane:Mesh3D = piece(box, 0x183457, x, 2.23 + 0.7 * i, z + 0.62 - 0.065 * i, 0.25, 0.38, 0.11);
			pane.material.emissive = 0xffae32;
			pane.material.emissiveIntensity = 0.45;
		}
	}

	private function buildPier():Void {
		var wood:InstancedMesh3D = group(Geometry3D.box(), 28);
		for (i in 0...15) place(wood, i % 2 == 0 ? 0xbd7743 : 0xe0a364, 1.16, 0.65, 0.5 + i * 0.22, 1.37, 0.12, 0.208);
		for (i in 0...4) for (side in [-1,1]) {
			place(wood, 0x724537, 1.16 + side * 0.62, 0.455, 1.28 + 0.83 * i, 0.14, 1.08, 0.14);
		}
		for (side in [-1,1]) {
			var lamp:Mesh3D = piece(cone(1, 8), 0xffbd57, 1.16 + side * 0.62, 0.995, 3.77, 0.095, 0.2, 0.095);
			lamp.material.emissive = 0xff9338;
			lamp.material.emissiveIntensity = 2;
		}
	}

	private static function mask(kind:Int):Texture3D {
		var size:Int = 64;
		var bytes:Bytes = Bytes.alloc(size * size * 4);
		for (row in 0...size) for (col in 0...size) {
			var x:Float = (col + 0.5) / 32 - 1, y:Float = 1 - (row + 0.5) / size;
			var shade:Int = 0;
			if (kind == 0) {
				for (i in -2...3) {
					var t:Float = y / (0.98 - Math.abs(i) * 0.16);
					if (t < 1 && Math.abs(x - i * (0.075 + 0.36 * t * t)) < (1 - t) * 0.14 + 0.018)
						shade = Std.int(122 + 133 * y);
				}
			} else {
				var dy:Float = kind == 1 ? (y - 0.79) * 2 : y * 2 - 1;
				var r:Float = Math.sqrt(x*x + dy*dy);
				var a:Float = Math.atan2(dy,x);
				if (kind == 1) {
					if (y < 0.8 && Math.abs(x) < 0.045) shade = 116;
					if (r < 0.29 + 0.085 * Math.cos(5 * a)) shade = r < 0.105 ? 165 : 255;
				} else if (r < 0.97 && Math.abs(a) > 0.17) shade = Std.int(222 + 29 * Math.cos(a * 9) * r);
			}
			// 透明区也延续邻近的底色，避免线性过滤和多级纹理在裁剪边缘混入黑色。
			var alpha:Int = shade == 0 ? 0 : 255;
			if (shade == 0) shade = kind == 0 ? Std.int(122 + 133 * y) : kind == 1 ? (y < 0.6 ? 116 : 255) : 222;
			var index:Int = (row * size + col) * 4;
			bytes.set(index,shade);
			bytes.set(index+1,shade);
			bytes.set(index+2,shade);
			bytes.set(index+3,alpha);
		}
		return new Texture3D(size,size,bytes,33071,33071,true,9987);
	}

	private static function cutout(texture:Texture3D):Material3D {
		var material:Material3D = new Material3D();
		material.texture = texture;
		material.alphaCutoff = 0.38;
		material.lit = false;
		return material;
	}

	private function buildPlants():Void {
		if (_blades == null) {
			_blades = mask(0);
			_petals = mask(1);
			_leaves = mask(2);
		}
		_grass = new BillboardBatch3D(cutout(_blades), 360);
		_flowers = new BillboardBatch3D(cutout(_petals), 96);
		_grass.windResponse = 1;
		_flowers.windResponse = 0.75;
		_shore.addChild(_grass);
		_shore.addChild(_flowers);
		for (i in 0...360) {
			var a:Float = i * 2.399963;
			var r:Float = Math.sqrt((i+0.5)/360);
			var x:Float = -0.7 + 3.65 * r * Math.cos(a), z:Float = -1.2 + 2.47 * r * Math.sin(a);
			if ((x + 1.08)*(x + 1.08) + (z + 0.94)*(z + 0.94) < 0.83 || (x > 0.37 && x < 1.95 && z > 0.3)) continue;
			var h:Float = 0.25 + ((i * 11) % 17) * 0.018;
			_grass.add(x,0.63,z,h*0.96,h,[0x9cd943,0x5fc052,0x58aa40,0xc1d854][i % 4]);
			if (i % 4 == 0) _flowers.add(x+0.03,0.63,z+0.05,0.44,h+0.19,i % 8 == 0 ? 0xffbc37 : 0xfff6da);
		}
		_pads = new DecalBatch3D(cutout(_leaves), 28);
		_scene.addChild(_pads);
		_pads.offset = 0.042;
		for (i in 0...28) {
			var a:Float = i * 2.399963;
			var r:Float = 0.46 + (i % 7) * 0.25;
			var d:Float = 0.33 + ((i * 13) % 9) * 0.046;
			_pads.add((i % 2 == 0 ? -4.35 : 4.05) + r * Math.cos(a), 0, 2.68 + r * Math.sin(a),
				0,1,0,d,d,i*137, i % 3 == 0 ? 0x93c659 : 0x52a366);
		}
	}

	public function apply(s:LakeSettings):Void {
		_grass.visible = _flowers.visible = s.billboard;
		_pads.visible = s.decal && s.water;
		_scene.wind = s.wind > 0 ? _wind : null;
		_wind.strength = s.wind / 100;
		_water.visible = s.water;
		_water.waveStrength = s.waves / 1000;
		if (s.water && s.reflection) {
			if (_water.reflection == null) _water.enableReflection(_scene, _shore, 480, 270, s.interval);
			else _water.reflection.interval = s.interval;
		} else _water.disableReflection();
		if (s.ripple && !_ripples) {
			_water.ripple(-1.65,3.5);
			_age = 0;
		}
		if (!s.ripple) _water.clearRipple();
		_ripples = s.ripple;
		update(0);
		_scene.requestRender();
	}

	public function pulse(x:Float, z:Float):Void {
		if (!_water.visible || !_ripples) return;
		_water.ripple(x,z);
		_age = 0;
		_scene.requestRender();
	}

	public function update(dt:Float):Void {
		_wind.update(dt);
		if (!_water.visible) return;
		if (_ripples) {
			_age += dt;
			if (_age >= 2.4) {
				_pulse++;
				pulse(_pulse % 2 == 0 ? -1.65 : 2.82, _pulse % 2 == 0 ? 3.5 : 2.25);
			}
		}
		_water.update(dt,_camera);
	}

	public function dispose():Void {
		_water.disableReflection();
		_scene.wind = null;
	}
}
