package hx.render3d;

import haxe.ds.ObjectMap;
import hx.display3d.Mesh3D;
import hx.display3d.Node3D;
import hx.geom.Bounds3D;
import hx.geom.Frustum3D;
import hx.geom.Ray3D;
import hx.material3d.Material3D;

/** 容器的直属叶网格索引。包围盒树用于筛选，最终提交仍遵循原来的子节点顺序。 */
class SpatialIndex3D {
	private var _owner:Node3D;
	private var _tree:Branch3D;
	private var _leaves:ObjectMap<Node3D, Branch3D> = new ObjectMap();
	private var _ids:Array<Int> = [];
	private var _boxes:Array<Bounds3D> = [];
	private var _always:Array<Int> = [];
	private var _bits:Array<Int> = [];
	private var _result:Array<Int> = [];
	private var _rebuild:Bool = true;
	private var _worldVersion:Int = -1;
	private var _visibilityVersion:Int = -1;
	#if hxmaker_3d_profile
	public var worldUpdates(default, null):Int = 0;
	#end
	public var skipped(default, null):Int;
	public var tested(default, null):Int;
	public var rebuilt(default, null):Bool;
	public var refitted(default, null):Int;

	public function new(owner:Node3D) {
		_owner = owner;
	}

	/** 增删、层级或裁剪模式改变后，在下一次查询时集中重建。 */
	public function invalidate():Void {
		if (_rebuild) return;
		_rebuild = true;
		_tree = null;
		_leaves.clear();
		_boxes.resize(0);
	}

	/** 局部变换变化只标记叶块与祖先，保留树结构。 */
	public function moved(child:Node3D):Void {
		if (_rebuild) return;
		var branch:Branch3D = _leaves.get(child);
		while (branch != null && !branch.dirty) {
			branch.dirty = true;
			branch = branch.parent;
		}
	}

	private function prepare():Void {
		#if hxmaker_3d_profile
		worldUpdates = 0;
		#end
		rebuilt = _rebuild;
		refitted = tested = skipped = 0;
		if (_rebuild) {
			_ids.resize(0);
			_always.resize(0);
			_bits.resize(0);
			for (i in 0..._owner.numChildren) {
				if ((i & 31) == 0) _bits.push(0);
				var node:Node3D = _owner.getChildAt(i);
				// 子树、蒙皮网格及明确关闭裁剪的对象沿用普通遍历。
				if (node is Mesh3D && node.numChildren == 0) {
					var mesh:Mesh3D = cast node;
					if (mesh.frustumCulling && mesh.skinBinding == null) {
						_boxes[i] = refreshBounds(mesh);
						_ids.push(i);
						continue;
					}
				}
				_always.push(i);
			}
			_tree = _ids.length == 0 ? null : build(0, _ids.length, null);
			_rebuild = false;
		} else if (_tree != null) {
			var force:Bool = _worldVersion != _owner.worldVersion || _visibilityVersion != Material3D.visibilityVersion;
			if (force || _tree.dirty) refit(_tree, force);
		}
		_worldVersion = _owner.worldVersion;
		_visibilityVersion = Material3D.visibilityVersion;
	}

	private function build(start:Int, end:Int, parent:Branch3D):Branch3D {
		var branch:Branch3D = new Branch3D(start, end, parent);
		if (end - start <= 8) {
			for (i in start...end) _leaves.set(_owner.getChildAt(_ids[i]), branch);
			fitLeaf(branch, false);
			return branch;
		}
		var box:Bounds3D = branch.bounds;
		box.copyFrom(_boxes[_ids[start]]);
		for (i in (start + 1)...end) box.include(_boxes[_ids[i]]);
		var axis:Int = box.halfX >= box.halfY && box.halfX >= box.halfZ ? 0 : box.halfY >= box.halfZ ? 1 : 2;
		var center:Float = coordinate(box, axis);
		var mid:Int = start;
		for (i in start...end) {
			var id:Int = _ids[i];
			if (coordinate(_boxes[id], axis) >= center) continue;
			_ids[i] = _ids[mid];
			_ids[mid++] = id;
		}
		// 重叠或极不均匀的分布限制递归深度，避免链状退化。
		var margin:Int = (end - start) >> 3;
		if (mid <= start + margin || mid >= end - margin) mid = (start + end) >> 1;
		branch.left = build(start, mid, branch);
		branch.right = build(mid, end, branch);
		branch.count = branch.left.count + branch.right.count;
		return branch;
	}

