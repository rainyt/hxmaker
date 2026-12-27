package hx.display3d;

import haxe.io.Float32Array;
import hx.geom.Bounds3D;
import hx.geom.Matrix3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;

/** 同一份几何和材质的重复物件。每组独立裁剪，建议按空间区块组织。 */
class InstancedMesh3D extends Mesh3D {
	public var count(get, never):Int;
	public var capacity(get, never):Int;

	public function new(geometry:Geometry3D, material:Material3D, capacity:Int) {
		super(geometry, 0xffffff, material);
		if (geometry.influences != null) throw "独立骨骼姿态不能使用静态几何实例化";
		instances = new InstanceData3D(capacity, this);
	}

	private inline function get_count():Int return instances.count;
	private inline function get_capacity():Int return instances.capacity;

	public inline function addInstance(matrix:Matrix3D, color:Int = 0xffffff):Int return instances.add(matrix, color);
	public inline function setTransformAt(index:Int, matrix:Matrix3D):Void instances.setTransformAt(index, matrix);
	public inline function setColorAt(index:Int, color:Int):Void instances.setColorAt(index, color);
	public inline function getTransformAt(index:Int, out:Matrix3D):Void instances.getTransformAt(index, out);

	/** 末项补位，返回被移动的末项旧编号，无补位时返回 -1。 */
	public inline function removeAt(index:Int):Int return instances.removeAt(index);
	public inline function clearInstances():Void instances.clear();
}

/** 每实例三行仿射矩阵和一组 RGB 乘色，共 16 个浮点数。 */
class InstanceData3D {
	public var count(default, null):Int = 0;
	public var capacity(default, null):Int;
	public var version(default, null):Int = 0;
	public var transformVersion(default, null):Int = 0;
	@:noCompletion public var values(default, null):Float32Array;
	@:noCompletion public var dirtyFrom(default, null):Int;
	@:noCompletion public var dirtyEnd(default, null):Int = 0;
	@:noCompletion public var syncedVersion(default, null):Int = -1;
	/** 每 64 项缓存一个包围盒；移动单株作物时只扫描所在块的实例。 */
	public static inline var BLOCK_SIZE:Int = 64;
	private var _boundsVersion:Int = -1;
	public var maxScale(default, null):Float = 1;
	private var _scales:Array<Float>;
	private var _blocks:Array<Bounds3D> = [];
	private var _dirtyBlocks:Array<Bool> = [];
	private var _bounds:Bounds3D = new Bounds3D();
	private var _temp:Bounds3D = new Bounds3D();
	private var _matrix:Matrix3D = new Matrix3D();

	private var _owner:InstancedMesh3D;

	public function new(capacity:Int, owner:InstancedMesh3D = null) {
		_owner = owner;
		if (capacity < 1 || capacity > 0x1ffffff) throw "三维实例容量无效";
		this.capacity = capacity;
		values = new Float32Array(capacity * 16);
		dirtyFrom = capacity;
	}

	private inline function check(index:Int):Void {
		if (index < 0 || index >= count) throw "三维实例编号越界";
	}

	private inline function touch(index:Int):Void {
		if (index < dirtyFrom) dirtyFrom = index;
		if (index + 1 > dirtyEnd) dirtyEnd = index + 1;
		version++;
	}

	@:noCompletion public inline function synced():Void {
		syncedVersion = version;
		dirtyFrom = capacity;
		dirtyEnd = 0;
	}

	public function add(matrix:Matrix3D, color:Int):Int {
		if (count >= capacity) throw "三维实例组已满";
		var index:Int = count;
		writeMatrix(index, matrix);
		writeColor(index, color);
		count++;
		touch(index);
		return index;
	}

	public function setTransformAt(index:Int, matrix:Matrix3D):Void {
		check(index);
		writeMatrix(index, matrix);
		touch(index);
	}

