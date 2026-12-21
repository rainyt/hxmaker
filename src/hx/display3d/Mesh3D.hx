package hx.display3d;

import hx.geom.Bounds3D;
import hx.geom.Matrix3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;

/** 共享静态几何的网格。color 是当前材质颜色的快捷属性。 */
class Mesh3D extends Node3D {
	public var geometry(default, null):Geometry3D;
	public var material(default, set):Material3D;
	public var color(get, set):Int;
	public var pickable:Bool = true;
	public var castShadow:Bool = true;
	@:allow(hx.display3d.InstancedMesh3D) public var instances(default, null):hx.display3d.InstancedMesh3D.InstanceData3D;
	@:allow(hx.display3d.StaticBatch3D) public var sourceCount(default, null):Int = 1;
	private var _instanceVersion:Int = -1;
	@:allow(hx.display3d.Model3D) public var skinBinding(default, null):hx.animation3d.SkinBinding3D;
	/** 原网格在共享顶点缓冲中的位置，供部分可见时按区间提交。 */
	@:allow(hx.display3d.Model3D) @:noCompletion public var skinBatch(default, null):hx.render3d.SkinBatch3D;
	@:allow(hx.display3d.Model3D) @:noCompletion public var batchIndex(default, null):Int = 0;
	private var _skinVersion:Int = -1;
	public var frustumCulling:Bool = true;

	private var _bounds:Bounds3D = new Bounds3D();
	private var _boundsVersion:Int = -1;
	@:allow(hx.render3d.RenderQueue3D) private var _sortDepth:Float;

	public function new(geometry:Geometry3D, color:Int = 0xffffff, material:Material3D = null) {
		super();
		if (geometry == null) throw "三维网格缺少几何数据";
		this.geometry = geometry;
		this.material = material == null ? new Material3D(color) : material;
	}

	private function set_material(value:Material3D):Material3D {
		if (value == null) throw "三维网格缺少材质";
		return material = value;
	}

	private inline function get_color():Int {
		return material.color;
	}

	private inline function set_color(value:Int):Int {
		return material.color = value;
	}

	/** 与节点共用的只读包围盒，下一次查询可能更新其中的数值。 */
	public function getWorldBounds():Bounds3D {
		updateAncestors();
		return updateBounds(_world);
	}

	/** 遍历时世界矩阵已经更新，直接按版本复用包围盒。 */
	@:noCompletion public inline function updateBounds(world:Matrix3D):Bounds3D {
		if (_boundsVersion != worldVersion || (instances != null && _instanceVersion != instances.transformVersion) || (skinBinding != null && _skinVersion != skinBinding.skin.version)) {
			if (instances != null) {
				_bounds.transformFrom(instances.localBounds(geometry.bounds), world);
				_instanceVersion = instances.transformVersion;
			} else if (skinBinding == null) _bounds.transformFrom(geometry.bounds, world);
			else {
				skinBinding.updateBounds(world, _bounds);
				_skinVersion = skinBinding.skin.version;
			}
			_boundsVersion = worldVersion;
		}
		return _bounds;
	}
}
