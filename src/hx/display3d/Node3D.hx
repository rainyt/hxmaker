package hx.display3d;

import hx.geom.Matrix3D;
import hx.render3d.SpatialIndex3D;

/** 右手坐标系的三维节点。旋转单位为度，依次绕 X、Y、Z 轴旋转。 */
@:allow(hx.scene3d)
class Node3D {
	public var parent(default, null):Node3D;
	public var name:String = "";
	private var _base:Matrix3D;
	// 仅配置了场景交互的节点分配列表，不参与变换和渲染遍历。
	private var _interactions:Array<hx.scene3d.SceneInteraction3D>;

	/** 导入姿态保留四元数精度，节点自身的变换作为局部附加偏移。 */
	@:allow(hx.display3d.Model3D)
	private inline function setBase(value:Matrix3D):Void {
		_base = value;
		changed();
	}
	public var visible(default, set):Bool = true;

	/** 按需加速直属静态网格的视锥与射线查询。结构变化会延迟到下次查询时重建。 */
	public var spatialIndexEnabled(get, set):Bool;
	@:noCompletion public var spatialIndex(default, null):SpatialIndex3D;

	private inline function get_spatialIndexEnabled():Bool return spatialIndex != null;

	private function set_spatialIndexEnabled(value:Bool):Bool {
		if (value != (spatialIndex != null)) spatialIndex = value ? new SpatialIndex3D(this) : null;
		return value;
	}

	private function set_visible(value:Bool):Bool {
		if (visible != value) notifyBoundsChanged();
		return visible = value;
	}

	@:noCompletion public inline function notifyBoundsChanged():Void {
		if (parent != null && parent.spatialIndex != null) parent.spatialIndex.moved(this);
	}

	private inline function changed():Void {
		if (!_dirty) {
			_dirty = true;
			notifyBoundsChanged();
		}
	}

	private inline function structureChanged():Void {
		if (spatialIndex != null) spatialIndex.invalidate();
		if (parent != null && parent.spatialIndex != null) parent.spatialIndex.invalidate();
	}

	public var numChildren(get, never):Int;
	public var worldVersion(default, null):Int = 0;

	public var x(default, set):Float = 0;
	public var y(default, set):Float = 0;
	public var z(default, set):Float = 0;
	public var rotationX(default, set):Float = 0;
	public var rotationY(default, set):Float = 0;
	public var rotationZ(default, set):Float = 0;
	public var scaleX(default, set):Float = 1;
	public var scaleY(default, set):Float = 1;
	public var scaleZ(default, set):Float = 1;

	private var _children:Array<Node3D> = [];
	@:allow(hx.display3d.Scene3D) private var _isRoot:Bool = false;
	@:allow(hx.display3d.Mesh3D) private var _world:Matrix3D = new Matrix3D();
	private var _dirty:Bool = true;
	@:allow(hx.render3d.SkinBatch3D) private var _identityOffset:Bool = true;
	private var _parentVersion:Int = -1;

	public function new() {}

	private inline function get_numChildren():Int {
		return _children.length;
	}

	public inline function getChildAt(index:Int):Node3D {
		return _children[index];
	}

	public function addChild(child:Node3D):Node3D {
		if (child == null) throw "三维子节点不能为空";
		if (child._isRoot) throw "三维场景根节点不能作为子节点";
		if (child.parent == this) return child;
		var ancestor:Node3D = this;
		while (ancestor != null) {
			if (ancestor == child) throw "三维节点不能形成循环引用";
			ancestor = ancestor.parent;
		}
		if (child.parent != null) child.parent.removeChild(child);
		structureChanged();
		_children.push(child);
		child.parent = this;
		child._dirty = true;
		return child;
	}

	public function removeChild(child:Node3D):Node3D {
		if (child == null || child.parent != this) return null;
		structureChanged();
		_children.remove(child);
		child.parent = null;
		child._dirty = true;
		return child;
	}

	public function removeChildren():Void {
		structureChanged();
		for (child in _children) {
			child.parent = null;
			child._dirty = true;
		}
		_children.resize(0);
	}

