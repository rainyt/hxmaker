package;

import hx.collision3d.BoxCollider3D;
import hx.collision3d.CollisionWorld3D;
import hx.display3d.Camera3D;
import hx.display3d.InstancedMesh3D;
import hx.display3d.Mesh3D;
import hx.display3d.Node3D;
import hx.display3d.Scene3D;
import hx.geom.Matrix3D;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;
import hx.light.Environment3D;
import hx.material3d.Material3D;
import hx.navigation3d.NavEdge3D;
import hx.navigation3d.NavGraph3D;
import hx.navigation3d.NavGrid3D;
import hx.navigation3d.NavMap3D;
import hx.navigation3d.NavNode3D;
import hx.navigation3d.NavPath3D;
import hx.navigation3d.NavPathStatus3D;

/** 一块场地共用两套导航数据，闸门开关同时控制显示、实体碰撞和通行规则。 */
class NavigationCourse {
	public static inline var RADIUS:Float = 0.26;
	private static inline var FLOOR_Y:Float = 0.002;
	private static inline var COLUMNS:Int = 17;
	private static inline var ROWS:Int = 11;
	private static inline var ROUTE:Int = 0x50f3c3;
	private static inline var PASSED:Int = 0x398880;

	public var scene(default, null):Scene3D = new Scene3D();
	public var camera(default, null):Camera3D = new Camera3D();
	public var world(default, null):CollisionWorld3D = new CollisionWorld3D();
	public var actor(default, null):Node3D = new Node3D();
	public var map(default, null):NavMap3D;
	public var grid(default, null):NavGrid3D;
	public var start(default, null):NavNode3D;
	public var finish(default, null):NavNode3D;

	private var _doors:Array<Gate> = [];
	private var _box:Geometry3D = Geometry3D.box();
	private var _pointMatrix:Matrix3D = new Matrix3D();
	private var _segmentMatrix:Matrix3D = new Matrix3D();
	private var _lines:InstancedMesh3D;
	private var _dots:InstancedMesh3D;
	private var _goal:Node3D = new Node3D();
	private var _passed:Int = 0;
	private var _pathOffset:Int = 0;

	public function new(waypoints:Bool) {
		camera.orthographicHeight = 10.9;
		camera.setPosition(0, 17, 11);
		camera.lookAt(new Vector3D(0, 0.15, 0));
		scene.addChild(camera);
		var light:Environment3D = new Environment3D();
		light.ambientIntensity = 0.62;
		light.sun.direction.setTo(0.48, -1, 0.36);
		light.sun.shadows = true;
		light.sun.shadowExtent = 22;
		light.sun.shadowResolution = 1024;
		light.sun.shadowStrength = 0.45;
		light.sun.softShadows = true;
		scene.environment = light;
		if (!waypoints) {
			grid = new NavGrid3D(COLUMNS, ROWS, 1, new Vector3D(-8, FLOOR_Y, -5));
			map = grid;
			start = grid.cell(1, 5);
			finish = grid.cell(15, 5);
		}
		buildFloor();
		buildWalls();
		if (waypoints) buildGraph();
		_lines = instances(_box, COLUMNS * ROWS, false);
		_dots = instances(Geometry3D.sphere(0.095, 12, 6), COLUMNS * ROWS, false);
		buildMarkers();
	}

	private function box(parent:Node3D, color:Int, x:Float, y:Float, z:Float, w:Float, h:Float, d:Float):Mesh3D {
		var mesh:Mesh3D = new Mesh3D(_box, color);
		mesh.setPosition(x, y, z);
		mesh.setScale(w, h, d);
		parent.addChild(mesh);
		return mesh;
	}

	private function instances(geometry:Geometry3D, capacity:Int, lit:Bool):InstancedMesh3D {
		var material:Material3D = new Material3D();
		material.lit = lit;
		var batch:InstancedMesh3D = new InstancedMesh3D(geometry, material, capacity);
		batch.castShadow = lit;
		scene.addChild(batch);
		return batch;
	}

	private function place(batch:InstancedMesh3D, x:Float, y:Float, z:Float, color:Int):Void {
		var m:Array<Float> = _pointMatrix.rawData;
		m[12] = x;
		m[13] = y;
		m[14] = z;
		batch.addInstance(_pointMatrix, color);
	}

