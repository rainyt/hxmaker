package;

import hx.display3d.*;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;
import hx.light.Environment3D;
import hx.material3d.Material3D;
import hx.scene3d.Prefab3D;
import hx.scene3d.SceneAsset3D;
import hx.scene3d.SceneInteraction3D;

/** 示例只提供编辑素材，场景格式中没有树木、房屋或交互规则。 */
class Highland {
	private static var _box:Geometry3D = Geometry3D.box();

	private static function block(parent:Node3D, color:Int, x:Float, y:Float, z:Float, w:Float, h:Float, d:Float):Mesh3D {
		var mesh:Mesh3D = new Mesh3D(_box, color);
		mesh.pickable = false;
		mesh.setPosition(x, y, z);
		mesh.setScale(w, h, d);
		parent.addChild(mesh);
		return mesh;
	}

	public static function pine():Prefab3D {
		var root:Node3D = new Node3D();
		root.name = "松树";
		SceneInteraction3D.box(root, "树干", new Vector3D(0.26, 1.5, 0.26), new Vector3D(0, 0.55, 0));
		block(root, 0x835843, 0, 0.31, 0, 0.17, 0.62, 0.17);
		var vertices:Array<Float> = [];
		for (i in 0...8) {
			var a:Float = i * Math.PI / 4, b:Float = (i + 1) * Math.PI / 4;
			var ax:Float = Math.cos(a), az:Float = Math.sin(a), bx:Float = Math.cos(b), bz:Float = Math.sin(b);
			for (v in [ax, 0., az, 1., 0., 1., 0., 1., bx, 0., bz, 1., ax, 0., az, 1., bx, 0., bz, 1., 0., 0., 0., 1.])
				vertices.push(v);
		}
		var crown:Geometry3D = new Geometry3D(vertices);
		var needles:Material3D = new Material3D(0x248068);
		for (i in 0...3) {
			var mesh:Mesh3D = new Mesh3D(crown, 0xffffff, needles);
			mesh.pickable = false;
			mesh.y = 0.33 + i * 0.36;
			mesh.rotationY = i * 22.5;
			var radius:Float = 0.62 - i * 0.115;
			mesh.setScale(radius, 0.98 - i * 0.08, radius);
			root.addChild(mesh);
		}
		return Prefab3D.capture(root, ["tree" => root]);
	}

	public static function scene(tree:Prefab3D):SceneAsset3D {
		var scene:Scene3D = new Scene3D();
		scene.autoRender = false;
		var env:Environment3D = new Environment3D();
		env.ambientIntensity = 0.67;
		env.sun.direction.setTo(0.6, -1, -0.32);
		env.sun.shadows = true;
		env.sun.shadowResolution = 1024;
		env.sun.shadowExtent = 24;
		env.sun.softShadows = true;
		env.sun.shadowStrength = 0.48;
		scene.environment = env;
		var camera:Camera3D = new Camera3D();
		camera.orthographicHeight = 13.8;
		camera.setPosition(9, 15, 20);
		camera.lookAt(new Vector3D(0, 0.7, 0));
		scene.addChild(camera);
		var heights:Array<Float> = [];
		for (row in 0...49) {
			for (column in 0...65) {
				var x:Float = column * 0.25 - 8, z:Float = row * 0.25 - 6;
				var ridge:Float = Math.exp(-((x + 3) * (x + 3) + (z + 3) * (z + 3)) / 12);
				var edge:Float = Math.min(1, Math.min(8 - Math.abs(x), 6 - Math.abs(z)));
				heights.push(edge * (0.26 + 1.65 * ridge + 0.12 * Math.sin(x * 1.4 + z) + 0.09 * Math.cos(z * 1.7)));
			}
		}
		var terrain:Terrain3D = new Terrain3D(64, 48, 0.25, 8, heights, new Material3D(0x8eb774));
		terrain.name = "高地";
		terrain.setPosition(-8, 0, -6);
		SceneInteraction3D.terrain(terrain, "地面");
		scene.addChild(terrain);
		block(scene.root, 0x946e51, 0, -0.30, 0, 16, 0.58, 12);
		block(scene.root, 0x455362, 0, -0.68, 0, 16.08, 0.24, 12.08);
		var grove:Node3D = new Node3D();
		grove.name = "预制体实例";
		terrain.addChild(grove);
		for (i in 0...32) {
			var x:Float = 1 + (i * 3.41) % 14;
			var z:Float = 1 + (i * 6.17) % 10;
			if (x > 5 && x < 12 && z > 3 && z < 8.5) continue;
			if (Math.abs(x - 8) < 1 && Math.abs(z - 9.3) < 1) continue;
			var anchor:Node3D = grove.addChild(new Node3D());
			tree.instantiate(anchor);
			var scale:Float = 0.62 + (i * 0.37) % 0.62;
			anchor.setScale(scale, scale, scale);
			anchor.setPosition(x, terrain.heightAt(x, z), z);
		}
		var lodge:Node3D = new Node3D();
		lodge.name = "山屋";
		lodge.setPosition(8, terrain.heightAt(8, 5), 5);
		terrain.addChild(lodge);
		SceneInteraction3D.box(lodge, "山屋", new Vector3D(3.5, 2.65, 2.45), new Vector3D(0, 0.92, 0));
		SceneInteraction3D.box(lodge, "山屋门前", new Vector3D(1.65, 2.6, 1.45), new Vector3D(0, 0.7, 2.15), true);
		SceneInteraction3D.marker(lodge, "山屋入口", new Vector3D(0, 0, 2.15));
		block(lodge, 0x985b3c, 0, 0.05, 0, 3.5, 0.48, 2.45);
		block(lodge, 0xffdaa1, 0, 0.92, 0, 3.12, 1.38, 2.15);
		var gable:Geometry3D = new Geometry3D([0., 0., -1.075, 1., 0., 0.79, 0., 1., 0., 0., 1.075, 1.]);
		for (side in [-1, 1]) {
			var panel:Mesh3D = new Mesh3D(gable, 0xffdaa1);
			panel.setPosition(side * 1.56, 1.61, 0);
			panel.rotationY = side < 0 ? 180 : 0;
			panel.pickable = false;
			lodge.addChild(panel);
			var roof:Mesh3D = block(lodge, 0xc55232, 0, 1.99, side * 0.69, 3.64, 0.18, 1.73);
			roof.rotationX = side * 32;
			block(lodge, 0x204353, side * 0.97, 1, 1.09, 0.57, 0.56, 0.08);
			block(lodge, 0xffc167, side * 0.97, 1, 1.14, 0.41, 0.4, 0.04).material.lit = false;
		}
		block(lodge, 0x7e4831, 0, 0.78, 1.09, 0.58, 1.04, 0.12);
		block(lodge, 0x67534e, -1.02, 2.29, -0.48, 0.39, 1.06, 0.43);
		var ids:Map<String, Node3D> = ["camera" => camera, "terrain" => terrain, "grove" => grove, "lodge" => lodge];
		return SceneAsset3D.capture(scene, camera, ids);
	}
}