	private inline function writeMatrix(index:Int, matrix:Matrix3D):Void {
		var m:Array<Float> = matrix.rawData;
		if (m[3] != 0 || m[7] != 0 || m[11] != 0 || m[15] != 1) throw "实例只支持仿射矩阵";
		var offset:Int = index * 16;
		for (row in 0...3) {
			values[offset++] = m[row];
			values[offset++] = m[row + 4];
			values[offset++] = m[row + 8];
			values[offset++] = m[row + 12];
		}
		_dirtyBlocks[Std.int(index / BLOCK_SIZE)] = true;
		if (_owner != null) _owner.notifyBoundsChanged();
		transformVersion++;
	}

	public function getTransformAt(index:Int, out:Matrix3D):Void {
		check(index);
		var m:Array<Float> = out.rawData;
		var offset:Int = index * 16;
		for (row in 0...3) {
			m[row] = values[offset++];
			m[row + 4] = values[offset++];
			m[row + 8] = values[offset++];
			m[row + 12] = values[offset++];
		}
		m[3] = m[7] = m[11] = 0;
		m[15] = 1;
	}

	private inline function writeColor(index:Int, color:Int):Void {
		var offset:Int = index * 16 + 12;
		values[offset] = ((color >> 16) & 255) / 255;
		values[offset + 1] = ((color >> 8) & 255) / 255;
		values[offset + 2] = (color & 255) / 255;
		values[offset + 3] = 1;
	}

	public function setColorAt(index:Int, color:Int):Void {
		check(index);
		writeColor(index, color);
		touch(index);
	}

	public function removeAt(index:Int):Int {
		check(index);
		var last:Int = --count;
		if (_owner != null) _owner.notifyBoundsChanged();
		transformVersion++;
		_dirtyBlocks[Std.int(last / BLOCK_SIZE)] = true;
		if (index == last) return -1;
		_dirtyBlocks[Std.int(index / BLOCK_SIZE)] = true;
		for (i in 0...16) values[index * 16 + i] = values[last * 16 + i];
		touch(index);
		return last;
	}

	public function clear():Void {
		count = 0;
		dirtyFrom = capacity;
		dirtyEnd = 0;
		if (_owner != null) _owner.notifyBoundsChanged();
		transformVersion++;
	}

	@:allow(hx.render3d.Raycaster3D)
	private inline function blockAt(index:Int):Bounds3D return _blocks[index];

	/** 只为绑定了几何 LOD 的实例组维护代表尺寸。 */
	@:allow(hx.display3d.Mesh3D)
	@:allow(hx.display3d.BillboardBatch3D)
	private function trackScale(enabled:Bool):Void {
		_scales = enabled ? [] : null;
		if (!enabled) return;
		_boundsVersion = -1;
		for (i in 0..._blocks.length) _dirtyBlocks[i] = true;
	}

	/** 只修改颜色时无需计算包围盒。块缓存由视锥裁剪与射线拾取共享。 */
	@:allow(hx.display3d.Mesh3D)
	private function localBounds(source:Bounds3D):Bounds3D {
		if (_boundsVersion == transformVersion) return _bounds;
		if (count == 0) _bounds = new Bounds3D();
		maxScale = 0;
		var blocks:Int = Math.ceil(count / BLOCK_SIZE);
		for (index in 0...blocks) {
			if (_blocks.length == index) _blocks.push(new Bounds3D());
			var block:Bounds3D = _blocks[index];
			if (_dirtyBlocks[index]) {
				var first:Int = index * BLOCK_SIZE;
				var end:Int = Std.int(Math.min(count, first + BLOCK_SIZE));
				var scale:Float = 0;
				for (i in first...end) {
					getTransformAt(i, _matrix);
					if (_scales != null) {
						var m:Array<Float> = _matrix.rawData;
						for (j in 0...3) scale = Math.max(scale, Math.abs(m[j]) + Math.abs(m[j + 4]) + Math.abs(m[j + 8]));
					}
					if (i == first) block.transformFrom(source, _matrix);
					else {
						_temp.transformFrom(source, _matrix);
						block.include(_temp);
					}
				}
				if (_scales != null) _scales[index] = scale;
				_dirtyBlocks[index] = false;
			}
			if (_scales != null) maxScale = Math.max(maxScale, _scales[index]);
			if (index == 0) _bounds.copyFrom(block);
			else _bounds.include(block);
		}
		_boundsVersion = transformVersion;
		return _bounds;
	}
}