	private function buildFloor():Void {
		box(scene.root, 0x233948, 0, -0.24, 0, COLUMNS + 0.18, 0.32, ROWS + 0.18);
		var tiles:InstancedMesh3D = instances(Geometry3D.box(0.973, 0.08, 0.973), COLUMNS * ROWS, true);
		for (row in 0...ROWS) {
			for (column in 0...COLUMNS) {
				var color:Int = (row + column) % 2 == 0 ? 0x476178 : 0x425b71;
				place(tiles, column - 8, -0.04, row - 5, color);
			}
		}
		var floor:BoxCollider3D = world.add(new BoxCollider3D(COLUMNS, 0.4, ROWS));
		floor.offset.y = -0.2;
	}

	private function wall(column:Int, row:Int, width:Int, depth:Int):Void {
		var x:Float = column - 8 + (width - 1) * 0.5, z:Float = row - 5 + (depth - 1) * 0.5;
		var height:Float = column == 8 ? 0.85 : 0.58;
		var mesh:Mesh3D = box(scene.root, 0x213246, x, height * 0.5, z, width - 0.04, height, depth - 0.04);
		world.add(new BoxCollider3D(1, 1, 1, mesh));
		box(scene.root, 0x60768b, x, height, z, width - 0.14, 0.055, depth - 0.14);
		if (grid != null) {
			for (r in row...(row + depth))
				for (c in column...(column + width)) grid.setBlocked(c, r, true);
		}
	}

	private function buildWalls():Void {
		wall(8, 0, 1, 1);
		wall(8, 2, 1, 3);
		wall(8, 6, 1, 3);
		wall(8, 10, 1, 1);
		wall(3, 2, 2, 2);
		wall(2, 7, 3, 1);
		wall(12, 3, 3, 1);
		wall(12, 7, 2, 2);
		for (row in [1, 5, 9]) {
			var z:Float = row - 5;
			var panel:Mesh3D = box(scene.root, 0xf06846, 0, 0.45, z, 0.88, 0.9, 0.96);
			var collider:BoxCollider3D = world.add(new BoxCollider3D(1, 1, 1, panel));
			var strip:Mesh3D = box(scene.root, 0x55efcc, 0, 0.012, z, 0.5, 0.014, 0.95);
			strip.material.lit = false;
			strip.castShadow = false;
			panel.visible = collider.enabled = false;
			for (x in [-0.24, 0., 0.24])
				box(panel, 0xffc38c, x, 0.51, 0, 0.1, 0.025, 0.65).material.lit = false;
			_doors.push({row: row, panel: panel, collider: collider, strip: strip, links: []});
		}
	}

	/** 横向通路的中间一段由门控制。左右各有两条纵向通路供角色绕行。 */
	private function buildGraph():Void {
		var graph:NavGraph3D = new NavGraph3D();
		map = graph;
		var previous:Array<NavNode3D> = [];
		var guides:InstancedMesh3D = instances(_box, 32, false);
		var nodes:InstancedMesh3D = instances(Geometry3D.sphere(0.135, 12, 6), 18, false);
		for (gate in _doors) {
			var lane:Array<NavNode3D> = [];
			for (column in [1, 5, 7, 9, 11, 15]) {
				var point:Vector3D = new Vector3D(column - 8, FLOOR_Y, gate.row - 5);
				var node:NavNode3D = graph.addNode(point);
				var index:Int = lane.length;
				if (index > 0) {
					var edges:Array<NavEdge3D> = graph.connectBoth(lane[index - 1], node);
					if (column == 9) gate.links = edges;
					segment(guides, lane[index - 1].position, point, 0.014, 0.034, 0x8daec6);
				}
				if (previous.length > 0 && column != 7 && column != 9) {
					graph.connectBoth(previous[index], node);
					segment(guides, previous[index].position, point, 0.014, 0.034, 0x8daec6);
				}
				place(nodes, point.x, 0.01, point.z, 0xc6dcea);
				lane.push(node);
			}
			if (gate.row == 5) {
				start = lane[0];
				finish = lane[lane.length - 1];
			}
			previous = lane;
		}
	}