	private static inline function coordinate(box:Bounds3D, axis:Int):Float {
		return axis == 0 ? box.x : axis == 1 ? box.y : box.z;
	}

	private inline function refreshBounds(mesh:Mesh3D):Bounds3D {
		#if hxmaker_3d_profile
		var version:Int = mesh.worldVersion;
		#end
		var box:Bounds3D = mesh.updateBounds(mesh.updateWorld());
		#if hxmaker_3d_profile
		if (version != mesh.worldVersion) worldUpdates++;
		#end
		return box;
	}

	private function fitLeaf(branch:Branch3D, refresh:Bool):Void {
		branch.count = 0;
		for (i in branch.start...branch.end) {
			var id:Int = _ids[i];
			var mesh:Mesh3D = cast _owner.getChildAt(id);
			if (refresh) _boxes[id] = refreshBounds(mesh);
			if (i == branch.start) branch.bounds.copyFrom(_boxes[id]);
			else branch.bounds.include(_boxes[id]);
			if (mesh.visible && mesh.material.alpha > 0)
				branch.count += mesh.instances == null ? mesh.sourceCount : mesh.instances.count;
		}
	}

	private function refit(branch:Branch3D, force:Bool):Void {
		if (!force && !branch.dirty) return;
		branch.dirty = false;
		if (branch.left == null) {
			fitLeaf(branch, true);
			refitted++;
		} else {
			refit(branch.left, force);
			refit(branch.right, force);
			branch.bounds.copyFrom(branch.left.bounds);
			branch.bounds.include(branch.right.bounds);
			branch.count = branch.left.count + branch.right.count;
		}
	}

	/** 调用前须已更新父容器的世界矩阵。结果复用至下次查询，空引用代表可直接按原顺序遍历全部子节点。 */
	public function query(view:Frustum3D, light:Frustum3D, ray:Ray3D = null, limit:Float = 0):Array<Int> {
		prepare();
		if (_tree == null) return null;
		if (ray == null && _tree.count > 0 && (view.contains(_tree.bounds) || (light != null && light.contains(_tree.bounds)))) {
			tested = 1;
			return null;
		}
		var kept:Int = search(_tree, view, light, ray, limit);
		if (kept == _ids.length) {
			for (i in 0..._bits.length) _bits[i] = 0;
			return null;
		}
		for (id in _always) mark(id);
		_result.resize(0);
		for (i in 0..._bits.length) {
			var word:Int = _bits[i];
			if (word == 0) continue;
			_bits[i] = 0;
			var id:Int = i << 5;
			while (word != 0) {
				if ((word & 1) != 0) _result.push(id);
				word >>>= 1;
				id++;
			}
		}
		return _result;
	}

	private inline function mark(id:Int):Void {
		_bits[id >> 5] |= 1 << (id & 31);
	}

	private function search(branch:Branch3D, view:Frustum3D, light:Frustum3D, ray:Ray3D, limit:Float):Int {
		tested++;
		if (branch.count == 0 || (ray != null ? !ray.intersectsBounds(branch.bounds, limit)
			: !view.intersects(branch.bounds) && (light == null || !light.intersects(branch.bounds)))) {
			skipped += branch.count;
			return 0;
		}
		if (branch.left != null)
			return search(branch.left, view, light, ray, limit) + search(branch.right, view, light, ray, limit);
		for (i in branch.start...branch.end) mark(_ids[i]);
		return branch.end - branch.start;
	}
}

private class Branch3D {
	public var bounds:Bounds3D = new Bounds3D();
	public var start:Int;
	public var end:Int;
	public var parent:Branch3D;
	public var left:Branch3D;
	public var right:Branch3D;
	public var count:Int = 0;
	public var dirty:Bool = false;

	public function new(start:Int, end:Int, parent:Branch3D) {
		this.start = start;
		this.end = end;
		this.parent = parent;
	}
}
