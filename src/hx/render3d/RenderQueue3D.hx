package hx.render3d;

import haxe.ds.ArraySort;
import hx.display3d.Mesh3D;
import hx.display3d.Node3D;
import hx.geom.Bounds3D;
import hx.geom.Frustum3D;
import hx.geom.Matrix3D;

/** 每个视图复用一个队列。不透明物体保留遍历顺序，透明物体由远及近。 */
class RenderQueue3D {
	public var opaque(default, null):Array<Mesh3D> = [];
	public var transparent(default, null):Array<Mesh3D> = [];
	public var culled(default, null):Array<Mesh3D> = [];
	/** 独立于主相机的方向光投影列表。 */
	public var casters(default, null):Array<Mesh3D> = [];
	public var visibleCount(default, null):Int = 0;
	public var culledCount(default, null):Int = 0;
	private var _lightFrustum:Frustum3D;
	private var _shadows:Bool;
	private var _lit:Bool;
	private var _secondary:Bool;
	private var _pixelScale:Float;
	private var _viewHeight:Int;
	private var _verticalRow:Int;
	public var lodMeshes(default, null):Int = 0;
	public var lodSavedTriangles(default, null):Int = 0;
	private var _frustum:Frustum3D = new Frustum3D();

	#if hxmaker_3d_profile
	public var spatialTests(default, null):Int = 0;
	public var spatialSkipped(default, null):Int = 0;
	public var spatialRefits(default, null):Int = 0;
	public var spatialBuilds(default, null):Int = 0;
	public var visitedNodes(default, null):Int = 0;
	public var worldUpdates(default, null):Int = 0;
	#end

	public function new() {}

	public function collect(root:Node3D, viewProjection:Matrix3D, lightVP:Matrix3D = null, viewHeight:Int = 0, clockwise:Bool = false, lit:Bool = true, secondary:Bool = false):Void {
		_secondary = secondary;
		_lit = lit;
		#if hxmaker_3d_profile
		visitedNodes = worldUpdates = spatialTests = spatialSkipped = spatialRefits = spatialBuilds = 0;
		#end
		visibleCount = culledCount = lodMeshes = lodSavedTriangles = 0;
		_verticalRow = clockwise ? 0 : 1;
		_viewHeight = viewHeight;
		_pixelScale = -1;
		_shadows = lightVP != null;
		if (_shadows) {
			if (_lightFrustum == null) _lightFrustum = new Frustum3D();
			_lightFrustum.update(lightVP);
		}
		if (casters.length > 0) casters.resize(0);
		opaque.resize(0);
		transparent.resize(0);
		culled.resize(0);
		_frustum.update(viewProjection);
		visit(root, viewProjection.rawData);
		if (transparent.length > 1) ArraySort.sort(transparent, farToNear);
	}

	private function visit(node:Node3D, vp:Array<Float>):Void {
		if (!node.visible) return;
		#if hxmaker_3d_profile
		visitedNodes++;
		var before:Int = node.worldVersion;
		#end
		var world:Matrix3D = node.updateWorld();
		#if hxmaker_3d_profile
		if (before != node.worldVersion) worldUpdates++;
		#end
		if (node is Mesh3D) {
			var mesh:Mesh3D = cast node;
			var alpha:Float = mesh.material.alpha;
			var count:Int = mesh.instances == null ? mesh.sourceCount : mesh.instances.count;
			if (alpha > 0 && count > 0) {
				var box:Bounds3D = mesh.updateBounds(world);
				var solid:Bool = alpha == 1 && !mesh.material.blendTextureAlpha;
				// 主相机外的网格也可能投影到可见区域，两次裁剪共享一次变换和包围盒。
				var casts:Bool = _shadows && solid && mesh.castShadow && (!mesh.frustumCulling || _lightFrustum.intersects(box));
				var inside:Bool = !mesh.frustumCulling || _frustum.intersects(box);
				if (mesh.lod != null && !_secondary && (inside || casts)) {
					if (_pixelScale < 0) {
						var row:Int = _verticalRow;
						_pixelScale = _viewHeight * Math.sqrt(vp[row]*vp[row] + vp[row+4]*vp[row+4] + vp[row+8]*vp[row+8]);
					}
					var w:Float = vp[3] * box.x + vp[7] * box.y + vp[11] * box.z + vp[15];
					var radius:Float = Math.max(box.halfX, Math.max(box.halfY, box.halfZ));
					if (mesh.instances != null) {
						// 使用单个实例的代表尺寸，不让组内的间距放大投影像素数。
						var b:Bounds3D = mesh.geometry.bounds;
						var t:Array<Float> = world.rawData;
						var k:Float = Math.max(Math.abs(t[0])+Math.abs(t[4])+Math.abs(t[8]),
							Math.max(Math.abs(t[1])+Math.abs(t[5])+Math.abs(t[9]), Math.abs(t[2])+Math.abs(t[6])+Math.abs(t[10])));
						radius = Math.max(b.halfX, Math.max(b.halfY, b.halfZ)) * k * mesh.instances.maxScale;
					}
					mesh.selectLod(_pixelScale <= 0 || w <= 0 ? Math.POSITIVE_INFINITY : _pixelScale * radius / w);
					if (inside && mesh.lodLevel > 0) {
						lodMeshes += count;
						lodSavedTriangles += Std.int((mesh.geometry.elementCount - mesh.drawGeometry.elementCount) / 3) * count;
					}
				}
				if (_lit && mesh.material.useVertexColor && mesh.material.lit && mesh.drawGeometry.hasVertexAlpha) solid = false;
				if (casts && solid) casters.push(mesh);
				if (!inside) {
					culledCount += count;
					if (!_secondary) culled.push(mesh);
				} else if (solid) {
					visibleCount += count;
					opaque.push(mesh);
				} else {
					// 透视和正交投影的裁剪空间 Z 均随相机深度单调递增。
					mesh._sortDepth = box.x * vp[2] + box.y * vp[6] + box.z * vp[10] + vp[14];
					visibleCount += count;
					transparent.push(mesh);
				}
			}
		}
		// 父网格的包围盒不包含子节点，父网格被裁掉时仍要继续遍历。
		if (node.spatialIndex != null) {
			var index:SpatialIndex3D = node.spatialIndex;
			var ids:Array<Int> = index.query(_frustum, _shadows ? _lightFrustum : null);
			culledCount += index.skipped;
			#if hxmaker_3d_profile
			worldUpdates += index.worldUpdates;
			spatialSkipped += index.skipped;
			spatialTests += index.tested;
			spatialRefits += index.refitted;
			if (index.rebuilt) spatialBuilds++;
			#end
			if (ids != null) {
				for (id in ids) visit(node.getChildAt(id), vp);
				return;
			}
		}
		for (i in 0...node.numChildren) visit(node.getChildAt(i), vp);
	}

	private static function farToNear(a:Mesh3D, b:Mesh3D):Int {
		return a._sortDepth > b._sortDepth ? -1 : a._sortDepth < b._sortDepth ? 1 : 0;
	}
}
