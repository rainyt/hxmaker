package hx.display3d;

import hx.geom.Bounds3D;
import hx.geom.Matrix3D;
import hx.geometry3d.Geometry3D;
import hx.geometry3d.GeometryLod3D;
import hx.material3d.Material3D;

/** 共享静态几何的网格。color 是当前材质颜色的快捷属性。 */
@:allow(hx.display3d.MeshChunk3D)
class Mesh3D extends Node3D {
	public var geometry(default, null):Geometry3D;
	/** 可选的静态几何细节层次。实例组整体选档。 */
	public var lod(default, set):GeometryLod3D;
	public var lodLevel(default, null):Int = 0;
	@:noCompletion public var drawGeometry(default, null):Geometry3D;
	@:noCompletion public var lodVersion(default, null):Int = 0;
	private var _lodReady:Bool = false;

	private function set_lod(value:GeometryLod3D):GeometryLod3D {
		if (value != null && (value.geometryAt(0) != geometry || skinBinding != null || (this is StaticBatch3D)))
			throw "LOD 必须与原几何匹配，且不能用于蒙皮或已烘焙网格";
		if (lod == value) return value;
		if (instances != null && (lod == null || value == null)) {
			instances.trackScale(value != null || billboard != null);
			_instanceVersion = -1;
		}
		_lodReady = false;
		lodLevel = 0;
		drawGeometry = geometry;
		lodVersion++;
		return lod = value;
	}

	@:allow(hx.render3d.RenderQueue3D)
	private function selectLod(pixels:Float):Void {
		var level:Int = lod.select(pixels, _lodReady ? lodLevel : -1);
		_lodReady = true;
		if (level != lodLevel) {
			lodLevel = level;
			drawGeometry = lod.geometryAt(level);
			lodVersion++;
		}
	}
	public var material(default, set):Material3D;
	public var color(get, set):Int;
	@:allow(hx.display3d.BillboardBatch3D) @:noCompletion public var billboard(default, null):BillboardBatch3D;
	@:allow(hx.display3d.DecalBatch3D) @:noCompletion public var decal(default, null):Bool = false;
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

	/** 刚性蒙皮替换烘焙几何，同步绘制几何并让 LOD 重新判断。 */
	@:allow(hx.display3d.Model3D)
	private function setRigidGeometry(value:Geometry3D):Void {
		if (geometry == value) return;
		geometry = value;
		drawGeometry = value;
		_lodReady = false;
		lodVersion++;
	}
	public var frustumCulling(default, set):Bool = true;

	private function set_frustumCulling(value:Bool):Bool {
		if (value != frustumCulling && parent != null && parent.spatialIndex != null) parent.spatialIndex.invalidate();
		return frustumCulling = value;
	}

	private var _bounds:Bounds3D = new Bounds3D();
	private var _boundsVersion:Int = -1;
	@:allow(hx.render3d.RenderQueue3D) private var _sortDepth:Float;

	public function new(geometry:Geometry3D, color:Int = 0xffffff, material:Material3D = null) {
		super();
		if (geometry == null) throw "三维网格缺少几何数据";
		this.geometry = drawGeometry = geometry;
		this.material = material == null ? new Material3D(color) : material;
	}

	private function set_material(value:Material3D):Material3D {
		if (value == null) throw "三维网格缺少材质";
		if (value != material) notifyBoundsChanged();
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
				if (billboard != null) {
					// 面片的锚点包含在静态包围盒内，额外覆盖任意相机朝向和最大风偏移。
					var m:Array<Float> = world.rawData;
					var sx:Float = m[0]*m[0] + m[1]*m[1] + m[2]*m[2];
					var sy:Float = m[4]*m[4] + m[5]*m[5] + m[6]*m[6];
					_bounds.expand(1.62 * instances.maxScale * Math.sqrt(Math.max(sx, sy)));
				}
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