	public inline function setPosition(x:Float, y:Float, z:Float):Void {
		this.x = x;
		this.y = y;
		this.z = z;
	}

	public inline function setScale(x:Float, y:Float, z:Float):Void {
		scaleX = x;
		scaleY = y;
		scaleZ = z;
	}

	/** 将世界矩阵写入调用者的矩阵，可用于场景树之外的相机查询。 */
	public function copyWorldTo(out:Matrix3D):Void {
		updateAncestors();
		out.copyRawDataFrom(_world.rawData);
	}

	@:allow(hx.display3d.Mesh3D) private function updateAncestors():Void {
		if (parent != null) parent.updateAncestors();
		updateWorld();
	}

	/** 渲染遍历按父节点优先顺序调用，返回值仅供读取。 */
	@:noCompletion public function updateWorld():Matrix3D {
		var version:Int = parent == null ? -1 : parent.worldVersion;
		if (!_dirty && version == _parentVersion) return _world;
		if (_dirty) {
			_identityOffset = x == 0 && y == 0 && z == 0 && rotationX == 0 && rotationY == 0 && rotationZ == 0
				&& scaleX == 1 && scaleY == 1 && scaleZ == 1;
		}
		// 蒙皮部件通常没有局部偏移。直接复用父变换，避免每次父节点旋转都重新计算三角函数。
		if (_identityOffset && _base == null && parent != null) {
			_world.copyRawDataFrom(parent._world.rawData);
		} else {
			if (_identityOffset && _base != null) _world.copyRawDataFrom(_base.rawData);
			else composeLocal();
			if (parent != null) _world.append(parent._world);
		}
		_parentVersion = version;
		_dirty = false;
		worldVersion++;
		return _world;
	}

	private function composeLocal():Void {
		var rad:Float = Math.PI / 180;
		var cx:Float = Math.cos(rotationX * rad);
		var sx:Float = Math.sin(rotationX * rad);
		var cy:Float = Math.cos(rotationY * rad);
		var sy:Float = Math.sin(rotationY * rad);
		var cz:Float = Math.cos(rotationZ * rad);
		var sz:Float = Math.sin(rotationZ * rad);
		var m:Array<Float> = _world.rawData;
		m[0] = cz * cy * scaleX;
		m[1] = sz * cy * scaleX;
		m[2] = -sy * scaleX;
		m[3] = 0;
		m[4] = (cz * sy * sx - sz * cx) * scaleY;
		m[5] = (sz * sy * sx + cz * cx) * scaleY;
		m[6] = cy * sx * scaleY;
		m[7] = 0;
		m[8] = (cz * sy * cx + sz * sx) * scaleZ;
		m[9] = (sz * sy * cx - cz * sx) * scaleZ;
		m[10] = cy * cx * scaleZ;
		m[11] = 0;
		m[12] = x;
		m[13] = y;
		m[14] = z;
		m[15] = 1;
		if (_base != null) _world.append(_base);
	}

	private inline function set_x(value:Float):Float {
		if (x != value) changed();
		return x = value;
	}

	private inline function set_y(value:Float):Float {
		if (y != value) changed();
		return y = value;
	}

	private inline function set_z(value:Float):Float {
		if (z != value) changed();
		return z = value;
	}

	private inline function set_rotationX(value:Float):Float {
		if (rotationX != value) changed();
		return rotationX = value;
	}

	private inline function set_rotationY(value:Float):Float {
		if (rotationY != value) changed();
		return rotationY = value;
	}

	private inline function set_rotationZ(value:Float):Float {
		if (rotationZ != value) changed();
		return rotationZ = value;
	}

	private inline function set_scaleX(value:Float):Float {
		if (scaleX != value) changed();
		return scaleX = value;
	}

	private inline function set_scaleY(value:Float):Float {
		if (scaleY != value) changed();
		return scaleY = value;
	}

	private inline function set_scaleZ(value:Float):Float {
		if (scaleZ != value) changed();
		return scaleZ = value;
	}
}