	private function buildMarkers():Void {
		scene.addChild(actor);
		box(actor, 0x122b48, 0, 0.16, 0, 0.47, 0.28, 0.45);
		box(actor, 0xe4f2fa, 0, 0.46, 0, 0.57, 0.4, 0.54);
		box(actor, 0x142e47, 0, 0.51, -0.27, 0.45, 0.16, 0.055);
		box(actor, 0x42ffdc, 0, 0.51, -0.306, 0.26, 0.06, 0.022).material.lit = false;
		box(actor, 0x04cfa6, 0, 0.674, -0.13, 0.33, 0.03, 0.12).material.lit = false;
		scene.addChild(_goal);
		box(_goal, 0xffd16a, 0, 0.08, 0, 0.53, 0.12, 0.53).rotationY = 45;
		box(_goal, 0xffdf92, 0, 0.47, 0, 0.07, 0.8, 0.07);
		box(_goal, 0xffbe4d, 0.19, 0.81, 0, 0.42, 0.31, 0.08).material.lit = false;
	}

	public inline function closed(index:Int):Bool return _doors[index].collider.enabled;

	public function setClosed(index:Int, value:Bool):Bool {
		var gate:Gate = _doors[index];
		if (gate.collider.enabled == value) return true;
		// 角色占用门口时拒绝落闸，避免碰撞推出把角色挤到另一侧。
		if (value && Math.abs(actor.x) < 0.5 + RADIUS && Math.abs(actor.z - gate.panel.z) < 0.5 + RADIUS) return false;
		gate.collider.enabled = value;
		gate.panel.visible = value;
		gate.strip.visible = !value;
		if (grid != null) grid.setBlocked(8, gate.row, value);
		else for (edge in gate.links) edge.enabled = !value;
		return true;
	}

	/** 点击投影到地面，网格取所在格，路点模式只接受附近的既有路点。 */
	public function pick(x:Float, y:Float, width:Float, height:Float):NavNode3D {
		var ray:hx.geom.Ray3D = camera.screenRay(x, y, width, height);
		var origin:Vector3D = ray.origin, direction:Vector3D = ray.direction;
		var point:Vector3D = ray.at(-origin.y / direction.y);
		if (grid != null) return grid.cellAt(point.x, point.z);
		return map.nearest(point, 0.72);
	}

	private function segment(batch:InstancedMesh3D, a:Vector3D, b:Vector3D, y:Float, width:Float, color:Int):Void {
		var dx:Float = b.x - a.x, dz:Float = b.z - a.z;
		var length:Float = Math.sqrt(dx * dx + dz * dz);
		if (length < 1e-6) return;
		var m:Array<Float> = _segmentMatrix.rawData;
		m[0] = dx;
		m[2] = dz;
		m[5] = 0.018;
		m[8] = -dz * width / length;
		m[10] = dx * width / length;
		m[12] = (a.x + b.x) * 0.5;
		m[13] = y;
		m[14] = (a.z + b.z) * 0.5;
		batch.addInstance(_segmentMatrix, color);
	}

	/** 仅在新查询或失效时重建线段，经过路点后只更新实例颜色。 */
	public function showPath(path:NavPath3D, goal:NavNode3D):Void {
		_lines.clearInstances();
		_dots.clearInstances();
		_goal.visible = goal != null;
		if (goal != null) {
			var target:Vector3D = goal.position;
			_goal.setPosition(target.x, 0, target.z);
		}
		if (path == null || !path.isCurrent || path.status != FOUND) return;
		var points:Array<Vector3D> = path.points;
		var last:Vector3D = new Vector3D(actor.x, actor.y, actor.z);
		segment(_lines, last, points[0], 0.05, 0.103, ROUTE);
		_pathOffset = _lines.count;
		_passed = 0;
		for (i in 0...points.length) {
			var point:Vector3D = points[i];
			if (i > 0) segment(_lines, last, point, 0.05, 0.103, ROUTE);
			place(_dots, point.x, 0.095, point.z, ROUTE);
			last = point;
		}
	}

	public function progress(index:Int):Void {
		while (_passed < index && _passed < _dots.count) {
			_dots.setColorAt(_passed, PASSED);
			var line:Int = _passed + _pathOffset - 1;
			if (line >= 0) _lines.setColorAt(line, PASSED);
			_passed++;
		}
		if (_dots.count > 0 && _passed == _dots.count) _goal.visible = false;
	}

	public function dispose():Void {
		map.dispose();
		world.dispose();
		scene.dispose();
	}
}

private typedef Gate = {
	var row:Int;
	var panel:Mesh3D;
	var strip:Mesh3D;
	var collider:BoxCollider3D;
	var links:Array<NavEdge3D>;
}
